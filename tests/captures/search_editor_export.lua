local runtime = require("scripts.runtime")
local tasks = require("scripts.task_manager")
local window = require("gui.main_window")
local editor = require("gui.task_editor")
local settings = require("gui.settings_window")
local exchange_window = require("gui.exchange_window")
local store = require("scripts.storage")

local shots = {
  {tick = 60, path = "fork2-search.png"},
  {tick = 120, path = "fork2-editor.png"},
  {tick = 180, path = "fork2-settings.png"},
  {tick = 240, path = "fork2-export.png"},
}

local function create(title, player, parent, production, status)
  local task = assert(tasks.create(title, player, game.tick, parent and parent.id, false))
  if production then assert(tasks.update(task.id, {production = production})) end
  if status then assert(tasks.update(task.id, {status = status})) end
  return task
end

local function seed(player)
  local smelting = create("Iron smelting column", player, nil, {type = "item", name = "iron-plate", quantity = 30})
  local belts = create("Ore belts", player, smelting, {type = "item", name = "transport-belt", quantity = 200})
  create("Balance the splitters", player, belts)
  create("Overflow to chests", player, belts)
  create("Copper smelting", player, nil, {type = "item", name = "copper-plate", quantity = 30})
  create("[item=iron-chest] Chest wagon ratios", player)
end

local function prepare(player, tick)
  if tick == 30 then
    seed(player)
    runtime.command{player_index = player.index}
    store.player(player.index).search = "belt"
    player.gui.screen.todo_manager_window.todo_toolbar.todo_search.text = "belt"
    window.render(player)
  elseif tick == 90 then
    window.close(player)
    editor.open(player)
  elseif tick == 150 then
    editor.close(player)
    settings.open(player)
  elseif tick == 210 then
    settings.close(player)
    exchange_window.open_export(player)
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
