local tasks = require("scripts.task_manager")
local store = require("scripts.storage")
local locations = require("scripts.location_manager")
local common = require("gui.common")
local production_fields = require("gui.production_fields")
local location_preview = require("gui.location_preview")
local factory_link = require("gui.factory_link")
local production = require("scripts.production_manager")
local filter = require("scripts.task_filter")
local status_buttons = require("gui.status_buttons")
local M = {}
local subtask_title_width = 196
local untouched_actions = {filter_recipes = true, recipe_factopedia = true}

local function holder(player)
  local frame = player.gui.screen.todo_manager_editor
  return frame and frame.todo_body.todo_editor
end

local function refresh_preview(player)
  local pane = holder(player)
  if not pane then return end
  local wide = player.display_resolution.width / player.display_scale >= 740
  location_preview.refresh(pane.parent.todo_location_side, pane.tags, wide)
  location_preview.refresh(pane.todo_location_inline, pane.tags, not wide)
end

function M.close(player)
  local confirmation = player.gui.screen.todo_manager_delete
  if confirmation then confirmation.destroy() end
  local frame = player.gui.screen.todo_manager_editor
  if frame then frame.destroy() end
end

function M.is_window(element)
  return element and element.valid and element.name == "todo_manager_editor"
end

function M.resize(player)
  local pane = holder(player)
  if not pane then return end
  pane.style.width = 340
  pane.style.top_padding = 12
  pane.style.maximal_height = math.max(180, math.min(570, player.display_resolution.height / player.display_scale - 150))
  refresh_preview(player)
  production_fields.layout(pane, player)
  factory_link.layout(pane, player)  -- placed after the production card
  production_fields.layout(pane, player)  -- the ingredient list leaves room for the card in the side column
end

local function field(parent, caption, spec)
  parent.add{type = "label", caption = {caption}}
  return parent.add(spec)
end

local function planet_field(pane, player, task)
  local values, items, selected = {false}, {{"todo.planet-any"}}, 1
  local scope = task and task.surface_scope or (not task and (filter.surface(player) or player.surface.index)) or nil
  for _, surface in ipairs(locations.planets()) do
    values[#values + 1] = surface.index
    items[#items + 1] = locations.surface_name(surface)
    if surface.index == scope then selected = #values end
  end
  pane.add{type = "label", caption = {"todo.planet"}}
  pane.add{type = "drop-down", name = "todo_planet", items = items, selected_index = selected,
    tooltip = {"todo.planet-scope-help"}, tags = {values = values}}.style.width = 300
end

local function parent_link(pane, parent)
  if not parent then return end
  local link = common.button(pane, "open_task", {"todo.subtask-of", common.icon_title(parent.title,
    common.target_sprite(parent))}, parent.id, {"todo.subtask-of-help"})
  link.style = "list_box_item"
  link.style.height = common.button_size
  link.style.maximal_width = 300
  link.style.bottom_margin = 4
end

local function progress(children)
  local done, total = 0, 0
  for _, child in ipairs(children) do
    if child.status ~= "IGNORED" then total = total + 1 end
    if child.status == "DONE" then done = done + 1 end
  end
  return done, total
end

local function subtask_row(list, child)
  local row = list.add{type = "flow", name = "subtask_" .. child.id, direction = "horizontal"}
  row.style.vertical_align = "center"
  status_buttons.refresh(status_buttons.add(row, child.id, status_buttons.all), child)
  local title = common.button(row, "open_task", common.icon_title(child.title, common.target_sprite(child)),
    child.id, {"todo.subtask-open-help"})
  title.style = "list_box_item"
  title.style.width = subtask_title_width
  title.style.height = common.button_size
  title.style.font_color = common.status_colors[child.status]
  local grandchildren = tasks.children(child.id)
  if #grandchildren > 0 then
    local done, total = progress(grandchildren)
    row.add{type = "label", caption = done .. "/" .. total, tooltip = {"todo.progress-help"}}
  end
end

local function render_subtasks(section)
  section.clear()
  local children = tasks.children(section.tags.task_id)
  local done, total = progress(children)
  section.add{type = "line"}
  local heading = #children > 0 and {"todo.subtasks-count", done, total} or {"todo.subtasks"}
  section.add{type = "label", caption = heading, style = "heading_2_label", tooltip = {"todo.subtasks-help"}}
  for _, child in ipairs(children) do subtask_row(section, child) end
  common.button(section, "add_subtask", {"todo.add-subtask"}, section.tags.task_id)
end

-- The form's status: the same toggles as the list, applied on save. No toggle lit means To do.
local function refresh_status_field(field)
  status_buttons.refresh(field.todo_status, {status = field.tags.status})
  field.todo_status_name.caption = {"todo.status-" .. field.tags.status}
end

local function status_field(options, status)
  local field = options.add{type = "flow", name = "todo_status_field", direction = "horizontal", tags = {status = status}}
  field.style.vertical_align = "center"
  field.style.width = 144
  status_buttons.add(field, 0, status_buttons.all, nil, "editor_status")
  field.add{type = "label", name = "todo_status_name"}
  refresh_status_field(field)
end

local function selected_status(pane)
  return pane.todo_options.todo_status_field.tags.status
end

local function select_status(pane, status)
  local field = pane.todo_options.todo_status_field
  field.tags = {status = status}
  refresh_status_field(field)
end

function M.open(player, id, parent_id, back)
  local confirmation = player.gui.screen.todo_manager_delete
  if confirmation then confirmation.destroy() end
  local frame = player.gui.screen.todo_manager_editor
  if not frame then
    frame = player.gui.screen.add{type = "frame", name = "todo_manager_editor", direction = "vertical"}
    local header = common.header(frame, {id and "todo.details" or "todo.new"})
    header.name = "todo_editor_header"
    header.children[1].name = "todo_editor_heading"
    common.sprite(header, "close_editor", "close", nil, {"todo.cancel"})
    local body = frame.add{type = "flow", name = "todo_body", direction = "horizontal"}
    body.style.horizontal_spacing = 12
    location_preview.create(body, "todo_location_side")
    body.add{type = "scroll-pane", name = "todo_editor", direction = "vertical"}
    body.add{type = "flow", name = "todo_side", direction = "vertical"}.style.vertical_spacing = 12
    frame.auto_center = true
  end
  local pane = holder(player)
  if not pane then return end
  frame.todo_editor_header.todo_editor_heading.caption = {id and "todo.details" or "todo.new"}
  pane.clear()
  frame.todo_body.todo_side.clear()
  local task = id and tasks.get(id)
  local prefs = store.player(player.index)
  prefs.selected_id = task and task.id or nil
  pane.tags = {task_id = task and task.id or 0, revision = task and task.revision or 0,
    position = task and task.position or false, surface_index = task and task.surface_index or false,
    parent_id = parent_id or false, loaded_status = task and task.status or "TODO", dirty = false,
    back = back or {}}
  parent_link(pane, tasks.get(task and task.parent_id or parent_id or 0))
  pane.add{type = "label", caption = {"todo.field-title"}, style = "heading_2_label"}
  local title_row = pane.add{type = "flow", name = "todo_title_row", direction = "horizontal"}
  local title = title_row.add{type = "textfield", name = "todo_title", text = task and task.title or "",
    icon_selector = true, tags = {todo_action = "production_title"}}
  title.style.width = 250
  title_row.style.vertical_align = "center"
  title_row.add{type = "choose-elem-button", name = "todo_choose_target", elem_type = "signal",
    tooltip = {"todo.target-choose-help"}, tags = {todo_action = "production_target"}}
  local keys = pane.add{type = "label", caption = {"todo.title-keys-hint"}}
  keys.style.font_color = {r = 0.6, g = 0.6, b = 0.6}
  keys.style.font = "default-small"
  production_fields.render(pane, task and task.production or false, player)
  local description = field(pane, "todo.description", {type = "text-box", name = "todo_description",
    text = task and task.description or "", icon_selector = true})
  description.word_wrap = true
  description.style.width = 300
  description.style.height = 80
  local options = pane.add{type = "table", name = "todo_options", column_count = 2}
  options.style.horizontal_spacing = 12
  options.add{type = "label", caption = {"todo.status"}}
  options.add{type = "label", caption = {"todo.priority"}}
  status_field(options, task and task.status or "TODO")
  local priorities = {}
  for priority = 0, 3 do priorities[#priorities + 1] = {"todo.priority-" .. priority} end
  options.add{type = "drop-down", name = "todo_priority", items = priorities,
    selected_index = (task and task.priority or 0) + 1}.style.width = 144
  if not (task and task.parent_id) and not parent_id then planet_field(pane, player, task) end
  factory_link.create(pane, player, task and task.factory)
  production_fields.layout(pane, player)
  local warning = pane.add{type = "label", name = "todo_finish_warning", caption = ""}
  warning.style.font_color = {r = 1, g = 0.75, b = 0.25}
  warning.style.single_line = false
  warning.style.maximal_width = 300
  if task and game.is_multiplayer() then
    local author = pane.add{type = "label", caption = {"todo.author", task.creator_name, task.created_at}}
    author.style.font_color = {r = 0.65, g = 0.65, b = 0.65}
  end
  location_preview.create(pane, "todo_location_inline")
  local actions = pane.add{type = "flow"}
  actions.style.vertical_align = "center"
  local save = common.button(actions, "save", {"todo.save"})
  save.style = "confirm_button"
  save.style.width = 100
  common.button(actions, "save_new", {"todo.save-new"}, nil, {"todo.save-new-help"}).style.width = 110
  common.button(actions, "reload_editor", {"todo.reload"}, nil, {"todo.reload-help"}).style.width = 76
  if task then common.sprite(actions, "delete", "trash", task.id, {"todo.delete-help"}) end
  local error_label = pane.add{type = "label", name = "todo_error", caption = ""}
  error_label.style.font_color = {r = 1, g = 0.35, b = 0.25}
  error_label.style.single_line = false
  error_label.style.maximal_width = 310
  if task then
    local section = pane.add{type = "flow", name = "todo_subtasks", direction = "vertical", tags = {task_id = task.id}}
    section.style.top_margin = 8
    render_subtasks(section)
  end
  M.refresh_finish_warning(pane)
  M.resize(player)
  frame.visible = true
  player.opened = frame
end

function M.refresh_finish_warning(pane)
  local id = pane.tags.task_id
  local status = selected_status(pane)
  local open = id ~= 0 and (status == "DONE" or status == "IGNORED") and #tasks.open_descendants(id) or 0
  pane.todo_finish_warning.caption = open > 0 and {"todo.finish-warning-editor", open} or ""
  pane.todo_finish_warning.visible = open > 0
end

function M.error(player, code)
  local confirmation = player.gui.screen.todo_manager_delete
  if confirmation then confirmation.todo_delete_body.todo_delete_error.caption = {"todo.error-" .. code} return end
  local pane = holder(player)
  if pane then pane.todo_error.caption = {"todo.error-" .. code} end
end

function M.refresh_location(player)
  local pane = holder(player)
  if pane then
    refresh_preview(player)
    production_fields.refresh_info(pane)
  end
end

function M.refresh_subtasks(player)
  local pane = holder(player)
  if pane and pane.todo_subtasks then render_subtasks(pane.todo_subtasks) end
end

local function mark_dirty(pane)
  local tags = pane.tags
  tags.dirty = true
  pane.tags = tags
  factory_link.refresh_open(pane)
end

-- Pages to return to when this one is saved or closed: the editor pages the player came from.
function M.back(player)
  local pane = holder(player)
  return pane and pane.tags.back or {}
end

function M.current(player)
  local pane = holder(player)
  return pane and pane.tags.task_id ~= 0 and pane.tags.task_id or nil
end

function M.can_leave(player)
  local pane = holder(player)
  if pane and pane.tags.dirty then M.error(player, "unsaved_changes") return false end
  return true
end

-- A subtask changed from this editor may have moved the edited task's status (parent automation):
-- adopt the new revision, and the new status unless the player already picked another one.
function M.rebase(player)
  local pane = holder(player)
  local task = pane and tasks.get(pane.tags.task_id)
  if not task or task.revision == pane.tags.revision then return end
  local tags = pane.tags
  if selected_status(pane) == tags.loaded_status then select_status(pane, task.status) end
  tags.revision, tags.loaded_status = task.revision, task.status
  pane.tags = tags
  M.refresh_finish_warning(pane)
end

function M.resume(player)
  local frame = player.gui.screen.todo_manager_editor
  if not frame then return end
  M.rebase(player)
  player.opened = frame
end

function M.request_delete(player, visible)
  local confirmation = player.gui.screen.todo_manager_delete
  if confirmation then confirmation.destroy() end
  local pane = holder(player)
  if not pane then return end
  local frame = player.gui.screen.todo_manager_editor
  if not visible then frame.visible = true player.opened = frame return end
  local task = tasks.get(pane.tags.task_id)
  if not task then M.error(player, "missing") return end
  if task.revision ~= pane.tags.revision then M.error(player, "conflict") return end
  local plan = tasks.deletion_plan(task.id)
  local count = #plan - 1
  confirmation = player.gui.screen.add{type = "frame", name = "todo_manager_delete", direction = "vertical",
    tags = {task_id = task.id, plan = plan}}
  local header = common.header(confirmation, {"todo.delete-title"})
  common.sprite(header, "cancel_delete", "close", nil, {"todo.cancel"})
  local body = confirmation.add{type = "frame", name = "todo_delete_body", direction = "vertical", style = "inside_shallow_frame"}
  body.style.padding = 16
  body.style.width = 400
  local title = body.add{type = "label", caption = task.title, style = "heading_2_label"}
  title.style.single_line = false
  title.style.maximal_width = 366
  local warning = body.add{type = "label", caption = {"todo.delete-warning"}}
  warning.style.single_line = false
  warning.style.maximal_width = 366
  if count > 0 then
    body.add{type = "radiobutton", name = "todo_keep_children", state = true,
      caption = {"todo.delete-keep-children", count}, tags = {todo_action = "delete_mode"}}
    local help = body.add{type = "label", caption = {"todo.delete-keep-help"}}
    help.style.single_line = false
    help.style.maximal_width = 350
    help.style.font_color = {r = 0.7, g = 0.7, b = 0.7}
    body.add{type = "radiobutton", name = "todo_delete_children", state = false,
      caption = {"todo.delete-with-children", count}, tags = {todo_action = "delete_mode"}}
  end
  local error_label = body.add{type = "label", name = "todo_delete_error", caption = ""}
  error_label.style.single_line = false
  error_label.style.maximal_width = 366
  error_label.style.font_color = {r = 1, g = 0.35, b = 0.25}
  for _, element in ipairs(body.children) do element.style.bottom_margin = 10 end
  local actions = confirmation.add{type = "flow", direction = "horizontal"}
  common.button(actions, "cancel_delete", {"todo.cancel"}).style = "back_button"
  actions.add{type = "empty-widget"}.style.horizontally_stretchable = true
  local remove = common.button(actions, "confirm_delete", {"todo.delete-single"})
  remove.style = "red_confirm_button"
  remove.style.minimal_width = 190
  confirmation.auto_center = true
  frame.visible = false
  player.opened = confirmation
end

function M.delete_mode(player, element)
  local confirmation = player.gui.screen.todo_manager_delete
  if not confirmation then return end
  local body = confirmation.todo_delete_body
  local include_children = element.name == "todo_delete_children"
  body.todo_keep_children.state = not include_children
  body.todo_delete_children.state = include_children
  local actions = confirmation.children[3]
  actions.todo_confirm_delete.caption = include_children and {"todo.delete-count", #confirmation.tags.plan} or {"todo.delete-single"}
end

function M.delete(player)
  local pane = holder(player)
  local confirmation = player.gui.screen.todo_manager_delete
  if not pane or not confirmation then return end
  local task = tasks.get(pane.tags.task_id)
  if not task then M.error(player, "missing") return end
  if task.revision ~= pane.tags.revision then M.error(player, "conflict") return end
  local include_children = confirmation.todo_delete_body.todo_delete_children
  local ok, err = tasks.delete(task.id, include_children and include_children.state, confirmation.tags.plan)
  if not ok then M.error(player, err == "conflict" and "delete_conflict" or err) return end
  return true
end

function M.location(player, clear)
  local pane = holder(player)
  if not pane then return end
  mark_dirty(pane)
  local tags = pane.tags
  local location = not clear and locations.capture(player)
  tags.position = location and location.position or false
  tags.surface_index = location and location.surface_index or false
  pane.tags = tags
  refresh_preview(player)
end

function M.navigate(player)
  local pane = holder(player)
  if not pane then return end
  local ok, err = common.preserve_window(player, function()
    return locations.navigate(player, pane.tags)
  end)
  if not ok then M.error(player, err) end
  return ok
end

function M.save(player)
  local pane = holder(player)
  if not pane then return end
  local tags = pane.tags
  if tags.title_translation and pane.todo_title_row.todo_title.text == tags.title_translation.expected then
    M.error(player, "title_translation_pending")
    return
  end
  local target, target_error = production_fields.read(pane)
  if target == nil then M.error(player, target_error) return end
  local parent_id = tags.parent_id
  local selected = tags.queued_ingredients or {}
  table.sort(selected)
  if #selected > 0 then
    local plan, plan_error = production.plan{production = target}
    if not plan then M.error(player, plan_error) return nil end
    for _, index in ipairs(selected) do
      local ingredient = plan.ingredients[index]
      if not ingredient then M.error(player, "invalid_selection") return nil end
      local valid, validation_error = production.validate{type = ingredient.type, name = ingredient.name, quantity = ingredient.amount}
      if not valid then M.error(player, validation_error) return nil end
    end
  end
  local changes = {
    title = pane.todo_title_row.todo_title.text, description = pane.todo_description.text,
    status = selected_status(pane), priority = pane.todo_options.todo_priority.selected_index - 1,
    position = tags.position, surface_index = tags.surface_index, production = target
  }
  if pane.todo_planet then changes.surface_scope = pane.todo_planet.tags.values[pane.todo_planet.selected_index] end
  local factory = factory_link.selected(pane)
  if factory ~= nil then changes.factory = factory end
  local task, err
  if tags.task_id == 0 then
    task, err = tasks.create(changes.title, player, game.tick, parent_id or nil, false, changes)
  else
    task, err = tasks.update(tags.task_id, changes, tags.revision)
  end
  if not task then M.error(player, err) return nil end
  if tags.task_id ~= 0 and tasks.finished(task) then tasks.finish_descendants(task.id, task.status) end
  if tags.task_id == 0 and not tasks.finished(task) then store.player(player.index).pinned[task.id] = true end
  if #selected > 0 then
    local children, expand_error = production.expand(task.id, selected, player, game.tick, task.revision)
    if not children then M.error(player, expand_error) return nil end
  end
  return task
end

function M.production_changed(player, element)
  local pane = holder(player)
  if not pane then return end
  local action = element.tags.todo_action
  if not untouched_actions[action] then mark_dirty(pane) end
  if action == "production_target" then
    local ok, err = production_fields.target_changed(pane, player, element)
    if not ok then M.error(player, err) end
    factory_link.refresh(pane, player)
  elseif action == "production_recipe" then production_fields.recipe_changed(pane, player)
  elseif action == "recipe_factopedia" then
    local value = pane.tags.production
    local recipe = value and value.recipe and prototypes.recipe[value.recipe]
    if recipe then common.preserve_window(player, function() player.open_factoriopedia_gui(recipe) end) end
  elseif action == "filter_recipes" then production_fields.filter_recipes(pane, player)
  elseif action == "queue_ingredient" then production_fields.queue_ingredient(pane, player, element.tags.ingredient_index)
  elseif action == "production_title" then production_fields.title_changed(pane)
  elseif action == "factory_link" then factory_link.refresh(pane, player)
  end
end

function M.pick_status(player, status)
  local pane = holder(player)
  if not pane then return end
  mark_dirty(pane)
  select_status(pane, selected_status(pane) == status and "TODO" or status)
  M.refresh_finish_warning(pane)
end

function M.set_target(player, kind, name)
  local pane = holder(player)
  if pane then
    mark_dirty(pane)
    production_fields.set_target(pane, player, kind, name)
    factory_link.refresh(pane, player)
  end
end

function M.translated(event)
  local player = game.get_player(event.player_index)
  local pane = player and holder(player)
  if pane then production_fields.translated(pane, event) end
end

function M.retry_translation(player)
  local pane = holder(player)
  if pane then production_fields.retry_translation(pane, player) end
end

function M.reload(player)
  local pane = holder(player)
  if pane then
    M.open(player, pane.tags.task_id ~= 0 and pane.tags.task_id or nil, pane.tags.parent_id or nil, pane.tags.back)
  end
end

return M
