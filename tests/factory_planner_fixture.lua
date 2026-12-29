-- A stand-in for Factory Planner's "fp-interface" (2.1.24), run by the fixture mod so that, as with the real mod,
-- its window and on_gui_closed handler live in another Lua state. One open and one archived factory.
local state = {opened = {}, appeared = {}, exported = {}}
local frame_name = "fp_frame_main_dialog"  -- the real window's name: Todo Planner watches it

-- Mirrors Factory Planner's main_dialog.toggle: shown windows become player.opened, closing one hides it.
local function toggle(player)
  local frame = player.gui.screen[frame_name]
  if not frame then
    player.opened = player.gui.screen.add{type = "frame", name = frame_name}
    return
  end
  frame.visible = not frame.visible
  player.opened = frame.visible and frame or nil
end

local function item(category, name)
  return {class = "FactoryItem", category = category, proto = {name = name, category = "item"}}
end

local many_products = {"iron-gear-wheel", "copper-cable", "electronic-circuit", "steel-plate", "stone-brick",
  "iron-chest", "pipe"}

local function items()
  if not state.many then return {item("product", "iron-gear-wheel"), item("ingredient", "iron-plate")} end
  local result = {}
  for index, name in ipairs(many_products) do result[index] = item("product", name) end
  return result
end

-- Any player may read a factory, as with Factory Planner; only its owner opens it.
local function export_factory(_, id)
  state.exported[#state.exported + 1] = id
  if id == 12 then error("export failed") end  -- as Factory Planner 2.1.24 does for some archived factories
  if id ~= 11 or state.deleted then return nil end
  if state.broken then error("export failed") end  -- as Factory Planner 2.1.24 does for some archived factories
  return {id = 11, name = "Gears", items = items(),
    top_floor = {class = "Floor", lines = {{class = "Line", done = true},
      {class = "Floor", lines = {{class = "Line", done = false}, {class = "Line", done = true}}}}}}
end

local interface = {
  get_factories = function()  -- every player has the same factories here, so others' links read like their owners'
    if state.empty then return {} end
    local archived = {id = 12, name = "Old smelting", district = "Nauvis", archived = true}
    if state.deleted then return {archived} end
    return {{id = 11, name = "Gears", district = "Nauvis", archived = false}, archived}
  end,
  export_factory = export_factory,
  -- Events don't reach the mod that is running, so a window another mod opens in reaction to ours closing would
  -- go unnoticed here (in Factory Planner it hides its window). Record such windows instead.
  open_factory = function(player_index, id)
    state.opened[#state.opened + 1] = id
    if state.refuse then return false end
    local player = game.get_player(player_index)
    local before = {}
    for _, child in pairs(player.gui.screen.children) do before[child.index] = true end
    local frame = player.gui.screen[frame_name]
    if not (frame and frame.visible) then toggle(player) end
    for _, child in pairs(player.gui.screen.children) do
      if not before[child.index] and child.name ~= frame_name then state.appeared[#state.appeared + 1] = child.name end
    end
    return true
  end
}

script.on_event(defines.events.on_gui_closed, function(event)
  local element = event.element
  if element and element.valid and element.name == frame_name and element.visible then
    toggle(game.get_player(event.player_index))
  end
end)

remote.add_interface("todo-factory-planner-fixture", {
  install = function()
    state = {opened = {}, appeared = {}, exported = {}}
    remote.add_interface("fp-interface", interface)
  end,
  uninstall = function() remote.remove_interface("fp-interface") end,
  set = function(key, value) state[key] = value end,
  opened = function() return state.opened end,
  appeared = function() return state.appeared end,
  exported = function() return state.exported end,
  shown = function(player_index)
    local frame = game.get_player(player_index).gui.screen[frame_name]
    return frame ~= nil and frame.visible and game.get_player(player_index).opened == frame
  end,
  -- Factory Planner keeps its window and hides it, so the next open goes through toggle's other branch.
  hide = function(player_index)
    local player = game.get_player(player_index)
    local frame = player.gui.screen[frame_name]
    if not frame then return end
    frame.visible = false
    if player.opened == frame then player.opened = nil end
  end
})
