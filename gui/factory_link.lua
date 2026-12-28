local common = require("gui.common")
local factory_planner = require("integrations.factory_planner")
local M = {}
local width = 300
local warning_color = {r = 1, g = 0.75, b = 0.25}
local normal_color = {r = 1, g = 1, b = 1}

local function owner_name(link)
  local owner = game.get_player(link.player_index)
  return owner and owner.name or "?"
end

-- The current link stays selectable when the list no longer offers it: archived, missing or another player's.
local function current_caption(player, link, listed)
  if not factory_planner.owned(player, link) then return {"todo.factory-owner", link.name, owner_name(link)} end
  local factory = listed[link.id]
  return factory and {"todo.factory-archived", factory.name} or link.name
end

local function choices(player, link)
  local values, items, selected = {false}, {{"todo.factory-none"}}, 1
  local listed = {}
  for _, factory in ipairs(factory_planner.factories(player)) do listed[factory.id] = factory end
  for _, factory in ipairs(factory_planner.open_factories(player)) do
    values[#values + 1] = factory_planner.link(player, factory)
    items[#items + 1] = factory.name
    if link and factory_planner.owned(player, link) and link.id == factory.id then selected = #values end
  end
  if link and selected == 1 then
    values[#values + 1] = link
    items[#items + 1] = current_caption(player, link, listed)
    selected = #values
  end
  return values, items, selected
end

function M.create(pane, player, link)
  if not link and not factory_planner.available() then return end
  pane.add{type = "label", caption = {"todo.factory-heading"}, style = "heading_2_label", tooltip = {"todo.factory-help"}}
  local values, items, selected = choices(player, link)
  pane.add{type = "drop-down", name = "todo_factory", items = items, selected_index = selected,
    tooltip = {"todo.factory-help"}, tags = {todo_action = "factory_link", values = values}}.style.width = width
  local info = pane.add{type = "flow", name = "todo_factory_info", direction = "vertical"}
  info.add{type = "label", name = "todo_factory_products"}
  local status = info.add{type = "label", name = "todo_factory_status"}
  status.style.single_line = false
  status.style.maximal_width = width
  common.button(info, "open_factory", {"todo.factory-open"}).style.width = 208
  M.refresh(pane, player)
end

local function rich_icons(sprites)
  local icons = {}
  for index, sprite in ipairs(sprites) do icons[index] = "[img=" .. sprite .. "]" end
  return table.concat(icons, " ")
end

function M.selected(pane)
  local dropdown = pane.todo_factory
  return dropdown and dropdown.tags.values[dropdown.selected_index] or false
end

function M.refresh(pane, player)
  if not pane.todo_factory then return end
  local link = M.selected(pane)
  local info = pane.todo_factory_info
  info.visible = link ~= false
  if not link then return end
  local summary = factory_planner.summary(link)
  local products = summary and rich_icons(summary.products) or ""
  info.todo_factory_products.caption = products
  info.todo_factory_products.visible = products ~= ""
  info.todo_factory_status.caption = summary and {"todo.factory-progress", summary.done, summary.total}
    or {factory_planner.available() and "todo.factory-missing" or "todo.factory-unavailable"}
  info.todo_factory_status.style.font_color = summary and normal_color or warning_color
  info.todo_open_factory.visible = summary ~= nil and factory_planner.owned(player, link)
end

return M
