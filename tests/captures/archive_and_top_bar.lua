local runtime = require("scripts.runtime")
local tasks = require("scripts.task_manager")
local window = require("gui.main_window")
local mod_gui = require("mod-gui")

local shots = {
  {tick = 60, path = "fork-list.png"},
  {tick = 120, path = "fork-archive.png"},
  {tick = 180, path = "fork-after-complete.png"},
}

local function create(title, player, parent, production, status)
  local task = assert(tasks.create(title, player, game.tick, parent and parent.id, false))
  if production then assert(tasks.update(task.id, {production = production})) end
  if status then assert(tasks.update(task.id, {status = status})) end
  return task
end

local function seed(player)
  local starter = create("Starter base", player, nil, nil, "DONE")
  create("Hand-feed boilers", player, starter, nil, "DONE")
  local smelting = create("Iron smelting column", player, nil, {type = "item", name = "iron-plate", quantity = 30})
  create("[item=stone-furnace] Build 24 furnaces", player, smelting, nil, "DONE")
  local belts = create("Ore belts", player, smelting, {type = "item", name = "transport-belt", quantity = 200})
  create("Balance the splitters", player, belts)
  create("Overflow to chests", player, belts)
  create("[item=iron-chest] Chest wagon ratios", player)
end

local function prepare(player, tick)
  if tick == 30 then
    seed(player)
    runtime.refresh()
    runtime.command{player_index = player.index}
  elseif tick == 90 then
    window.toggle_archive(player)
  elseif tick == 150 then
    window.toggle_archive(player)
    runtime.clicked{player_index = player.index, element = mod_gui.get_button_flow(player).todo_manager_open,
      button = defines.mouse_button_type.right}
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
  if tick == 200 then helpers.write_file("capture-done.txt", "OK\n") end
end)
