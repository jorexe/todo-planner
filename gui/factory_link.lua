local common = require("gui.common")
local factory_planner = require("integrations.factory_planner")
local M = {}
local card_width = 300
local content_width = 276
local dropdown_width = 244  -- with the 28 px button: the card's 276 px content width
local product_size = 28
local max_products = 5
local warning_color = {r = 1, g = 0.75, b = 0.25}
local hint_color = {r = 0.65, g = 0.65, b = 0.65}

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

function M.card(pane)
  local side = pane.parent.todo_side
  return side and side.todo_factory_card or pane.todo_factory_card
end

-- On a narrow screen the card sits in the form, right after the production card it belongs with.
local function add_card(pane, player)
  local column = common.editor_column(pane, player)
  local production = column == pane and pane.todo_production
  local card = column.add{type = "frame", name = "todo_factory_card", direction = "vertical",
    style = "inside_shallow_frame", index = production and production.get_index_in_parent() + 1 or nil}
  card.style.width = card_width
  card.style.padding = 12
  return card
end

local function add_selector(card, player, link)
  card.add{type = "label", caption = {"todo.factory-heading"}, style = "heading_2_label", tooltip = {"todo.factory-help"}}
  local row = card.add{type = "flow", name = "todo_factory_row", direction = "horizontal"}
  row.style.vertical_align = "center"
  local values, items, selected = choices(player, link)
  row.add{type = "drop-down", name = "todo_factory", items = items, selected_index = selected,
    tooltip = {"todo.factory-help"}, tags = {todo_action = "factory_link", values = values}}.style.width = dropdown_width
  common.field_sprite(row, "open_factory", factory_planner.sprite())
end

local function add_summary(card)
  local info = card.add{type = "flow", name = "todo_factory_info", direction = "horizontal"}
  info.style.vertical_align = "center"
  info.style.horizontal_spacing = 8
  info.add{type = "flow", name = "todo_factory_products", direction = "horizontal"}
  info.add{type = "label", name = "todo_factory_recipes"}
  local status = card.add{type = "label", name = "todo_factory_status"}
  status.style.single_line = false
  status.style.maximal_width = content_width
end

-- Only with Factory Planner: without it a saved link stays in the task, untouched, until Factory Planner is back.
function M.create(pane, player, link)
  if not factory_planner.available() then return end
  local card = add_card(pane, player)
  add_selector(card, player, link)
  add_summary(card)
  M.refresh(pane, player)
end

function M.selected(pane)
  local card = M.card(pane)
  if not card then return nil end
  local dropdown = card.todo_factory_row.todo_factory
  return dropdown.tags.values[dropdown.selected_index] or false
end

function M.layout(pane, player)
  local card = M.card(pane)
  if not card or card.parent == common.editor_column(pane, player) then return end
  local link = M.selected(pane)
  card.destroy()
  M.create(pane, player, link or nil)
end

local function show_products(flow, sprites)
  flow.clear()
  for index, sprite in ipairs(sprites) do
    if index > max_products then
      flow.add{type = "label", caption = "+" .. (#sprites - max_products)}
      return
    end
    local kind, name = sprite:match("^([^/]+)/(.+)$")
    flow.add{type = "sprite-button", sprite = sprite, style = "transparent_slot",
      elem_tooltip = {type = kind, name = name}}.style.size = product_size
  end
end

-- The products only add information when they aren't just the task's own goal, already shown in its title.
local function repeats_goal(pane, products)
  local goal = pane.tags.production
  return #products == 1 and goal and products[1] == goal.type .. "/" .. goal.name
end

local function show_summary(pane, info, summary)
  info.visible = summary ~= nil
  if not summary then return end
  info.todo_factory_products.visible = not repeats_goal(pane, summary.products)
  show_products(info.todo_factory_products, summary.products)
  info.todo_factory_recipes.caption = {"todo.factory-recipes", summary.recipes}
end

local function status(player, link, state)
  if not link then
    return #factory_planner.open_factories(player) == 0 and {"todo.factory-empty"} or nil, hint_color
  end
  if not state then return {"todo.factory-missing"}, warning_color end
  if state.archived then return {"todo.factory-archived-info"}, hint_color end
  if not state.summary then return {"todo.factory-unreadable"}, warning_color end
  if not factory_planner.owned(player, link) then return {"todo.factory-owner-only", owner_name(link)}, hint_color end
  return nil
end

-- Opening leaves the editor, so it needs a saved task (a new choice of factory is an unsaved change too).
local function open_blocker(pane, link, exists)
  if not exists then return {"todo.factory-missing"} end
  if link.player_index ~= pane.player_index then return {"todo.factory-owner-only", owner_name(link)} end
  if pane.tags.dirty then return {"todo.factory-save-to-open"} end
end

-- Runs on every edit (the editor marks itself dirty), so it reads no factory: refresh keeps what it needs in tags.
function M.refresh_open(pane)
  local card = M.card(pane)
  if not card then return end
  local link = M.selected(pane)
  local open = card.todo_factory_row.todo_open_factory
  open.visible = link ~= false
  if not link then return end
  local blocker = open_blocker(pane, link, card.tags.exists)
  open.enabled = blocker == nil
  open.tooltip = blocker or {"todo.factory-open-help", card.tags.name}
end

function M.refresh(pane, player)
  local card = M.card(pane)
  if not card then return end
  local link = M.selected(pane)
  local state = link and factory_planner.read(link) or nil
  local summary = state and state.summary
  local exists = state ~= nil
  show_summary(pane, card.todo_factory_info, summary)
  local message, color = status(player, link, state)
  card.todo_factory_status.visible = message ~= nil
  card.todo_factory_status.caption = message or ""
  card.todo_factory_status.style.font_color = color or hint_color
  card.tags = {exists = exists, name = summary and summary.name or link and link.name or ""}
  M.refresh_open(pane)
end

return M
