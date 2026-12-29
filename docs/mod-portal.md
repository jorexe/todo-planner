# Todo Planner

Your factory's to-do list, inside the game. Write down what you want to build, break it
into steps from its recipe, pin what you are working on and tick it off in one click.

Based on [Todo Manager](https://mods.factorio.com/mod/todo-manager) by Kardorio, with
status buttons, undo, an archive, search, a next-task button, export/import and many smaller
improvements. Todo Planner cannot be enabled together with Todo Manager.

## Capture a goal in seconds

- **Ctrl + Shift + click** any item, fluid or recipe icon (inventory, Factoriopedia, other
  mods' windows) to create a task for it, with its name and icon already filled in.
- Type **`/todo Fix the iron belt`** to note something where you stand: the task remembers
  the spot and is pinned right away.
- **Enter** saves a task; **Ctrl + Enter** saves it and starts the next one.

![Pinned tasks panel and task list](https://raw.githubusercontent.com/jorexe/todo-planner/main/docs/images/management.png)

## Stay on track

- **▶ In progress, ✔ Done and ✖ Ignore** buttons on every task. Done by mistake? Click **Undo**.
- The **top bar button** always shows your next unfinished task. Right-click it, or press
  **Ctrl + Shift + D**, when it is done.
- **Pin** the tasks you are working on to a compact panel, with their subtasks and progress.
- Finished tasks move to an **Archive**, where you can reopen them. **Search** with Ctrl + F
  and filter by planet.

![Marking a task done, with the next task and an Undo button](https://raw.githubusercontent.com/jorexe/todo-planner/main/docs/images/undo.png)

## Break recipes into steps

Pick a recipe to see its ingredients, then add only the ones you need as subtasks. Nothing is
generated for you and alternative recipes stay your choice. Quantities are per craft; machines
and productivity are not simulated.

![Task editor with recipe ingredients](https://raw.githubusercontent.com/jorexe/todo-planner/main/docs/images/editor.png)

## Remember where the work is

Save a location with any task, preview it in the editor and open it on the map.

![Task editor with a saved location](https://raw.githubusercontent.com/jorexe/todo-planner/main/docs/images/location.png)

## Link your Factory Planner factories

With [Factory Planner](https://mods.factorio.com/mod/factoryplanner) 2.1.24 or newer, link a task to one of your
factories. The editor shows its products and how many recipes it has, and the task list and the pinned tasks
panel get a button that opens the factory in Factory Planner, with Todo Planner's window waiting behind it.
Archived factories are not offered.

## Your plan lives in your save

Tasks are stored in the save and shared by everyone in multiplayer; pins and panel settings
are personal. **Export** all tasks, or one goal, as a string to reuse a plan in another save.
Parent tasks can update themselves when their subtasks start or finish.

![Settings](https://raw.githubusercontent.com/jorexe/todo-planner/main/docs/images/settings.png)

## Details

- Requires Factorio 2.1. Space Age and Factory Planner are optional.
- Available in English, French, German, Russian, Ukrainian, Polish, Czech, Spanish, Brazilian Portuguese, Simplified Chinese, Japanese and Korean.
- Spotted an awkward or wrong translation? Please report it in the discussion tab or open a
  pull request on GitHub.
- Works with the items and recipes of other mods.
- MIT license. Original mod by Kardorio, Todo Planner by jorexe.

---

*The thumbnail and the code were made with the help of AI.*
