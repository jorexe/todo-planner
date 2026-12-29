local M = {}
local preserving = {}

-- Vanilla size of frame action and tool buttons; every small icon button of the mod uses it.
M.button_size = 24
-- Tool buttons beside a drop-down match its height, as in the base game.
M.field_button_size = 28

M.status_colors = {
  TODO = {r = 0.95, g = 0.95, b = 0.95},
  IN_PROGRESS = {r = 0.95, g = 0.95, b = 0.95},
  DONE = {r = 0.4, g = 0.85, b = 0.4},
  IGNORED = {r = 0.55, g = 0.55, b = 0.55}
}

function M.is_preserving(index)
  return preserving[index] == true
end

-- Cards beside the editor form (production, Factory Planner) need a wide screen, otherwise they go in the form.
local side_min_width = 960

function M.editor_column(pane, player)
  local wide = player.display_resolution.width / player.display_scale >= side_min_width
  return wide and pane.parent.todo_side or pane
end

-- Runs action while runtime.closed ignores our windows losing player.opened.
local function while_preserving(player, action)
  local previous = preserving[player.index]
  preserving[player.index] = true
  local ok, result, err = pcall(action)
  preserving[player.index] = previous
  if not ok then error(result) end
  return result, err
end

function M.preserve_window(player, action)
  local frame
  for _, name in ipairs({"todo_manager_window", "todo_manager_editor", "todo_manager_production"}) do
    local candidate = player.gui.screen[name]
    if candidate and player.opened == candidate then frame = candidate break end
  end
  if not frame then return action() end
  return while_preserving(player, function()
    local value, reason = action()
    if frame.valid then player.opened = frame end
    return value, reason
  end)
end

-- Another mod's window takes player.opened: reacting to ours closing (going back a page) would reopen one over it.
-- The caller closes our windows afterwards.
function M.hand_over(player, action)
  return while_preserving(player, action)
end

function M.target_sprite(task)
  local value = task.production
  local sprite = value and value.type .. "/" .. value.name
  return sprite and helpers.is_valid_sprite_path(sprite) and sprite or nil
end

local function after_icon(title, sprite)
  local kind, name = sprite:match("^([^/]+)/(.+)$")
  local head, rest = title:match("^%s*(%b[])%s*(.*)$")
  if head == "[" .. kind .. "=" .. name .. "]" or head == "[img=" .. sprite .. "]" then return rest end
end

function M.icon_title(title, sprite)
  if not sprite or after_icon(title, sprite) then return title end
  return "[img=" .. sprite .. "] " .. title
end

function M.plain_title(title, sprite)
  return sprite and after_icon(title, sprite) or title
end

function M.tags(action, id)
  return {todo_action = action, task_id = id}
end

function M.button(parent, action, caption, id, tooltip)
  return parent.add{type = "button", name = "todo_" .. action, caption = caption,
    tooltip = tooltip, tags = M.tags(action, id)}
end

function M.sprite(parent, action, sprite, id, tooltip)
  if parent.tags.todo_header then
    local light = {add = "add_white", track_button = "track_button_white"}
    sprite = light[sprite] or sprite
  end
  local button = parent.add{type = "sprite-button", name = "todo_" .. action,
    sprite = (sprite:find("/") or sprite:find("^todo%-planner%-") or sprite:find("^fp_")) and sprite or "utility/" .. sprite,
    style = parent.tags.todo_header and "frame_action_button" or "tool_button", tooltip = tooltip,
    tags = M.tags(action, id)}
  button.style.size = {M.button_size, M.button_size}
  if not parent.tags.todo_header then button.style.padding = 2 end
  return button
end

function M.field_sprite(parent, action, sprite, id, tooltip)
  local button = M.sprite(parent, action, sprite, id, tooltip)
  button.style.size = {M.field_button_size, M.field_button_size}
  return button
end

function M.header(frame, caption, fixed)
  local header = frame.add{type = "flow", direction = "horizontal", tags = {todo_header = true}}
  header.add{type = "label", caption = caption, style = "frame_title"}
  local dragger = header.add{type = "empty-widget", style = not fixed and "draggable_space_header" or nil}
  dragger.style.horizontally_stretchable = true
  dragger.style.height = 24
  if not fixed then dragger.drag_target = frame end
  return header
end

function M.owns(element)
  while element and element.valid do
    if element.name == "todo_manager_window" or element.name == "todo_manager_panel"
      or element.name == "todo_manager_delete"
      or element.name == "todo_manager_settings"
      or element.name == "todo_manager_exchange"
      or element.name == "todo_manager_confirm"
      or element.name == "todo_manager_toast"
      or element.name == "todo_manager_editor"
      or element.name == "todo_manager_production"
      or element.name == "todo_manager_target_picker"
      or element.name == "todo_manager_open" or element.name == "todo_manager_toggle_panel" then
      return true
    end
    element = element.parent
  end
  return false
end

function M.clamp(player, location, width, height)
  local resolution, scale = player.display_resolution, player.display_scale
  return {
    x = math.max(0, math.min(location.x, resolution.width - width * scale)),
    y = math.max(0, math.min(location.y, resolution.height - height * scale))
  }
end

return M
