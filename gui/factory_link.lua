local common = require("gui.common")
local factory_planner = require("integrations.factory_planner")
local M = {}
local card_width = 300
local content_width = 276
local dropdown_width = 238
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
  common.sprite(row, "open_factory", factory_planner.sprite())
end

local function add_summary(card)
  local info = card.add{type = "flow", name = "todo_factory_info", direction = "vertical"}
  local row = info.add{type = "flow", name = "todo_factory_summary", direction = "horizontal"}
  row.style.vertical_align = "center"
  row.add{type = "flow", name = "todo_factory_products", direction = "horizontal"}
  row.add{type = "empty-widget"}.style.horizontally_stretchable = true
  row.add{type = "label", name = "todo_factory_progress"}
  info.add{type = "progressbar", name = "todo_factory_bar"}.style.width = content_width
  local status = card.add{type = "label", name = "todo_factory_status"}
  status.style.single_line = false
  status.style.maximal_width = content_width
end

-- keep: the card already exists and moves (resize), so a cleared link stays editable without Factory Planner.
function M.create(pane, player, link, keep)
  if not link and not keep and not factory_planner.available() then return end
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
  M.create(pane, player, link or nil, true)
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

local function show_summary(info, summary)
  info.visible = summary ~= nil
  if not summary then return end
  show_products(info.todo_factory_summary.todo_factory_products, summary.products)
  info.todo_factory_summary.todo_factory_progress.caption = {"todo.factory-progress", summary.done, summary.total}
  info.todo_factory_bar.value = summary.total > 0 and summary.done / summary.total or 0
end

local function status(player, link, summary)
  if not link then
    return #factory_planner.open_factories(player) == 0 and {"todo.factory-empty"} or nil, hint_color
  end
  if not factory_planner.available() then return {"todo.factory-unavailable"}, warning_color end
  if not summary then return {"todo.factory-missing"}, warning_color end
  if not factory_planner.owned(player, link) then return {"todo.factory-owner-only", owner_name(link)}, hint_color end
  return nil
end

-- Opening leaves the editor, so it needs a saved task (a new choice of factory is an unsaved change too).
local function open_blocker(pane, link, readable)
  if not factory_planner.available() then return {"todo.factory-unavailable"} end
  if not readable then return {"todo.factory-missing"} end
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
  local blocker = open_blocker(pane, link, card.tags.readable)
  open.enabled = blocker == nil
  open.tooltip = blocker or {"todo.factory-open-help", card.tags.name}
end

function M.refresh(pane, player)
  local card = M.card(pane)
  if not card then return end
  local link = M.selected(pane)
  local summary = link and factory_planner.summary(link) or nil
  show_summary(card.todo_factory_info, summary)
  local message, color = status(player, link, summary)
  card.todo_factory_status.visible = message ~= nil
  card.todo_factory_status.caption = message or ""
  card.todo_factory_status.style.font_color = color or hint_color
  card.tags = {readable = summary ~= nil, name = summary and summary.name or ""}
  M.refresh_open(pane)
end

return M
