local runtime = require("scripts.runtime")
local tasks = require("scripts.task_manager")
local settings = require("gui.settings_window")
local store = require("scripts.storage")

local shots = {
  {tick = 60, path = "fork4-list.png"},
  {tick = 120, path = "fork4-dialog.png"},
  {tick = 180, path = "fork4-editor.png"},
  {tick = 240, path = "fork4-settings.png"},
}

local function create(title, player, parent, production, status)
  local task = assert(tasks.create(title, player, game.tick, parent and parent.id, false))
  if production then assert(tasks.update(task.id, {production = production})) end
  if status then assert(tasks.update(task.id, {status = status})) end
  return task
end

local function seed(player)
  local circuits = create("Green circuits", player, nil, {type = "item", name = "electronic-circuit", quantity = 100})
  create("Copper cable", player, circuits, {type = "item", name = "copper-cable", quantity = 300}, "IN_PROGRESS")
  create("Iron plate belt", player, circuits)
  create("Hand-craft furnaces", player, circuits, nil, "DONE")
  create("Steel plate", player, nil, {type = "item", name = "steel-plate", quantity = 50})
  create("Starter base", player, nil, nil, "DONE")
  local prefs = store.player(player.index)
  prefs.pinned[circuits.id], prefs.panel_visible, prefs.panel_locked = true, true, true
  storage.capture_root = circuits.id
end

local function row(player, id)
  return player.gui.screen.todo_manager_window.todo_tree["branch_" .. storage.capture_root]["task_" .. id]
end

local function prepare(player, tick)
  if tick == 30 then
    seed(player)
    runtime.refresh()
    runtime.command{player_index = player.index}
  elseif tick == 90 then
    runtime.clicked{player_index = player.index,
      element = row(player, storage.capture_root).todo_status.todo_status_DONE}
  elseif tick == 150 then
    runtime.clicked{player_index = player.index,
      element = player.gui.screen.todo_manager_confirm.todo_confirm_actions.todo_cancel_finish}
    runtime.clicked{player_index = player.index, element = row(player, storage.capture_root).todo_edit,
      button = defines.mouse_button_type.left}
  elseif tick == 210 then
    runtime.clicked{player_index = player.index,
      element = player.gui.screen.todo_manager_editor.todo_editor_header.todo_close_editor}
    settings.open(player)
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
  if tick == 260 then helpers.write_file("capture-done.txt", "OK\n") end
end)
