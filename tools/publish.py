#!/usr/bin/env python3
"""Release Todo Planner on the Factorio mod portal (https://wiki.factorio.com/Mod_upload_API)."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import time
import urllib.error
import urllib.request
import uuid
from build import ROOT, metadata, package
from validate import changelog_errors

API = "https://mods.factorio.com/api"
USER_AGENT = "todo-planner-publish/1.0 (+https://github.com/jorexe/todo-planner)"
REPOSITORY = "https://github.com/jorexe/todo-planner"
KEY_FILE = Path(os.environ.get("FACTORIO_API_KEY_FILE", Path.home() / ".factorio-api-key"))


def api_key():
    """One key with the "ModPortal: Upload Mods" and "ModPortal: Edit Mods" usages; never printed."""
    if not KEY_FILE.exists():
        raise SystemExit(f"Save a mod portal API key in {KEY_FILE} (create it on https://factorio.com/profile).")
    return KEY_FILE.read_text(encoding="utf-8-sig").strip()


def multipart(fields, files):
    boundary = uuid.uuid4().hex
    parts = [f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode()
             for name, value in fields]
    for name, path, content_type in files:
        header = (f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"; filename="{path.name}"\r\n'
                  f"Content-Type: {content_type}\r\n\r\n")
        parts.append(header.encode() + path.read_bytes() + b"\r\n")
    parts.append(f"--{boundary}--\r\n".encode())
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def post(url, fields=(), files=()):
    body, content_type = multipart(fields, files)
    request = urllib.request.Request(url, data=body, method="POST", headers={
        "Authorization": f"Bearer {api_key()}", "Content-Type": content_type, "User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            result = json.loads(response.read())
    except urllib.error.HTTPError as error:
        result = json.loads(error.read() or b"{}")
    if "error" in result:
        raise SystemExit(f"{url.rsplit('/', 1)[-1]} failed: {result['error']}: {result.get('message')}")
    return result


def published_versions(name):
    request = urllib.request.Request(f"{API}/mods/{name}", headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return {release["version"] for release in json.loads(response.read()).get("releases", [])}
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return set()
        raise


def changelog_head():
    lines = (ROOT / "changelog.txt").read_text(encoding="utf-8").splitlines()
    field = lambda key: next(line.split(":", 1)[1].strip() for line in lines if line.startswith(f"{key}:"))
    return field("Version"), field("Date")


def git(*arguments):
    return subprocess.run(["git", "-C", str(ROOT), *arguments], check=True, text=True, capture_output=True).stdout.strip()


def check_release(info):
    version, date = changelog_head()
    changelog = (ROOT / "changelog.txt").read_text(encoding="utf-8")
    problems = [f"changelog.txt {error}" for error in changelog_errors(changelog)]
    if version != info["version"]:
        problems.append(f"changelog.txt starts with {version}, info.json says {info['version']}")
    if date != time.strftime("%Y-%m-%d"):
        problems.append(f"the top changelog entry is dated {date}, not today")
    if info["version"] in published_versions(info["name"]):
        problems.append(f"{info['version']} is already on the portal: bump the version")
    if git("status", "--porcelain"):
        problems.append("the working tree has uncommitted changes")
    git("fetch", "-q", "origin")
    if git("rev-parse", "HEAD") != git("rev-parse", "origin/main"):
        problems.append("HEAD is not origin/main: merge the release into main and release from there")
    if problems:
        raise SystemExit("Not releasing:\n- " + "\n- ".join(problems))


def portal_description():
    lines = (ROOT / "docs" / "mod-portal.md").read_text(encoding="utf-8").splitlines()
    return "\n".join(lines[1:] if lines[0].startswith("# ") else lines).strip() + "\n"


def details(info):
    post(f"{API}/v2/mods/edit_details", [
        ("mod", info["name"]), ("title", info["title"]), ("summary", info["description"]),
        ("description", portal_description()), ("homepage", REPOSITORY), ("source_url", REPOSITORY)])
    print("Portal details updated from info.json and docs/mod-portal.md.")


def release(info, dry_run):
    check_release(info)
    package()
    if dry_run:
        print("Dry run: checks passed and the archive is built; nothing was uploaded.")
        return
    archive = ROOT / "dist" / f"{info['name']}_{info['version']}.zip"
    upload_url = post(f"{API}/v2/mods/releases/init_upload", [("mod", info["name"])])["upload_url"]
    post(upload_url, files=[("file", archive, "application/zip")])
    print(f"Uploaded {archive.name}.")
    details(info)


def images(info, folder):
    ids = []
    for path in sorted(Path(folder).glob("*.png")):
        upload_url = post(f"{API}/v2/mods/images/add", [("mod", info["name"])])["upload_url"]
        ids.append(post(upload_url, files=[("image", path, "image/png")])["id"])
        print(f"Uploaded {path.name}")
    if not ids:
        raise SystemExit(f"No PNG images in {folder}.")
    post(f"{API}/v2/mods/images/edit", [("mod", info["name"]), ("images", ",".join(ids))])
    print(f"Gallery replaced with {len(ids)} images, in file name order.")


def main():
    parser = argparse.ArgumentParser(description="Publish Todo Planner on the Factorio mod portal")
    parser.add_argument("action", choices=("release", "details", "images"))
    parser.add_argument("folder", nargs="?", help="images: folder of PNG files, shown in file name order")
    parser.add_argument("--dry-run", action="store_true", help="release: run the checks and build, upload nothing")
    args = parser.parse_args()
    info = metadata()
    if args.action == "release":
        release(info, args.dry_run)
    elif args.action == "details":
        details(info)
    elif not args.folder:
        parser.error("images needs a folder")
    else:
        images(info, args.folder)
    print(f"https://mods.factorio.com/mod/{info['name']}")


if __name__ == "__main__":
    main()
