# Todo Planner

Organize your industrial goals in **Factorio 2.1**: tasks, subtasks, locations and
step-by-step recipe breakdowns. Available in English, French, German, Russian,
Ukrainian, Polish, Czech, Spanish, Brazilian Portuguese, Simplified Chinese, Japanese
and Korean.

Todo Planner is based on [Todo Manager](https://mods.factorio.com/mod/todo-manager) by Kardorio (MIT). It adds status buttons, undo, an
archive, search and a planet filter, a next-task button, export/import and more; see the
[changelog](changelog.txt). The two mods cannot be enabled together, and tasks saved by
Todo Manager are not carried over.

## Getting started

- `/todo Build more furnaces` creates a task at your current position and surface, and pins it for you. Remote view is taken into account.
- `/todo` or the mod button in the top bar opens the task manager. The button shows the next unfinished task (the first one in the list, then its first unfinished subtask, down to the deepest one) as "Root › … › Leaf", with its production goal icon. Right-click the button to mark that task done. The settings (gear) can switch it back to **Icon only**.
- The **+** in the header creates a root task; the **+** on a row creates a subtask.
- Each row has three status buttons: **▶ In progress**, **✔ Done** and **✖ Ignore**. The highlighted one is the current status; click it again to set the task back to **To do**. The pinned tasks panel has the ▶ and ✔ buttons too. The **↕** button (or Shift+click on a title) moves a task among its siblings.
- Click a title to open its editor. **Save** applies the changes; closing or **Revert** discards the draft. The title and description fields have an icon picker, so you can insert item, fluid or other rich-text icons. Enter in the title saves; Ctrl+Enter (or **Save & new**) saves and immediately opens a new form at the same level.
- Pin the goals you want to follow in the **pinned tasks panel**. The gear lets you show or hide it, set its width, and lock it in the top-left corner under the mod button bar.
- Done or ignored tasks leave the main list together with their subtasks and move to the **Archive** (the **Archive (N)** header button), newest first. Click the highlighted status of one to reopen it. Finishing a task unpins it, and finished tasks cannot be pinned.
- Marking a task done or ignored while it still has open subtasks asks whether to finish them all.
- After a task is marked done or ignored, a message at the top of the screen shows it and the next task for about 10 seconds, with an **Undo** button that restores the previous statuses (subtasks and parents included) and pins.
- **Ctrl+Shift+D** (rebindable in Settings > Controls) marks the task shown on the top bar button done.
- The editor lists the task's subtasks, done and ignored ones included, with the same status buttons (they apply immediately; the task's own status buttons in the form apply when you save), an **Add subtask** button, and a "‹ Subtask of …" link back to the parent. Save or revert your edits before jumping to another task. Saving or closing a page you reached from another task's page takes you back to that page.
- The bar above the list **searches** titles and descriptions (Ctrl+F); matching tasks stay visible with their parents. Its menu filters goals by **planet** or platform. Every root goal has a planet (by default the filtered planet, otherwise the one you are on; editable in the editor, or "Any planet"), and the top bar button follows the filter.
- The gear can **export** all tasks, or one goal and its subtasks, as a compressed `TODO1…` string (like blueprints), and **import** it into another save. Importing adds tasks without replacing anything; it can optionally reset statuses to **To do** to reuse a plan as a template. Production goals or surfaces missing from the game are dropped.

## Production goals

The selector next to the title chooses an item, fluid or recipe using the native
search. The title is filled in automatically; a custom title is kept. The goal icon is
shown to the left of the task title in the list and the pinned tasks panel. Right-click the
selector to remove the goal without deleting the task.

A single recipe is selected directly. When there are alternatives, you choose the
recipe. The flask button shows or hides unresearched recipes, displayed in red.
The book opens the chosen recipe in Factoriopedia.

In the ingredients, **+** queues the component as a new subtask and **✓** cancels
that before saving. Components already added are marked. Each subtask can then be
broken down the same way, at your own pace. Changing the recipe does not rewrite
existing children.

Hover an icon in Factoriopedia, the inventory or any interface and press
**Ctrl + Shift + left-click** to prepare a task for that prototype. The shortcut can be
changed in Factorio's controls. The **New task** entry of the shortcut bar also
opens an empty form.

## Pinned tasks panel and map

The panel shows only explicitly pinned tasks, as cards with their hierarchy and
progress. Pinning a parent does not pin its children. Clicking a card title or icon
opens the task, even without a production goal; right-clicking it marks the task done,
and the pin button unpins it. The map icon opens its location; Factoriopedia stays
available from the editor. The panel disappears when nothing is pinned. Pins and
panel settings are personal to each player.

The editor previews the saved area: **Use my position**, **Remove location** and
**View on map**. Location changes are applied when saving. Navigating never teleports
your character and keeps the draft. A deleted surface never deletes the task. A place your
force hasn't charted, such as one inside another mod's planning surface, can't be shown in
remote view, so View on map says so instead of opening a black screen.

## Factory Planner

Factory Planner is an optional dependency. With [Factory Planner](https://mods.factorio.com/mod/factoryplanner)
2.1.24 or newer, the editor has a **Factory Planner** card (beside the form, or in it on narrow screens) to link the
task to one of your factories (archived ones are not listed). It shows how many recipes the factory has and its
products (unless they are just the task's own goal), read from Factory Planner whenever the editor opens. The
card's Factory Planner button (once the task is saved), or the one on the task's row and pinned card, opens it
there; Todo Planner's window stays open behind it and gets the focus back when you close Factory Planner.
Factories belong to one player: others see the link, but only the player who linked it can open it. A factory
archived after linking is only named as archived (its details are not read), and a deleted factory is reported in
the editor and can be unlinked. Without Factory Planner none of this shows, and
links are kept for when it is back. Links are not exported, since factory IDs only mean something in their own save.

## Data and rules

All tasks are shared between the players of a game, including across forces. The
creator is informative only: anyone can edit tasks. Tasks and preferences live in the
save, with no external file. Data from earlier versions is migrated on load.

Statuses are **To do**, **In progress**, **Done** and **Ignored**. Progress counts
direct children, excluding ignored ones. Map-wide automation settings (gear) can switch
a parent to **In progress** as soon as one of its subtasks is started, and optionally
mark a parent done when all its subtasks are done.

Deleting opens a dedicated dialog: keep the subtasks by moving direct children up one
level, or delete the whole branch. The button shows how many tasks are affected.
Cancel returns to the untouched draft. If the branch changes during confirmation, the
deletion is blocked and you are asked to reopen it.

The order is stable. To reorder tasks among their siblings, click a task's move button
(or Shift+click its title), then click where it should go among tasks at the same level;
clicking the move button again cancels. There is no depth limit.

Recipes are read from the prototypes of the game and installed mods. Displayed
quantities are theoretical; the mod does not simulate machines, productivity or
by-product balancing. It never adds a whole production chain automatically.

## Installing from source

Run `./build.sh package`, then put `dist/todo-planner_1.2.0.zip` in your mods folder
and enable **Todo Planner**. Restart Factorio after installing to load the shortcut
prototypes.

Archives are built locally and are not versioned.

## Translations

English and French are maintained by hand; the other languages are first drafts that
welcome review. Spotted an awkward or wrong string? Open an issue or a pull request on
`locale/<language>/todo-planner.cfg`. Every catalog must have exactly the keys of
`locale/en`; `./build.sh check` verifies it.

## Development

See the [development guide](docs/development.md) for tests, the development link and
the release checklist, and the [mod portal page](docs/mod-portal.md) for the published
description.

License [MIT](LICENSE) — Kardorio (Todo Manager) and jorexe (Todo Planner).
