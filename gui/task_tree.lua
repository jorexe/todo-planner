local tasks = require("scripts.task_manager")
local store = require("scripts.storage")
local common = require("gui.common")
local locations = require("scripts.location_manager")
local filter = require("scripts.task_filter")
local status_buttons = require("gui.status_buttons")
local factory_planner = require("integrations.factory_planner")
local M = {}
local reorder_sprite = "todo-planner-reorder"
local size = common.button_size
local spacing = 4
-- Move, collapse, the three statuses, pin and new subtask.
local row_buttons = 7

function M.rows(parent)
  local result = {}
  for _, block in ipairs(parent.children) do
    if block.type == "frame" then
      for _, row in ipairs(block.children) do result[row.name] = row end
    end
  end
  return result
end

local function moving_state(prefs)
  local moving = prefs.moving_id and tasks.get(prefs.moving_id)
  local positions = {}
  if moving then
    for position, sibling in ipairs(tasks.children(moving.parent_id)) do positions[sibling.id] = position end
  end
  return moving, positions
end

local listed_finished = 10

local function finished_list(count)
  if not count or #count.finished == 0 then return "" end
  local lines = {}
  for index = 1, math.min(#count.finished, listed_finished) do lines[index] = "• " .. count.finished[index] end
  if #count.finished > listed_finished then lines[#lines + 1] = "…" end
  return "\n" .. table.concat(lines, "\n")
end

local function refresh_move(row, task, moving, positions)
  local button, title = row.todo_move, row.todo_edit
  local target = moving and moving.id ~= task.id and positions[task.id]
  local action = target and "drop" or (moving and moving.id == task.id and "move") or "edit"
  title.tags = common.tags(action, task.id)
  title.enabled = not moving or positions[task.id] ~= nil
  button.tags = common.tags(target and "drop" or "move", task.id)
  button.enabled = not moving or positions[task.id] ~= nil
  button.toggled = moving and moving.id == task.id or false
  local above = target and target < positions[moving.id]
  button.sprite = not target and reorder_sprite or "utility/" .. (above and "hint_arrow_up" or "hint_arrow_down")
  button.tooltip = {not target and (moving and "todo.move-cancel" or "todo.move-help")
    or above and "todo.move-above" or "todo.move-below"}
end

local function visible_entries(player, prefs, roots)
  local hidden = filter.hidden(player)
  local collapsed = filter.searching(player) and {} or prefs.collapsed
  if not prefs.archive_view then
    return tasks.tree(collapsed, roots, function(task) return tasks.finished(task) or (hidden ~= nil and hidden(task)) end)
  end
  local entries = {}
  for _, task in ipairs(tasks.archived()) do
    if not (hidden and hidden(task)) then
      for _, entry in ipairs(tasks.tree(collapsed, {task.id}, hidden)) do entries[#entries + 1] = entry end
    end
  end
  return entries
end

local function empty_caption(player, prefs, compact)
  if compact then return {"todo.no-pins"} end
  if filter.hidden(player) then return {"todo.no-match"} end
  return {prefs.archive_view and "todo.archive-empty" or "todo.empty"}
end

local function caption(task, depth)
  local title = common.icon_title(task.title, common.target_sprite(task))
  local parent = depth == 0 and task.parent_id and tasks.get(task.parent_id)
  if not parent then return title end
  return {"", "[color=128,128,128]", parent.title, " ›[/color] ", title}
end

function M.render(parent, player, compact)
  local prefs = store.player(player.index)
  local roots
  if compact then
    roots = {}
    for id, pinned in pairs(prefs.pinned) do
      if pinned and tasks.get(id) then roots[#roots + 1] = id end
    end
  end
  local entries = visible_entries(player, prefs, roots)
  local moving, positions = moving_state(prefs)
  local groups, group = {}, nil
  for _, entry in ipairs(entries) do
    if entry.depth == 0 then
      group = {id = entry.task.id, entries = {}}
      groups[#groups + 1] = group
    end
    group.entries[#group.entries + 1] = entry
    entry.group = group
  end
  local children = parent.children
  local rows = {}
  local rebuild = parent.tags.todo_tree_layout ~= 12
    or (#groups > 0 and #children ~= #groups)
    or (#groups == 0 and (#children ~= 1 or children[1].name ~= "todo_empty"))
  if not rebuild then
    for index, current in ipairs(groups) do
      local block = children[index]
      local block_rows = block.children
      if block.name ~= "branch_" .. current.id or #block_rows ~= #current.entries then rebuild = true break end
      current.frame = block
      for row_index, entry in ipairs(current.entries) do
        local row = block_rows[row_index]
        if row.name ~= "task_" .. entry.task.id or row.tags.depth ~= entry.depth then rebuild = true break end
        rows[row.name] = row
      end
      if rebuild then break end
    end
  end
  if rebuild then
    parent.clear()
    parent.tags = {todo_tree_layout = 12}
    rows = {}
    for _, current in ipairs(groups) do
      local block = parent.add{type = "frame", name = "branch_" .. current.id,
        direction = "vertical", style = "inside_shallow_frame"}
      block.style.padding = 6
      block.style.bottom_margin = 6
      current.frame = block
    end
  end
  local counts = {}
  for _, task in ipairs(tasks.list()) do
    if task.parent_id then
      local count = counts[task.parent_id] or {children = 0, done = 0, total = 0, finished = {}}
      count.children = count.children + 1
      if task.status ~= "IGNORED" then count.total = count.total + 1 end
      if task.status == "DONE" then count.done = count.done + 1 end
      if tasks.finished(task) then count.finished[#count.finished + 1] = task.title end
      counts[task.parent_id] = count
    end
  end
  if #entries == 0 then
    if not parent.todo_empty then
      local label = parent.add{type = "label", name = "todo_empty", caption = empty_caption(player, prefs, compact)}
      label.style.single_line = false
      label.style.maximal_width = compact and 330 or 580
    end
    parent.todo_empty.caption = empty_caption(player, prefs, compact)
  end
  local progress_width, priority_width, locations_visible, factories_visible = 0, 0, false, false
  local planner = factory_planner.available()
  local function linked(task) return planner and factory_planner.owned(player, task.factory) end
  for _, entry in ipairs(entries) do
    local count = counts[entry.task.id]
    if count then
      progress_width = math.max(progress_width, #(count.done .. "/" .. count.total) * 8)
    end
    priority_width = math.max(priority_width, (entry.task.priority or 0) * 7)
    locations_visible = locations_visible or (entry.task.position ~= nil and entry.task.surface_index ~= nil)
    factories_visible = factories_visible or linked(entry.task)
  end
  local fixed_width = (compact and 90 or row_buttons * size + (row_buttons - 1) * spacing)
    + (progress_width > 0 and progress_width + 4 or 0)
    + (priority_width > 0 and priority_width + 4 or 0)
    + (locations_visible and size + spacing or 0)
    + (factories_visible and size + spacing or 0)
  local title_width = math.max(64, parent.style.minimal_width - fixed_width - 24)
  for _, current in ipairs(groups) do current.frame.style.width = parent.style.minimal_width - 12 end
  for _, entry in ipairs(entries) do
    local task = entry.task
    local row = rows["task_" .. task.id]
    if not row then
      row = entry.group.frame.add{type = "flow", direction = "horizontal", name = "task_" .. task.id,
        tags = {depth = entry.depth}}
      row.style.vertical_align = "center"
      if not compact then common.sprite(row, "move", reorder_sprite, task.id) end
      row.add{type = "empty-widget", name = "todo_indent"}
      common.sprite(row, "collapse", "collapse", task.id, {"todo.toggle-branch"})
      local branch_space = row.add{type = "empty-widget", name = "todo_branch_space"}
      branch_space.style.width = size
      status_buttons.add(row, task.id, status_buttons.all)
      local title = common.button(row, "edit", task.title, task.id)
      title.style = "list_box_item"
      title.style.height = size
      row.add{type = "label", name = "todo_priority_label"}
      row.add{type = "label", name = "todo_progress", tooltip = {"todo.progress-help"}}
      common.sprite(row, "show_location", "map", task.id)
      local location_space = row.add{type = "empty-widget", name = "todo_location_space"}
      location_space.style.width = size
      common.sprite(row, "show_factory", factory_planner.sprite(), task.id)
      local factory_space = row.add{type = "empty-widget", name = "todo_factory_space"}
      factory_space.style.width = size
      common.sprite(row, "pin", "track_button", task.id)
      if not compact then
        common.sprite(row, "new_child", "add", task.id, {"todo.new-child"})
      end
      rows[row.name] = row
    end
    local count = counts[task.id]
    local has_children = count ~= nil
    row.style.horizontal_spacing = spacing
    local indent_width = math.min(entry.depth * 24, compact and 60 or 156, title_width - 64)
    row.todo_indent.style.width = indent_width
    row.todo_edit.style.width = title_width - indent_width
    row.todo_priority_label.style.width = priority_width
    row.todo_progress.style.width = progress_width
    row.todo_progress.style.horizontal_align = "right"
    row.todo_collapse.sprite = "utility/" .. (prefs.collapsed[task.id] and "expand" or "collapse")
    row.todo_collapse.enabled = has_children
    row.todo_collapse.visible = has_children
    row.todo_branch_space.visible = not has_children
    status_buttons.refresh(row.todo_status, task)
    row.todo_edit.caption = caption(task, entry.depth)
    row.todo_edit.tooltip = {"todo.task-tooltip", task.id, task.title, {"todo.status-" .. task.status}, entry.depth}
    row.todo_edit.style.font_color = common.status_colors[task.status]
    row.todo_priority_label.caption = string.rep("!", task.priority or 0)
    row.todo_priority_label.tooltip = {"todo.priority-" .. (task.priority or 0)}
    row.todo_priority_label.visible = priority_width > 0
    row.todo_progress.caption = count and count.done .. "/" .. count.total or ""
    row.todo_progress.visible = progress_width > 0
    row.todo_progress.tooltip = count and {"", count.done .. "/" .. count.total, "\n", {"todo.progress-help"},
      #count.finished > 0 and {"", "\n\n", {"todo.progress-finished"}} or "", finished_list(count)} or {"todo.progress-help"}
    row.todo_show_location.visible = task.position ~= nil and task.surface_index ~= nil
    row.todo_location_space.visible = locations_visible and not row.todo_show_location.visible
    row.todo_show_location.tooltip = locations.describe(task)
    row.todo_show_location.enabled = task.surface_index ~= nil and game.surfaces[task.surface_index] ~= nil
    row.todo_show_factory.visible = linked(task)
    row.todo_factory_space.visible = factories_visible and not row.todo_show_factory.visible
    row.todo_show_factory.tooltip = task.factory and {"todo.factory-open-help", task.factory.name} or ""
    row.todo_pin.enabled = not tasks.finished(task)
    row.todo_pin.visible = not prefs.archive_view
    row.todo_pin.tooltip = {tasks.finished(task) and "todo.pin-finished" or prefs.pinned[task.id] and "todo.unpin" or "todo.pin"}
    row.todo_pin.toggled = prefs.pinned[task.id] == true
    if not compact then
      refresh_move(row, task, moving, positions)
      row.todo_move.visible = not prefs.archive_view
      row.todo_new_child.visible = not prefs.archive_view
    end
  end
  local selected = prefs.selected_id and rows["task_" .. prefs.selected_id]
  if rebuild and selected then parent.scroll_to_element(selected) end
end

return M
