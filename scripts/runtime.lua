local store = require("scripts.storage")
local tasks = require("scripts.task_manager")
local window = require("gui.main_window")
local panel = require("gui.compact_panel")
local editor = require("gui.task_editor")
local common = require("gui.common")
local locations = require("scripts.location_manager")
local factopedia = require("integrations.factopedia")
local factory_planner = require("integrations.factory_planner")
local titles = require("scripts.task_titles")
local settings = require("gui.settings_window")
local exchange_window = require("gui.exchange_window")
local confirm = require("gui.confirm_window")
local filter = require("scripts.task_filter")
local undo = require("scripts.undo")
local toast = require("gui.toast")
local M = {}
local gui_revision = 37
local finishing = {DONE = true, IGNORED = true}

local function open_list(player)
  settings.close(player)
  editor.close(player)
  window.open(player)
end

local function open_editor(player, id, parent_id, back)
  settings.close(player)
  window.close(player)
  editor.open(player, id, parent_id, back)
end

-- Saving or closing an editor page returns to the page it was opened from, else to the list.
local function leave_page(player)
  local back = editor.back(player)
  local id = table.remove(back)
  while id and not tasks.get(id) do id = table.remove(back) end
  if id then open_editor(player, id, nil, back) else open_list(player) end
end

local function save_editor(player, again)
  local task = editor.save(player)
  if not task then return end
  if again then open_editor(player, nil, task.parent_id, editor.back(player)) else leave_page(player) end
  M.refresh()
end

local function render(player)
  window.ensure_button(player)
  window.render(player)
  panel.render(player)
  editor.refresh_location(player)
  editor.refresh_subtasks(player)
end

function M.refresh()
  M.ensure_ready()
  for _, player in pairs(game.connected_players) do render(player) end
end

local function unpin_finished()
  for _, prefs in pairs(store.get().players) do
    for id in pairs(prefs.pinned) do
      local task = tasks.get(id)
      if task and tasks.finished(task) then prefs.pinned[id] = nil end
    end
  end
end

local function announce(player, snapshot, id, finished_subtasks)
  local task = tasks.get(id)
  if not snapshot or not task or not tasks.finished(task) then return end
  store.player(player.index).toast = {expires = game.tick + toast.duration, snapshot = snapshot}
  local chain = tasks.next_chain(filter.planet_hidden(player))
  toast.show(player, task, finished_subtasks, chain[#chain])
end

local function change_status(player, task, status, origin)
  if finishing[status] and #tasks.open_descendants(task.id) > 0 then
    confirm.open(player, task, origin, status)
    return
  end
  local snapshot = finishing[status] and not tasks.finished(task) and undo.capture(task.id)
  local _, err = tasks.update(task.id, {status = status}, task.revision)
  if err then player.print({"todo.error-" .. err}) else announce(player, snapshot, task.id, 0) end
  if origin == "editor" then editor.rebase(player) end
end

local function complete(player, id, origin)
  local task = tasks.get(id)
  if task and not tasks.finished(task) then change_status(player, task, "DONE", origin) end
  M.refresh()
end

local origins = {todo_manager_window = "list", todo_manager_editor = "editor"}

local function origin_of(element)
  while element.parent and element.parent.name ~= "screen" do element = element.parent end
  return origins[element.name]
end

local function status_clicked(player, element)
  local task = tasks.get(element.tags.task_id)
  if task then
    change_status(player, task, task.status == element.tags.status and "TODO" or element.tags.status, origin_of(element))
  end
  M.refresh()
end

local function finish_dialog(player, confirmed)
  local origin = confirm.origin(player)
  if confirmed then
    local id = confirm.task_id(player)
    local snapshot = tasks.get(id) and undo.capture(id)
    local task, result = confirm.confirm(player)
    if task then announce(player, snapshot, task.id, result) else player.print({"todo.error-" .. result}) end
  else
    confirm.close(player)
  end
  if origin == "list" then open_list(player) end
  if origin == "editor" then editor.resume(player) end
  M.refresh()
end

function M.initialize()
  store.initialize().gui_revision = gui_revision
  unpin_finished()
  for _, player in pairs(game.players) do
    local prefs = store.player(player.index)
    prefs.pending_hover, prefs.native_crafts, prefs.moving_id = nil, nil, nil
    window.ensure_button(player)
    local old = player.gui.screen.todo_manager_window
    if old then
      window.close(player)
      window.open(player)
    end
    editor.close(player)
    settings.close(player)
    exchange_window.close(player)
    confirm.close(player)
    toast.close(player)
    prefs.toast = nil
    local old_production = player.gui.screen.todo_manager_production
    if old_production then old_production.destroy() end
    local old_picker = player.gui.screen.todo_manager_target_picker
    if old_picker then old_picker.destroy() end
    store.player(player.index).target_picker = nil
    local old_panel = panel.find(player)
    if old_panel then old_panel.destroy() end
    panel.render(player)
  end
end

function M.ensure_ready()
  local state = store.get()
  if not state or state.schema_version ~= 3 or state.gui_revision ~= gui_revision then M.initialize() end
end

function M.first_tick()
  M.ensure_ready()
  script.on_event(defines.events.on_tick, nil)
end

function M.loaded()
  local state = store.get()
  local needs_migration = not state or state.schema_version ~= 3 or state.gui_revision ~= gui_revision
  script.on_event(defines.events.on_tick, needs_migration and M.first_tick or nil)
end

function M.player_created(event)
  M.ensure_ready()
  local player = game.get_player(event.player_index)
  if not player then return end
  local prefs = store.player(player.index)
  prefs.pending_hover, prefs.native_crafts = nil, nil
  window.ensure_button(player)
  render(player)
end

function M.player_removed(event)
  M.ensure_ready()
  store.get().players[event.player_index] = nil
end

function M.command(command)
  M.ensure_ready()
  if not command.player_index then game.print({"todo.player-only"}) return end
  local player = game.get_player(command.player_index)
  if not player then return end
  local title = (command.parameter or ""):match("^%s*(.-)%s*$")
  if title == "" then store.player(player.index).archive_view = nil open_list(player) return end
  local scope = filter.surface(player)
  local task, err = tasks.create(title, player, game.tick, nil, nil, scope and {surface_scope = scope} or nil)
  if not task then player.print({"todo.error-" .. err}) return end
  store.player(player.index).pinned[task.id] = true
  player.print({"todo.created", task.id, task.title})
  M.refresh()
end

local function open_hover_target(player, kind, name)
  if player.gui.screen.todo_manager_editor then
    editor.error(player, "draft_open")
    player.print({"todo.error-draft_open"})
    return
  end
  player.close_factoriopedia_gui()
  open_editor(player)
  if kind then editor.set_target(player, kind, name) end
end

local function holds_build_cursor(player)
  local stack = player.cursor_stack
  return stack and stack.valid_for_read or player.cursor_ghost ~= nil or player.cursor_record ~= nil
end

function M.from_hover(event)
  M.ensure_ready()
  local player = game.get_player(event.player_index)
  if not player then return end
  -- The default key is also the vanilla super-forced build: leave the world click to it.
  if not event.in_gui and holds_build_cursor(player) then return end
  if not event.selected_prototype then return end
  local kind, name, err = factopedia.target(event.selected_prototype)
  if not kind then
    if err ~= "unsupported_hovered_target" then player.print({"todo.error-" .. err}) end
    return
  end
  open_hover_target(player, kind, name)
end

function M.shortcut(event)
  if event.prototype_name ~= "todo-planner-new-task" then return end
  M.ensure_ready()
  local player = game.get_player(event.player_index)
  if player then open_hover_target(player) end
end

local function toggle_move(player, id)
  local prefs = store.player(player.index)
  prefs.moving_id = prefs.moving_id ~= id and tasks.get(id) and id or nil
  render(player)
end

local function drop(player, target_id)
  local prefs = store.player(player.index)
  local moving_id = prefs.moving_id
  prefs.moving_id = nil
  local _, err = tasks.move(moving_id, target_id)
  if err then player.print({"todo.error-invalid_move"}) end
  M.refresh()
end

local function edit_clicked(player, event, id)
  if not tasks.get(id) then return end
  local origin = origin_of(event.element)
  if event.button == defines.mouse_button_type.right then complete(player, id, origin) return end
  if event.shift and origin == "list" then toggle_move(player, id) return end
  open_editor(player, id)
end

local function leave_editor(player, id, parent_id)
  if not editor.can_leave(player) or not tasks.get(id or parent_id) then return end
  local back, current = editor.back(player), editor.current(player)
  if id and back[#back] == id then back[#back] = nil elseif current then back[#back + 1] = current end
  open_editor(player, id, parent_id, back)
end

-- Factory Planner's window takes over the screen, so ours close once it opens.
local function open_factory(player, task, from_editor)
  if from_editor and not editor.can_leave(player) then return end
  local link = task and task.factory
  if not link then return end
  local focused = player.opened_gui_type == defines.gui_type.custom and common.owns(player.opened) and player.opened
  if not common.hand_over(player, function() return factory_planner.open(player, link) end) then
    if from_editor then editor.error(player, "factory_open") else player.print({"todo.error-factory_open"}) end
    return
  end
  -- Our windows stay behind Factory Planner's; the focused one gets the focus back once it closes.
  store.player(player.index).factory_return = focused and focused.name or nil
end

-- Checked a few ticks later rather than in on_gui_closed: when Factory Planner closes because the player opens
-- something else (an entity, another mod's window), taking player.opened there would get in its way.
local function return_from_factory(player)
  local prefs = store.player(player.index)
  if not prefs.factory_return then return end
  local frame = player.gui.screen[prefs.factory_return]
  local planner = player.gui.screen[factory_planner.window_name]
  if frame and frame.visible and planner and planner.visible then return end
  prefs.factory_return = nil
  if frame and frame.visible and player.opened == nil then player.opened = frame end
end

local function close_toast(player)
  store.player(player.index).toast = nil
  toast.close(player)
end

local function undo_finish(player)
  local state = store.player(player.index).toast
  if state then undo.restore(state.snapshot) end
  close_toast(player)
  editor.rebase(player)
  M.refresh()
end

local function event_context(event)
  M.ensure_ready()
  local element = event.element
  if not element or not element.valid or not common.owns(element) then return end
  return game.get_player(event.player_index), element, element.tags
end

function M.clicked(event)
  local player, element, tags = event_context(event)
  if not player then return end
  local action, id = tags.todo_action, tags.task_id
  if action == "open" then
    if id and event.button == defines.mouse_button_type.right then complete(player, id, false) return end
    store.player(player.index).archive_view = nil
    open_list(player)
  elseif action == "toggle_archive" then window.toggle_archive(player)
  elseif action == "clear_search" then window.clear_search(player)
  elseif action == "open_export" then settings.close(player) exchange_window.open_export(player)
  elseif action == "open_import" then settings.close(player) exchange_window.open_import(player)
  elseif action == "close_exchange" then exchange_window.close(player) settings.open(player)
  elseif action == "confirm_import" then
    if exchange_window.import(player) then open_list(player) M.refresh() end
  elseif action == "close" then window.close(player)
  elseif action == "close_editor" then leave_page(player)
  elseif action == "undo_finish" then undo_finish(player)
  elseif action == "close_toast" then close_toast(player)
  elseif action == "recipe_factopedia" or action == "filter_recipes" or action == "queue_ingredient" then
    editor.production_changed(player, element)
  elseif action == "toggle_panel" then panel.toggle(player)
  elseif action == "open_settings" then window.close(player) settings.open(player)
  elseif action == "close_settings" then open_list(player)
  elseif action == "narrow_panel" then panel.change_width(player, -64)
  elseif action == "widen_panel" then panel.change_width(player, 64)
  elseif action == "new" then open_editor(player)
  elseif action == "edit" then edit_clicked(player, event, id)
  elseif action == "set_status" then status_clicked(player, element)
  elseif action == "editor_status" then editor.pick_status(player, element.tags.status)
  elseif action == "open_task" then leave_editor(player, id)
  elseif action == "add_subtask" then leave_editor(player, nil, id)
  elseif action == "cancel_finish" then finish_dialog(player, false)
  elseif action == "confirm_finish" then finish_dialog(player, true)
  elseif action == "new_child" then
    if tasks.get(id) then open_editor(player, nil, id) end
  elseif action == "collapse" then
    local prefs = store.player(player.index)
    prefs.collapsed[id] = not prefs.collapsed[id] or nil
    render(player)
  elseif action == "pin" then
    if tasks.get(id) and not tasks.finished(tasks.get(id)) then
      local prefs = store.player(player.index)
      prefs.pinned[id] = not prefs.pinned[id] or nil
      if prefs.pinned[id] then prefs.panel_visible = true end
      render(player)
    end
  elseif action == "move" then toggle_move(player, id)
  elseif action == "drop" then drop(player, id)
  elseif action == "save" then save_editor(player, false)
  elseif action == "save_new" then save_editor(player, true)
  elseif action == "reload_editor" then editor.reload(player)
  elseif action == "delete" then editor.request_delete(player, true)
  elseif action == "cancel_delete" then editor.request_delete(player, false)
  elseif action == "confirm_delete" then
    if editor.delete(player) then leave_page(player) M.refresh() end
  elseif action == "location_current" then editor.location(player, false)
  elseif action == "location_clear" then editor.location(player, true)
  elseif action == "location_go" then editor.navigate(player)
  elseif action == "show_factoriopedia" then factopedia.open(player, tasks.get(id))
  elseif action == "show_factory" then open_factory(player, tasks.get(id), false)
  elseif action == "open_factory" then open_factory(player, tasks.get(editor.current(player) or 0), true)
  elseif action == "show_location" then
    local task = tasks.get(id)
    if task then
      local ok, err = common.preserve_window(player, function()
        return locations.navigate(player, task)
      end)
      if not ok then player.print({"todo.error-" .. err}) end
    end
  end
end

function M.checked(event)
  local player, element, tags = event_context(event)
  if not player then return end
  if tags.todo_action == "delete_mode" then editor.delete_mode(player, element) return end
  if type(tags.todo_action) == "string" and tags.todo_action:find("^settings_") then settings.changed(player, element) end
end

function M.closed(event)
  M.ensure_ready()
  if common.is_preserving(event.player_index) then return end
  if window.is_window(event.element) then
    local player = game.get_player(event.player_index)
    if player then window.close(player) end
  elseif editor.is_window(event.element) then
    local player = game.get_player(event.player_index)
    if player and not player.gui.screen.todo_manager_delete and not player.gui.screen.todo_manager_confirm then
      leave_page(player)
    end
  elseif event.element and event.element.valid and event.element.name == "todo_manager_delete" then
    local player = game.get_player(event.player_index)
    if player then editor.request_delete(player, false) end
  elseif event.element and event.element.valid and event.element.name == "todo_manager_settings" then
    local player = game.get_player(event.player_index)
    if player then open_list(player) end
  elseif exchange_window.is_window(event.element) then
    local player = game.get_player(event.player_index)
    if player then exchange_window.close(player) settings.open(player) end
  elseif confirm.is_window(event.element) then
    local player = game.get_player(event.player_index)
    if player then finish_dialog(player, false) end
  end
end

function M.confirmed(event)
  local player, element = event_context(event)
  if player and element.name == "todo_title" and editor.is_window(player.gui.screen.todo_manager_editor) then
    save_editor(player, event.control)
  end
end

function M.production_changed(event)
  local player, element, tags = event_context(event)
  if not player then return end
  local prefs = store.player(player.index)
  if tags.todo_action == "settings_top_button" then settings.changed(player, element) return end
  if tags.todo_action == "search" then prefs.search = element.text window.render(player) return end
  if tags.todo_action == "export_scope" then exchange_window.refresh_export(player) return end
  if tags.todo_action == "planet_filter" then
    local value = tags.values[element.selected_index]
    prefs.planet_filter = value ~= "all" and value or nil
    render(player)
    return
  end
  editor.production_changed(player, element)
end

function M.setting_changed(event)
  local player, element = event_context(event)
  if player then settings.changed(player, element) end
end

function M.translated(event)
  M.ensure_ready()
  editor.translated(event)
  if titles.translated(event) then M.refresh() end
end

function M.short_tick()
  M.ensure_ready()
  for _, player in pairs(game.connected_players) do
    editor.retry_translation(player)
    titles.retry(player)
    return_from_factory(player)
  end
end

function M.toast_tick()
  M.ensure_ready()
  for _, player in pairs(game.connected_players) do
    local state = store.player(player.index).toast
    if state and game.tick >= state.expires then close_toast(player) end
  end
end

function M.finish_next(event)
  M.ensure_ready()
  local player = game.get_player(event.player_index)
  if not player then return end
  local chain = tasks.next_chain(filter.planet_hidden(player))
  if #chain == 0 then player.print({"todo.toast-nothing-next"}) return end
  complete(player, chain[#chain].id, nil)
end

function M.focus_search(event)
  M.ensure_ready()
  local player = game.get_player(event.player_index)
  if player then window.focus_search(player) end
end

function M.surface_changed(event)
  M.ensure_ready()
  local player = game.get_player(event.player_index)
  if player and store.player(player.index).planet_filter == "current" then render(player) end
end

function M.moved(event)
  local player, element = event_context(event)
  if player then panel.moved(player, element) end
end

function M.resized(event)
  M.ensure_ready()
  local player = game.get_player(event.player_index)
  if player then
    window.resize(player)
    editor.resize(player)
    if player.gui.screen.todo_manager_settings then settings.open(player) end
    panel.resized(player)
  end
end

return M
