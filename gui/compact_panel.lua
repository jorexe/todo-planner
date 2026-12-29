local common = require("gui.common")
local store = require("scripts.storage")
local tasks = require("scripts.task_manager")
local locations = require("scripts.location_manager")
local resolver = require("scripts.recipe_resolver")
local mod_gui = require("mod-gui")
local status_buttons = require("gui.status_buttons")
local factory_planner = require("integrations.factory_planner")
local M = {}

local function maximum_width(player)
  return math.max(300, math.floor(player.display_resolution.width / player.display_scale - 48))
end

local function panel_width(player, prefs)
  return math.max(300, math.min(prefs.panel_width or 380, maximum_width(player)))
end

function M.rows(parent)
  local rows, order, cards = {}, {}, parent.children
  for _, card in ipairs(cards) do
    if card.type == "frame" then
      for _, row in ipairs(card.children) do
        if row.name:match("^task_") then rows[row.name] = row order[#order + 1] = row end
      end
    end
  end
  return rows, order, cards
end

local function pinned_entries(roots, pinned)
  local entries, ancestors = {}, {}
  for _, entry in ipairs(tasks.tree({}, roots)) do
    local ancestor = ancestors[entry.depth - 1]
    if pinned[entry.task.id] then
      local visible = {task = entry.task, depth = ancestor and ancestor.depth + 1 or 0,
        parent_id = ancestor and ancestor.task.id or nil}
      entries[#entries + 1] = visible
      ancestors[entry.depth] = visible
    else ancestors[entry.depth] = ancestor end
  end
  return entries
end

local function render_list(parent, roots, width, pinned, player)
  local entries = pinned_entries(roots, pinned)
  local rows, order, cards = M.rows(parent)
  local rebuild = parent.tags.reminder_layout ~= 8 or #order ~= #entries
  local groups, group, last_children, continuation, counts = {}, nil, {}, {}, {}
  for _, task in pairs(store.get().tasks) do
    if task.parent_id then
      local count = counts[task.parent_id] or {done = 0, total = 0}
      if task.status ~= "IGNORED" then count.total = count.total + 1 end
      if task.status == "DONE" then count.done = count.done + 1 end
      counts[task.parent_id] = count
    end
  end
  for index, entry in ipairs(entries) do
    if entry.depth == 0 then group = entry.task.id groups[#groups + 1] = group end
    entry.group = group
    local row = order[index]
    if not row or row.name ~= "task_" .. entry.task.id or row.tags.depth ~= entry.depth
      or row.parent.name ~= "goal_" .. group then rebuild = true end
    if entry.depth > 0 then last_children[entry.parent_id] = entry.task.id end
  end
  if #cards ~= #groups then rebuild = true end
  if rebuild then
    parent.clear()
    parent.tags = {reminder_layout = 8}
    rows = {}
    for _, id in ipairs(groups) do
      local card = parent.add{type = "frame", name = "goal_" .. id, direction = "vertical", style = "inside_shallow_frame"}
      card.style.padding = 10
      card.style.bottom_margin = 8
    end
  end
  local inner_width = width - 32
  local planner = factory_planner.available()
  for _, id in ipairs(groups) do parent["goal_" .. id].style.width = width - 12 end
  for _, entry in ipairs(entries) do
    local task, root = entry.task, entry.depth == 0
    local card = parent["goal_" .. entry.group]
    local count = (root and counts[task.id]) or nil
    local row = rows["task_" .. task.id]
    if not row then
      row = card.add{type = "flow", name = "task_" .. task.id, direction = "horizontal", tags = {depth = entry.depth}}
      row.style.vertical_align = "center"
      row.style.horizontal_spacing = 6
      row.style.minimal_height = root and 40 or 28
      local branches = row.add{type = "flow", name = "todo_indent", direction = "horizontal"}
      branches.style.horizontal_spacing = 0
      local icon = common.sprite(row, "edit", "change_recipe", task.id, {"todo.details"})
      icon.style = "slot_button"
      icon.style.size = root and {36, 36} or {24, 24}
      row.add{type = "label", name = "todo_title", style = root and "heading_2_label" or "label",
        ignored_by_interaction = false, tags = common.tags("edit", task.id)}
      row.add{type = "label", name = "todo_progress", tooltip = {"todo.progress-help"}}
      common.sprite(row, "show_location", "map", task.id, locations.describe(task)).style.size = root and {28, 28} or {22, 22}
      common.sprite(row, "show_factory", factory_planner.sprite(), task.id).style.size = root and {28, 28} or {22, 22}
      status_buttons.add(row, task.id, status_buttons.active, root and 28 or 22)
      local unpin = common.sprite(row, "pin", "track_button", task.id, {"todo.unpin"})
      unpin.style.size = root and {28, 28} or {22, 22}
      unpin.toggled = true
      if root then
        local bar = card.add{type = "progressbar", name = "todo_progressbar", value = 0, tooltip = {"todo.progress-help"}}
        bar.style.height = 6
        bar.style.bottom_margin = 6
      end
    end
    local indent = root and 0 or math.min((entry.depth + 1) * 18, 90)
    row.todo_indent.style.width = indent
    row.todo_indent.visible = not root
    row.todo_indent.clear()
    continuation[entry.depth] = entry.depth > 0 and last_children[entry.parent_id] ~= task.id
    if not root then
      row.todo_indent.add{type = "empty-widget", name = "todo_spine"}.style.width = 18
      for level = math.max(1, entry.depth - 3), entry.depth do
        local caption = level == entry.depth and (continuation[level] and "├" or "└")
          or (continuation[level] and "│" or "")
        local branch = row.todo_indent.add{type = "label", name = "level_" .. level, caption = caption}
        branch.style.width = 18
        branch.style.font_color = {r = 0.45, g = 0.45, b = 0.45}
      end
    end
    local located = task.position ~= nil and task.surface_index ~= nil
    row.todo_show_location.visible = located
    row.todo_show_location.enabled = located and game.surfaces[task.surface_index] ~= nil
    row.todo_show_location.tooltip = locations.describe(task)
    local linked = planner and factory_planner.owned(player, task.factory)
    row.todo_show_factory.visible = linked
    row.todo_show_factory.tooltip = linked and {"todo.factory-open-help", task.factory.name} or ""
    local value = task.production
    local target = value and resolver.prototype(value.type, value.name)
    row.todo_edit.sprite = target and value.type .. "/" .. value.name or value and "utility/change_recipe"
      or task.status == "DONE" and "utility/check_mark_green" or "utility/side_menu_achievements_icon"
    row.todo_edit.tooltip = {"", task.title, "\n", {"todo.reminder-actions"}}
    row.todo_title.caption = common.plain_title(task.title, common.target_sprite(task))
    row.todo_title.tooltip = {"", task.title, "\n", {"todo.status-" .. task.status},
      task.description ~= "" and "\n" .. task.description or "", "\n", {"todo.reminder-actions"}}
    row.todo_title.style.font_color = common.status_colors[task.status]
    status_buttons.refresh(row.todo_status, task)
    row.todo_title.style.single_line = true
    local caption = count and (count.done .. " / " .. count.total) or ""
    local counter_width = math.max(32, #caption * 7)
    row.todo_progress.caption = caption
    row.todo_progress.visible = count ~= nil
    row.todo_progress.style.width = counter_width
    row.todo_progress.style.font = "default-bold"
    row.todo_progress.style.font_color = {r = 0.7, g = 0.7, b = 0.7}
    row.todo_title.style.width = inner_width - (root and 42 or indent + 36)
      - (count and counter_width + 6 or 0) - (located and (root and 34 or 28) or 0)
      - (linked and (root and 34 or 28) or 0) - (root and 34 or 28)
      - #status_buttons.active * (root and 28 or 22) - 6
    if root then
      local bar = card.todo_progressbar
      bar.visible = count ~= nil and count.total > 0
      bar.value = count and count.total > 0 and count.done / count.total or 0
      bar.style.width = inner_width
      bar.style.color = count and count.done == count.total and {r = 0.4, g = 0.85, b = 0.4}
        or {r = 1, g = 0.65, b = 0.2}
    end
  end
end

function M.find(player)
  local flow = player.gui.left.mod_gui_frame_flow
  return player.gui.screen.todo_manager_panel or flow and flow.todo_manager_panel
end

function M.render(player)
  local prefs = store.player(player.index)
  local width = panel_width(player, prefs)
  local frame = M.find(player)
  local roots = {}
  for id, pinned in pairs(prefs.pinned) do
    if pinned and tasks.get(id) then roots[#roots + 1] = id end
  end
  if not prefs.panel_visible or #roots == 0 then
    if frame then frame.destroy() end
    return
  end
  -- The mod_gui left flow is laid out by the engine right under the top button bar,
  -- so a locked reminder follows that bar whatever its height (GUI Unifyer, scale).
  local host = prefs.panel_locked and mod_gui.get_frame_flow(player) or player.gui.screen
  if frame and frame.parent.name ~= host.name then
    frame.destroy()
    frame = nil
  end
  if not frame then
    frame = host.add{type = "frame", name = "todo_manager_panel", direction = "vertical",
      style = prefs.panel_locked and mod_gui.frame_style or nil}
    local header = common.header(frame, {"todo.pinned"}, prefs.panel_locked)
    common.sprite(header, "toggle_panel", "close", nil, {"todo.hide-panel"})
    local list = frame.add{type = "scroll-pane", name = "todo_panel_tree", direction = "vertical"}
    list.style.maximal_height = math.max(150, math.min(400, player.display_resolution.height / player.display_scale - 230))
    if not prefs.panel_locked then
      frame.location = common.clamp(player, prefs.panel_location or {x = 12, y = 200}, width + 36, 460)
    end
  end
  frame.todo_panel_tree.style.width = width
  render_list(frame.todo_panel_tree, roots, width, prefs.pinned, player)
end

function M.change_width(player, delta)
  local prefs = store.player(player.index)
  prefs.panel_width = math.max(300, math.min(panel_width(player, prefs) + delta, maximum_width(player)))
  M.resized(player)
end

function M.toggle(player)
  local prefs = store.player(player.index)
  prefs.panel_visible = not prefs.panel_visible
  M.render(player)
end

function M.moved(player, element)
  if element.name == "todo_manager_panel" and element.location then
    store.player(player.index).panel_location = {x = element.location.x, y = element.location.y}
  end
end

function M.resized(player)
  local frame = M.find(player)
  if frame then
    if frame.parent.name == "screen" then
      local prefs = store.player(player.index)
      local width = panel_width(player, prefs)
      prefs.panel_location = common.clamp(player, frame.location, width + 36, 460)
    end
    frame.destroy()
  end
  M.render(player)
end

return M
