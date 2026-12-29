local runtime = require("scripts.runtime")
local tasks = require("scripts.task_manager")
local store = require("scripts.storage")

-- Factory Planner isn't loaded here: a stand-in answers its remote interface.
remote.add_interface("fp-interface", {
  get_factories = function()
    return {{id = 11, name = "Gears", district = "Nauvis", archived = false},
      {id = 12, name = "[item=electronic-circuit] Green circuits", district = "Nauvis", archived = false},
      {id = 13, name = "Old smelting", district = "Nauvis", archived = true}}
  end,
  export_factory = function(_, id)
    if id ~= 12 then return nil end
    return {id = 12, name = "[item=electronic-circuit] Green circuits", items = {
        {category = "product", proto = {name = "electronic-circuit", category = "item"}},
        {category = "product", proto = {name = "copper-cable", category = "item"}}},
      top_floor = {class = "Floor", lines = {{class = "Line", done = true}, {class = "Line", done = true},
        {class = "Line", done = false}, {class = "Line", done = false}, {class = "Line", done = false}}}}
  end,
  open_factory = function() return true end
})

local shots = {
  {tick = 60, path = "factory-link-list.png"},
  {tick = 120, path = "factory-link-editor.png"},
}

local function seed(player)
  local circuits = assert(tasks.create("[item=electronic-circuit] Green circuits", player, game.tick, nil, false))
  assert(tasks.update(circuits.id, {factory = {id = 12, player_index = player.index,
    name = "[item=electronic-circuit] Green circuits"}, production = {type = "item", name = "electronic-circuit",
    recipe = "electronic-circuit", quantity = 1}}))
  assert(tasks.create("Copper cable", player, game.tick, circuits.id, false))
  assert(tasks.create("[item=iron-chest] Chest wagon ratios", player, game.tick, nil, false))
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
