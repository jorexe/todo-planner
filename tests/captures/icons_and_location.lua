local runtime = require("scripts.runtime")
local tasks = require("scripts.task_manager")
local editor = require("gui.task_editor")
local store = require("scripts.storage")

local shots = {
  {tick = 60, path = "fork3-list.png"},
  {tick = 120, path = "fork3-editor.png"},
}

local function create(title, player, parent, production)
  local task = assert(tasks.create(title, player, game.tick, parent and parent.id, false))
  if production then assert(tasks.update(task.id, {production = production})) end
  return task
end

local function seed(player)
  local circuits = create("[item=electronic-circuit] Green circuits", player, nil,
    {type = "item", name = "electronic-circuit", quantity = 100})
  create("Test", player, circuits)
  create("Copper cable", player, circuits, {type = "item", name = "copper-cable", quantity = 300})
  create("Steel plate", player, nil, {type = "item", name = "steel-plate", quantity = 50})
  create("[item=iron-chest] Chest wagon ratios", player)
  local prefs = store.player(player.index)
  prefs.pinned[circuits.id], prefs.panel_visible, prefs.panel_locked = true, true, true
end

local function prepare(player, tick)
  if tick == 30 then
    seed(player)
    runtime.refresh()
    runtime.command{player_index = player.index}
  elseif tick == 90 then
    runtime.clicked{player_index = player.index, element = player.gui.screen.todo_manager_window.todo_tree
      .branch_1.task_1.todo_edit, button = defines.mouse_button_type.left}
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
  if tick == 140 then helpers.write_file("capture-done.txt", "OK\n") end
end)
