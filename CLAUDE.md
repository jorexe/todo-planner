# Todo Planner

Factorio 2.1 mod: a task list with subtasks, production goals, locations, a pinned tasks panel and a top-bar
"next task" button. Todo Planner (`todo-planner`, author `jorexe` on the mod portal) is based on Todo Manager
(MIT, upstream https://github.com/Kardorio/todo, mod portal `todo-manager` by `kardagan`). The repository is
https://github.com/jorexe/todo-planner (public, remote `origin`, default branch `main`), published at
https://mods.factorio.com/mod/todo-planner. Remote `upstream` is Kardorio's repository; remote `fork` is the old
GitHub fork `jorexe/todo`, kept only for the upstream PRs below.

- It is a separate mod: `info.json` declares `! todo-manager` (the GUI element names would clash), and saves made
  with Todo Manager do not carry their tasks over (mod storage is per mod name). Players move a plan with export/import.
- Credit the original mod wherever the mod is described (`info.json` description, `[mod-description]`, README,
  `docs/mod-portal.md`, LICENSE keeps Kardorio's copyright line).
- Prototype names (custom inputs, shortcut, sprites) use the `todo-planner-` prefix; Lua identifiers, GUI element
  names (`todo_manager_*`) and `storage.todo_manager` keep upstream's names to ease merges.

## Stack

- Lua 5.2 control-stage mod, Factorio 2.1 API (`storage`, `helpers`, `prototypes`), `mod-gui`. Only optional
  dependency: `? factoryplanner >= 2.1.24`.
- Python 3 tooling in `tools/`, no third-party packages.

## Commands

Windows with the Steam copy of Factorio (Factorio must be closed):

```sh
python -I tools/windows.py test                                   # locale keys + full engine suite, must end with ALL ENGINE TESTS PASSED
python -I tools/windows.py capture tests/captures/ux_dialogs.lua  # GUI screenshots -> tmp/captures/ (--size: narrow screens)
python -I tools/windows.py install                                # back up and install the working tree into %APPDATA%/Factorio/mods
python tools/publish.py release --dry-run                         # release checks + build, uploads nothing
python tools/publish.py release | details | images <folder>       # mod portal (see "Workflow and releases")
```

`FACTORIO_DIR` overrides the Factorio install folder. Upstream's own tooling (`./build.sh test|check|package`,
`tools/build.py`) targets Linux with a standalone (non-Steam) binary; `check` needs `liblua5.2.so.0`.

## Architecture

- `control.lua` only wires events to `scripts/runtime.lua`, which dispatches GUI events by the element's
  `tags.todo_action` (and `tags.task_id`). `clicked`, `checked`, `confirmed` (Enter in textfields) and
  `production_changed` (selection, text and elem changes, also routes search, planet filter, settings and
  export scope) are the main entry points.
- `scripts/storage.lua`: `storage.todo_manager` (schema 3): `tasks`, `players` (per-player prefs: pins,
  collapsed, panel, search, planet filter, top button mode...) and map-wide `automation`.
- `scripts/task_manager.lua`: the model. `create`, `update` (validates through `apply_changes`, then
  propagates parent automation), `tree`, `archived`, `next_chain`, `open_descendants`, `finish_branch`,
  `move`, `delete`. Change statuses through `update`/`finish_branch`, never by writing fields.
- `scripts/task_filter.lua` (search + planet filter), `scripts/exchange.lua` (export/import strings
  `TODO1` + `helpers.encode_string(json)`), `location_manager`, `production_manager`, `recipe_resolver`,
  `task_titles` (async translation of goal names).
- `gui/`: `main_window` (list window, toolbar, top-bar button), `task_tree` (list rows), `task_editor`
  (+ `production_fields`, `location_preview`), `compact_panel` (the pinned tasks panel; call it that in user-facing text), `settings_window`,
  `exchange_window`, `confirm_window` (finish a branch as done or ignored), `status_buttons` (the ▶ ✔ ✖ toggles
  used by list rows, panel rows, the editor's subtask list (action `set_status`, clicking the active one resets
  to To do) and the editor form's own status (action `editor_status`, applied on save)), `common` (tags, buttons, headers, ownership, title/icon helpers, status colours).
- `scripts/undo.lua` snapshots a branch (subtasks, task, ancestors, pins) before a finish and restores it;
  `gui/toast.lua` is the transient "Done: X · Next: Y · Undo" message (`prefs.toast`, expired by `runtime.toast_tick`).
- `data.lua` also defines the `todo-planner-reorder` sprite (`graphics/reorder.png`, drawn for this fork) and
  cropped side-menu glyphs (`todo-planner-settings`, and `-factoriopedia` and `-locked-recipes` at the base game's
  16 px dark tool-glyph size); `common.sprite` accepts `todo-planner-*` names, sprite paths and Factory Planner's
  `fp_*` sprites. Small icon buttons
  are `common.button_size` (24, the vanilla size) everywhere except the pinned tasks panel, which sizes rows by
  depth, and buttons beside a drop-down (`common.field_sprite`, 28 like the drop-down).
- The editor tracks unsaved edits in `pane.tags.dirty` and refuses to navigate to another task while dirty;
  `editor.rebase` adopts automation changes to the edited task after a subtask action. `pane.tags.back` is the
  stack of editor pages to return to on save/close (`runtime.leave_page`).
- `integrations/factopedia.lua`: Ctrl+Shift+click task creation from hovered prototypes.
- `integrations/factory_planner.lua`: optional link to Factory Planner through its `fp-interface` remote
  interface (`get_factories`, `export_factory`, `open_factory`, from FP 2.1.24). `task.factory` is
  `{id, player_index, name}` (name cached for when FP is missing). FP raises no change events (its maintainer
  asked mods to poll), so factories are read when shown: the editor card (`gui/factory_link.lua`, in the side
  column under the production card, see `common.editor_column`) exports on open and on selection; list and
  panel rows only use the cached name. Only open (non-archived) factories
  are offered, and only the linking player gets the open button (FP refuses other players' factories).
  `factory_planner.read` checks `get_factories` first and never exports archived factories (FP 2.1.24 crashes on
  some of them, the crash is caught and shown as unreadable). `runtime.open_factory` calls it inside
  `common.hand_over`, so our closed handler doesn't reopen a page over Factory Planner's window; our windows stay
  open behind FP's, and `runtime.short_tick` (every 10 ticks) gives the focus back to the one that had it
  (`prefs.factory_return`) once FP's window is hidden and nothing else is opened. Tests use a stand-in run by the fixture mod (`tests/factory_planner_fixture.lua`,
  checks in `tests/factory_planner_checks.lua`); check the real mod in game.

## Conventions

- New top-level windows must be added to `common.owns`, handled in `runtime.closed`, and destroyed in
  `runtime.initialize`.
- Bump `gui_revision` in `scripts/runtime.lua` when a change needs existing saves to rebuild their GUI or
  migrate state; the tests assert its value (`tests/engine_smoke.lua`, `tests/v1_upgrade_checks.lua`).
  Bump `todo_tree_layout` (task_tree) or `reminder_layout` (compact_panel) when row structure changes.
- Every locale key exists in every `locale/<lang>/todo-planner.cfg` with the same key order as `locale/en`
  (`tools/validate.py` and `tools/windows.py test` check it). English and French are maintained by hand; de, ru, uk, pl, cs, es-ES, pt-BR,
  zh-CN, ja and ko are reviewed AI drafts: when adding or changing a key, update all of them. Translations stay
  in the repo for now (a Crowdin migration via factorio-mods-localization is possible later). Write plurals like
  the base game, with explicit lists (`2,3,4=`, `ends in 2,ends in 3,ends in 4=`), never `a-b` ranges; zh-CN, ja
  and ko use no plural blocks.
- Working-tree files use CRLF (`core.autocrlf`). `sed -i` rewrites files as LF; prefer the editor tools or
  scripts that write `\r\n`.
- Match the surrounding Lua: short local functions, few comments, no globals.
- Commits: `type(scope): description` in English (history before 2026-12-13 is in French, like upstream).
- **Changelog:** every user-facing change adds a line to the top entry of `changelog.txt` (the next unreleased
  version; create the entry with the next version number if the top one is already published). Keep Factorio's
  format: `Version:`/`Date:` lines, two-space categories (`Info:`, `Features:`, `Changes:`, `Bugfixes:`),
  `    - ` items, six-space continuation lines. Entries up to 1.1.0 are upstream's history. On release, set the
  date and the same version in `info.json`. `tools/validate.py` (`changelog_errors`) checks Factorio's format
  (https://lua-api.factorio.com/latest/auxiliary/changelog-format.html) and its recognised categories; it runs
  in `build.sh check`, `tools/windows.py test`, `tests/test_changelog.py` and `publish.py release`.
- **Portal text:** a PR that adds a user-facing feature also updates `docs/mod-portal.md`, and the summary
  (`info.json` `description`) when the feature is a headline one or an integration with another mod, so a
  release never has to catch up.

## GUI changes

UI/UX is part of every task that touches the GUI (a window, card, row, button, tooltip or message), not a final
polish step. `docs/ui-guidelines.md` holds the rules; the project agent `ui-reviewer` (`.claude/agents/ui-reviewer.md`)
reviews against them.

1. New UI: sketch the layout and its states first and have `ui-reviewer` review the plan before building it.
2. Build it with the base game's styles and the mod's existing patterns (cards, `common.sprite`,
   `common.editor_column`).
3. Add or update a capture scenario in `tests/captures/` and capture it wide (default) and narrow
   (`--size 700x800 --out tmp/captures/narrow`, `--size 540x800 --out tmp/captures/narrower`; see the guidelines).
   Look at the screenshots yourself.
4. Before the PR, have `ui-reviewer` review the screenshots and the code. Apply what you agree with; the PR says
   what was reviewed, what changed and what was left out, and why.
5. The engine tests assert the states (empty, missing, not allowed, too much, wide and narrow).

## Workflow and releases

- Work in a worktree on a `feat/`, `fix/` or `chore/` branch from `origin/main`
  (`git -C <clone> worktree add <clone parent>/.worktrees/todo-planner/<branch> -b <branch> origin/main`), open a
  pull request on `jorexe/todo-planner` and merge it into `main` once the `Check` workflow
  (`.github/workflows/check.yml`: `./build.sh check` + Python build tests on Ubuntu) is green; it does not run the
  engine suite, so still run `tools/windows.py test` locally. The main clone is
  `C:/Users/gomez/Development/todo-planner` (on `main`); worktrees go in `C:/Users/gomez/Development/.worktrees/todo-planner/`.
- The user plays with the local build: `tools/windows.py install` overwrites the installed
  `todo-planner_<version>.zip` (same name as the portal's). Keep `todo-manager` disabled in the mod list.
- Merging publishes nothing. **Publish only when the user asks**, from an up-to-date `main`, with
  `tools/publish.py release` (see `docs/development.md`, "Preparing a release"): go through its release
  checklist (changelog, portal page, summary, screenshots, README, dependencies), bump `info.json`, date the top
  changelog entry, show the user the changelog entry and the portal changes, merge, `release --dry-run`, then
  `release`. The portal text is `info.json` (title, summary)
  plus `docs/mod-portal.md` (description, first heading dropped); keep that page in sync with features and run
  `publish.py details` after changing it. Its screenshots are raw GitHub URLs on `main`; the gallery is
  replaced with `publish.py images <folder>`.
- The API key is in `~/.factorio-api-key` (needs `ModPortal: Upload Mods` and `ModPortal: Edit Mods`); never
  print, log or commit it. The documented API can hide a mod (`deprecated`) but has no delete endpoint.
- Back up a save (`%APPDATA%/Factorio/saves-backup/`) before any step that could change it.

## Tests

- `tests/model_checks.lua` (model), `tests/engine_smoke.lua` (GUI flows, save/reload, migrations),
  `tests/production_*.lua`, `tests/factopedia_checks.lua`, upgrade checks from legacy/V1 saves. They log
  `TODO_*_OK` markers that the runners check.
- Add tests for new behaviour. Fixtures set `store.get().automation = {}` so older expectations about manual
  parent statuses still hold; automation is tested explicitly.
- `location_manager.navigate` refuses chunks the player's force has not charted (remote view would be black).
  `engine_smoke.lua` charts the spawn area and waits for it before its checks start, so the runtime step runs
  with `--test-ticks 600` and finishes early through `script.finish_test()`.
- `tests/captures/*.lua` are screenshot scenarios for `tools/windows.py capture`; use them to check layout
  changes visually.

## Factorio API notes learned here

- No drag or mouse-down events; `on_gui_click` carries `button`, `shift`, `control`, `alt`.
- An empty tooltip reads back as `nil`; numeric parameters of localised strings read back as strings.
- Frame styles have no `vertical_spacing` (flows do).
- The mod's `on_load` replaces the `on_tick` handler; scenarios use `script.on_nth_tick`.
- An event raised while a mod's code runs (e.g. `on_gui_closed` when a remote call sets `player.opened`) reaches
  the other mods but not the one running. Test another mod's reactions with a stand-in in a separate mod.
- Launching the Steam binary with a GUI needs `SteamAppId=427520` in the environment, otherwise Steam
  restarts the game without the command-line arguments.

## Upstream releases

Upstream sometimes publishes on the portal before pushing to GitHub. Upstream's versions no longer match ours,
so the mod manager does not flag them: check the portal page now and then. To merge a release: download it from
`https://mods.factorio.com/api/mods/todo-manager/full` (the download URL needs the player's
`service-username`/`service-token` from `%APPDATA%/Factorio/player-data.json` and a non-Python User-Agent;
never print or commit the token), verify its `sha1`, overlay the zip on a branch, commit it as
`chore(upstream): import <version>`, rebase or merge the fork work, run the tests. When merging, keep our
`info.json`, `locale/*/todo-planner.cfg` (upstream ships `todo-manager.cfg`), the `todo-planner-` prototype
prefix and `changelog.txt` (add a line crediting the merged upstream version). Upstream PRs from the old
fork `jorexe/todo`: Kardorio/todo#5 (icon picker) and #6 (reordering); delete that fork once both are closed.
