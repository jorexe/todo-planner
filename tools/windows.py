#!/usr/bin/env python3
"""Windows helpers for the fork: engine tests, GUI captures and local install with a Steam copy of Factorio.

Upstream's tools/build.py refuses Steam binaries; this script runs the same engine steps locally.
    python -I tools/windows.py test
    python -I tools/windows.py capture tests/captures/ux_dialogs.lua [--size 900x800]
    python -I tools/windows.py install
"""
import argparse
import datetime
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from build import MOD_NAME, stage  # noqa: E402
from validate import locale_references, lua_files, validate_changelog, validate_locales  # noqa: E402

FACTORIO = Path(os.environ.get("FACTORIO_DIR", r"C:\Program Files (x86)\Steam\steamapps\common\Factorio"))
BINARY = FACTORIO / "bin" / "x64" / "factorio.exe"
APPDATA = Path(os.environ.get("APPDATA", ""))
STEAM_APP_ID = "427520"
ENGINE_TESTS = ("engine_smoke", "model_checks", "production_checks", "production_gui_checks", "factopedia_checks",
                "factory_planner_checks")
RUNTIME_MARKERS = ("TODO_RELOAD_OK", "TODO_MODEL_OK", "TODO_PRODUCTION_OK", "TODO_PRODUCTION_GUI_OK",
                   "TODO_FACTOPEDIA_OK", "TODO_FACTORY_PLANNER_OK", "TODO_UI_RELOAD_OK", "TODO_RUNTIME_OK")
CAPTURE_TIMEOUT = 90
CAPTURE_SIZE = "1280x900"


def metadata():
    return json.loads((ROOT / "info.json").read_text(encoding="utf-8"))


def factorio_running():
    listing = subprocess.run(["tasklist"], capture_output=True, text=True, errors="replace").stdout.lower()
    return "factorio.exe" in listing


def require_closed_game():
    if factorio_running():
        raise SystemExit("Close Factorio first.")


def write_mod_list(mods, enabled):
    builtin = {path.parent.name for path in (FACTORIO / "data").glob("*/info.json")}
    names = sorted((builtin - {"core"}) | set(enabled))
    (mods / "mod-list.json").write_text(json.dumps({"mods": [
        {"name": name, "enabled": name in ("base", *enabled)} for name in names]}))


def write_config(work, extra=""):
    config = work / "config.ini"
    config.write_text(f"[path]\nread-data={FACTORIO / 'data'}\nwrite-data={work / 'write'}\n{extra}")
    return config


def run_engine(common, arguments, markers):
    result = subprocess.run(common + arguments, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            timeout=300, encoding="utf-8", errors="replace")
    missing = [marker for marker in markers if marker not in result.stdout]
    if result.returncode or missing:
        print(result.stdout[-6000:])
        raise SystemExit(f"FAILED {arguments[0]}: missing {missing} (code {result.returncode})")
    for marker in markers:
        print(f"{marker} : OK", flush=True)


def add_fixture_mod(mods):
    fixture = mods / "todo-production-fixtures"
    fixture.mkdir()
    (fixture / "info.json").write_text(json.dumps({
        "name": "todo-production-fixtures", "version": "1.0.0", "title": "Todo production test fixtures",
        "author": "test", "factorio_version": "2.1", "dependencies": ["base", MOD_NAME]}))
    shutil.copy2(ROOT / "tests/production_data.lua", fixture / "data-final-fixes.lua")
    shutil.copy2(ROOT / "tests/factory_planner_fixture.lua", fixture / "control.lua")


def upgrade_steps(work, original_control):
    legacy, v1 = work / "legacy.zip", work / "v1.zip"
    bench = ["--benchmark-ticks", "2", "--benchmark-runs", "1"]
    return (
        ('require("legacy_seed")\n', ["--create", str(legacy)], "TODO_LEGACY_WRITTEN"),
        (original_control + '\nrequire("upgrade_checks")\n', ["--benchmark", str(legacy)] + bench, "TODO_UPGRADE_OK"),
        ('require("v1_seed")\n', ["--create", str(v1)], "TODO_V1_WRITTEN"),
        (original_control + '\nrequire("v1_upgrade_checks")\n', ["--benchmark", str(v1)] + bench, "TODO_V1_UPGRADE_OK"),
    )


def check_locales():
    """validate.py without its Lua syntax check, which needs liblua5.2.so.0 (Windows lacks it)."""
    languages = validate_locales(locale_references(lua_files()))
    validate_changelog()
    print(f"Locale catalogs ({len(languages)} languages) and changelog.txt : OK", flush=True)


def test():
    check_locales()
    require_closed_game()
    with tempfile.TemporaryDirectory(prefix=f"{MOD_NAME}-test-") as directory:
        work = Path(directory)
        mods = work / "mods"
        target = mods / MOD_NAME
        stage(target)
        for name in ENGINE_TESTS:
            shutil.copy2(ROOT / "tests" / f"{name}.lua", target / f"{name}.lua")
        add_fixture_mod(mods)
        original_control = (target / "control.lua").read_text(encoding="utf-8")
        (target / "control.lua").write_text(original_control + '\nrequire("engine_smoke")\n', encoding="utf-8")
        write_mod_list(mods, (MOD_NAME, "todo-production-fixtures"))
        common = [str(BINARY), "--config", str(write_config(work)), "--mod-directory", str(mods), "--disable-audio"]
        save = work / "test.zip"
        run_engine(common, ["--create", str(save)], ("TODO_STORAGE_WRITTEN",))
        run_engine(common, ["--test-save", str(save), "--test-ticks", "600"], RUNTIME_MARKERS)
        for name in ("legacy_seed", "upgrade_checks", "v1_seed", "v1_upgrade_checks"):
            shutil.copy2(ROOT / "tests" / f"{name}.lua", target / f"{name}.lua")
        for control, arguments, marker in upgrade_steps(work, original_control):
            (target / "control.lua").write_text(control, encoding="utf-8")
            run_engine(common, arguments, (marker,))
    print("ALL ENGINE TESTS PASSED")


def wait_for(marker, process):
    deadline = time.monotonic() + CAPTURE_TIMEOUT
    while time.monotonic() < deadline and not marker.exists() and process.poll() is None:
        time.sleep(0.5)
    time.sleep(1)


def capture(scenario, output, size=CAPTURE_SIZE):
    """Run a scenario (see tests/captures) in an isolated GUI client and copy its screenshots.

    size is the window size; below 960 pixels wide the editor puts its side cards in the form."""
    require_closed_game()
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="todo-capture-") as directory:
        work = Path(directory)
        mods = work / "mods"
        target = mods / MOD_NAME
        stage(target)
        shutil.copy2(scenario, target / "capture_scenario.lua")
        with (target / "control.lua").open("a", encoding="utf-8") as control:
            control.write('\nrequire("capture_scenario")\n')
        write_mod_list(mods, (MOD_NAME,))
        config = write_config(work, "[general]\nlocale=en\n[other]\ncheck-updates=false\n[graphics]\nfull-screen=false\n")
        base = [str(BINARY), "--config", str(config), "--mod-directory", str(mods), "--disable-audio"]
        subprocess.run(base + ["--create", str(work / "test.zip")], check=True, timeout=120,
                       stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        # Without the app id in the environment, Steam restarts the game and drops the arguments.
        env = dict(os.environ, SteamAppId=STEAM_APP_ID, SteamGameId=STEAM_APP_ID)
        marker = work / "write" / "script-output" / "capture-done.txt"
        with (work / "capture.log").open("w") as log:
            process = subprocess.Popen(base + ["--window-size", size, "--load-game", str(work / "test.zip")],
                                       stdout=log, stderr=subprocess.STDOUT, env=env)
            try:
                wait_for(marker, process)
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait(timeout=10)
        if not marker.exists():
            raise SystemExit((work / "capture.log").read_text(errors="replace")[-4000:])
        for shot in sorted((work / "write" / "script-output").glob("*.png")):
            shutil.copy2(shot, output / shot.name)
            print(output / shot.name)


def package(destination):
    info = metadata()
    folder = f"{info['name']}_{info['version']}"
    with tempfile.TemporaryDirectory(prefix="todo-package-") as directory:
        staged = Path(directory) / folder
        stage(staged)
        with zipfile.ZipFile(destination, "w", zipfile.ZIP_DEFLATED) as archive:
            for path in sorted(item for item in staged.rglob("*") if item.is_file()):
                archive.write(path, f"{folder}/{path.relative_to(staged).as_posix()}")


def install():
    """Back up the installed zip(s) of this mod, then install the working tree as <name>_<version>.zip."""
    require_closed_game()
    info = metadata()
    mods, backups = APPDATA / "Factorio" / "mods", APPDATA / "Factorio" / "mods-backup"
    backups.mkdir(parents=True, exist_ok=True)
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    for existing in mods.glob(f"{info['name']}_*.zip"):
        shutil.move(existing, backups / f"{existing.stem}-{stamp}.zip")
        print(f"Backed up {existing.name}")
    destination = mods / f"{info['name']}_{info['version']}.zip"
    package(destination)
    print(f"Installed {destination}")
    enable_in_mod_list(mods, info)


def enable_in_mod_list(mods, info):
    """Enable this mod and disable the mods it declares incompatible ("! name"); their zips stay in place."""
    path = mods / "mod-list.json"
    if not path.exists():
        return
    listing = json.loads(path.read_text(encoding="utf-8"))
    incompatible = {entry[1:].strip().split()[0] for entry in info.get("dependencies", []) if entry.startswith("!")}
    entries = {entry["name"]: entry for entry in listing["mods"]}
    entries.setdefault(info["name"], {"name": info["name"]})["enabled"] = True
    for name in incompatible & entries.keys():
        if entries[name]["enabled"]:
            entries[name]["enabled"] = False
            print(f"Disabled {name} (incompatible)")
    listing["mods"] = list(entries.values())
    path.write_text(json.dumps(listing, indent=2), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description="Todo Planner Windows helpers (Steam Factorio)")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("test", help="run the engine test suite")
    capture_parser = commands.add_parser("capture", help="take GUI screenshots from a scenario")
    capture_parser.add_argument("scenario", type=Path)
    capture_parser.add_argument("--out", type=Path, default=ROOT / "tmp" / "captures")
    capture_parser.add_argument("--size", default=CAPTURE_SIZE, help="window size, e.g. 900x800 for a narrow screen")
    commands.add_parser("install", help="package the working tree into the local mods folder")
    args = parser.parse_args()
    if args.command == "test":
        test()
    elif args.command == "capture":
        capture(args.scenario.resolve(), args.out.resolve(), args.size)
    else:
        install()


if __name__ == "__main__":
    main()
