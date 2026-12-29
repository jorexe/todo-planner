import ctypes
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]


def validate():
    lua = ctypes.CDLL("liblua5.2.so.0")
    lua.luaL_newstate.restype = ctypes.c_void_p
    lua.luaL_loadfilex.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p]
    lua.luaL_loadfilex.restype = ctypes.c_int
    lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    lua.lua_tolstring.restype = ctypes.c_char_p
    lua.lua_close.argtypes = [ctypes.c_void_p]
    files = lua_files()
    for path in files:
        state = lua.luaL_newstate()
        if not state:
            raise RuntimeError("Could not create the Lua compiler.")
        try:
            if lua.luaL_loadfilex(state, str(path).encode(), None):
                raise RuntimeError(lua.lua_tolstring(state, -1, None).decode())
        finally:
            lua.lua_close(state)
    languages = validate_locales(locale_references(files))
    validate_changelog()
    print(f"Syntaxe Lua 5.2 : {len(files)} fichiers OK ; traductions ({len(languages)} langues) : OK ; "
          "changelog.txt : OK", flush=True)


def lua_files():
    return sorted(path for path in ROOT.rglob("*.lua") if not {"dist", ".tools"}.intersection(path.parts))


def locale_references(files):
    return {key for path in files
            for key in re.findall(r'["\'](todo\.[\w-]+)["\'](?!\s*\.\.)', path.read_text(encoding="utf-8"))}


def locale_keys(language):
    keys, section = set(), None
    for line in (ROOT / "locale" / language / "todo-planner.cfg").read_text(encoding="utf-8").splitlines():
        if line.startswith("["):
            section = line[1:-1]
        elif "=" in line and not line.startswith(";"):
            key = section + "." + line.split("=", 1)[0]
            if key in keys:
                raise RuntimeError(f"Duplicate translation key: {language}/{key}")
            keys.add(key)
    return keys


def validate_locales(references):
    languages = sorted(path.name for path in (ROOT / "locale").iterdir() if path.is_dir())
    catalogs = {language: locale_keys(language) for language in languages}
    for language, keys in catalogs.items():
        if references - keys:
            raise RuntimeError(f"Traductions absentes ({language}) : {sorted(references - keys)}")
        if keys != catalogs["en"]:
            raise RuntimeError(f"The {language} catalog does not have the same keys as English: "
                               f"{sorted(keys ^ catalogs['en'])}")
    return languages


# https://lua-api.factorio.com/latest/auxiliary/changelog-format.html
CHANGELOG_SEPARATOR = "-" * 99
CHANGELOG_CATEGORIES = {
    "Major Features", "Features", "Minor Features", "Graphics", "Sounds", "Optimizations", "Balancing",
    "Combat Balancing", "Circuit Network", "Changes", "Bugfixes", "Modding", "Scripting", "Gui", "Control",
    "Translation", "Debug", "Ease of use", "Info", "Locale", "Compatibility"}
CHANGELOG_MAX_VERSION_PART = 65535


def validate_changelog():
    errors = changelog_errors((ROOT / "changelog.txt").read_text(encoding="utf-8"))
    if errors:
        raise RuntimeError("changelog.txt does not follow Factorio's format:\n" + "\n".join(errors))


def changelog_errors(text):
    state = {"versions": set(), "section": None, "after_separator": False}
    errors = []
    for number, line in enumerate(text.replace("\r\n", "\n").split("\n"), 1):
        error = changelog_line_error(state, line)
        if error:
            errors.append(f"line {number}: {error}")
    return errors


def changelog_line_error(state, line):
    if "\t" in line or line != line.rstrip():
        return "tabs and trailing spaces are not allowed"
    if line == CHANGELOG_SEPARATOR:
        state["section"], state["after_separator"] = None, True
        return None
    if state["after_separator"]:
        state["after_separator"] = False
        state["section"] = {"date": False, "category": None, "entry": False, "lines": set()}
        return version_error(state["versions"], line)
    if not line:
        return None
    if state["section"] is None:
        return "a version section starts with a line of 99 dashes"
    return section_line_error(state["section"], line)


def version_error(versions, line):
    match = re.fullmatch(r"Version: (\d+)\.(\d+)\.(\d+)", line)
    if not match:
        return "the line after the dashes must be 'Version: x.y.z'"
    version = tuple(int(part) for part in match.groups())
    if version == (0, 0, 0) or max(version) > CHANGELOG_MAX_VERSION_PART:
        return f"invalid version {match.group(0)[9:]}"
    if version in versions:
        return f"version {match.group(0)[9:]} appears twice"
    versions.add(version)
    return None


def section_line_error(section, line):
    if line.startswith("Date: "):
        duplicate, section["date"] = section["date"], True
        return "only one Date line per version" if duplicate else None
    if re.fullmatch(r"  \S.*:", line):
        section["category"], section["entry"] = line[2:-1], False
        return None if section["category"] in CHANGELOG_CATEGORIES else f"unknown category '{section['category']}'"
    if re.fullmatch(r"    - \S.*", line):
        return entry_line_error(section, line, continuation=False)
    if re.fullmatch(r"      \S.*", line):
        return entry_line_error(section, line, continuation=True)
    return "expected 'Date: ', a category (2 spaces), an entry (4 spaces and '- ') or a continuation (6 spaces)"


def entry_line_error(section, line, continuation):
    if section["category"] is None:
        return "entries go under a category"
    if continuation and not section["entry"]:
        return "a continuation line follows an entry"
    key = (section["category"], line.strip())
    if key in section["lines"]:
        return f"duplicate line in {section['category']}"
    section["lines"].add(key)
    section["entry"] = True
    return None


if __name__ == "__main__":
    validate()
