# UI guidelines

Todo Planner lives inside Factorio's GUI, so it should look and behave like the base game and like the rest of
this mod. Every change that adds or changes a window, card, row, button or message follows this page.
`CLAUDE.md` ("GUI changes") says when to check it; the `ui-reviewer` agent (`.claude/agents/ui-reviewer.md`)
reviews against it.

## Principles

- **Vanilla first.** Use the base game's styles: `inside_shallow_frame` cards, `heading_2_label` headings,
  `tool_button` icon buttons (`common.sprite`, `common.button_size`; `common.field_sprite` beside a drop-down),
  `frame_action_button` in headers,
  `transparent_slot` for item icons, `confirm_button` only for the primary action. Reuse the colours already in
  use (status colours in `gui/common.lua`, the editor's warning orange and error red, grey hints).
- **One primary action per window.** In the editor that is Save. Secondary actions are small icon buttons with a
  tooltip, placed next to what they act on, never a full-width button competing with Save.
- **Show it once.** Don't repeat an icon, name or number that is already visible (a drop-down item already shows
  its icon; a card heading already names the feature).
- **Group by meaning.** Related controls share a card. The editor has three columns: where (location card,
  left), what (the form, middle), how to build it (production and Factory Planner cards, right).
- **Short form column.** The middle column should not need to scroll to reach Save on a common screen. Put
  optional or bulky content in a card in the side column.
- **Explain, don't fail.** Disable an action that can't run yet and say why in its tooltip ("Save the task to open
  this factory"), rather than letting the click fail with an error. Errors are for things the player couldn't
  foresee.
- **Reference sizes.** Small icon buttons 24 (`common.button_size`, padding 2), but 28 beside a drop-down to match
  its height (`common.field_button_size`); item icons 28 (`transparent_slot`); editor cards 300 wide with padding
  12 (276 of content); a drop-down beside one 28 button 244, beside two 212 (both fill the 276); the form column 340.
- **Icons.** Glyphs on light tool buttons are about 16 px and dark (the base game's tool glyph colour), not bold
  side-menu pictograms. Prefer icons players know from the base game (the research flask for recipes that need
  research), and put a filter or action next to what it acts on.
- **Text.** Sentence case. Short labels and buttons; messages that explain something are full sentences. Every
  string is a locale key in all 12 languages.

## Every state

Design and test each state, not only the happy path:

- Empty: nothing chosen, nothing to choose (say why the list is empty).
- Missing: an optional mod not installed, a linked object deleted, a prototype removed by a mod change.
- Not allowed: another player's data in multiplayer, a dirty editor, a dialog of another mod in the way.
- Too much: long names (wrap or truncate, never widen the window), many icons (cap them and show "+N"), deep
  subtask trees, many pinned tasks.
- Small screens: below 960 GUI pixels wide the side cards move into the form (`common.editor_column`), below 740
  the location card does too. Check both.

## Checking a change

1. Capture it: add or update a scenario in `tests/captures/`, then run `python -I tools/windows.py capture <scenario>`
   three times: default (wide), `--size 700x800 --out tmp/captures/narrow` (the GUI scale makes that about 933 GUI
   pixels: side cards in the form) and `--size 540x800 --out tmp/captures/narrower` (below 740: one column).
2. Look at every screenshot yourself and compare it with this page.
3. Ask the `ui-reviewer` agent for a review of the plan (new UI) and of the screenshots (before the PR). Apply what
   you agree with; say in the PR what you left and why.
4. Engine tests cover the states above (element visibility, captions, tooltips, enabled flags, wide and narrow
   placement via `editor.resize` with a fake resolution).
