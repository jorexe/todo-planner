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
    print(f"Syntaxe Lua 5.2 : {len(files)} fichiers OK ; traductions ({len(languages)} langues) : OK", flush=True)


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


if __name__ == "__main__":
    validate()
