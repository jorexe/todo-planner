local runtime = require("scripts.runtime")
local tasks = require("scripts.task_manager")
local store = require("scripts.storage")
local main_window = require("gui.main_window")

local shots = {
  {tick = 60, path = "status-list.png"},
  {tick = 120, path = "status-editor.png"},
  {tick = 180, path = "status-subtask.png"},
  {tick = 240, path = "status-archive.png"},
  {tick = 300, path = "status-undo.png"},
}

local function create(title, player, parent, production, status)
  local task = assert(tasks.create(title, player, game.tick, parent and parent.id, false))
  if production then assert(tasks.update(task.id, {production = production})) end
  if status then assert(tasks.update(task.id, {status = status})) end
  return task
end

local function seed(player)
  local circuits = create("Green circuits", player, nil, {type = "item", name = "electronic-circuit", quantity = 100})
  local cable = create("Copper cable", player, circuits, {type = "item", name = "copper-cable", quantity = 300}, "IN_PROGRESS")
  create("Smelt copper", player, cable, nil, "DONE")
  storage.capture_belt = create("Iron plate belt", player, circuits).id
  create("Hand-craft furnaces", player, circuits, nil, "DONE")
  create("Old layout", player, circuits, nil, "IGNORED")
  create("Steel plate", player, nil, {type = "item", name = "steel-plate", quantity = 50})
  create("Starter base", player, nil, nil, "DONE")
  local prefs = store.player(player.index)
  prefs.pinned[circuits.id], prefs.pinned[cable.id], prefs.panel_visible, prefs.panel_locked = true, true, true, true
  storage.capture_root, storage.capture_child = circuits.id, cable.id
end

local function click(player, element)
  runtime.clicked{player_index = player.index, element = element, button = defines.mouse_button_type.left}
end

local function prepare(player, tick)
  if tick == 30 then
    seed(player)
    runtime.refresh()
    runtime.command{player_index = player.index}
  elseif tick == 90 then
    local row = player.gui.screen.todo_manager_window.todo_tree["branch_" .. storage.capture_root]["task_" .. storage.capture_root]
    click(player, row.todo_edit)
  elseif tick == 150 then
    local pane = player.gui.screen.todo_manager_editor.todo_body.todo_editor
    click(player, pane.todo_subtasks["subtask_" .. storage.capture_child].todo_open_task)
  elseif tick == 210 then
    runtime.command{player_index = player.index}
    main_window.toggle_archive(player)
  elseif tick == 270 then
    main_window.toggle_archive(player)
    local tree = player.gui.screen.todo_manager_window.todo_tree
    click(player, tree["branch_" .. storage.capture_root]["task_" .. storage.capture_belt].todo_status.todo_status_DONE)
  end
end

script.on_nth_tick(1, function(event)
  local player = game.get_player(1)
  if not player then return end
  storage.capture_start = storage.capture_start or event.tick
  local tick = event.tick - storage.capture_start
  prepare(player, tick)
  for _, shot in ipairs(shots) do
    if tick == shot.tick then
      local size = player.display_resolution
      game.take_screenshot{player = player, resolution = {size.width, size.height}, show_gui = true, path = shot.path,
        force_render = true}
    end
  end
  if tick == 320 then helpers.write_file("capture-done.txt", "OK\n") end
end)
