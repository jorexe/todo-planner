local runtime = require("scripts.runtime")
local tasks = require("scripts.task_manager")
local store = require("scripts.storage")
local editor = require("gui.task_editor")
local locations = require("scripts.location_manager")
local model_checks = require("model_checks")
local window = require("gui.main_window")
local tree_renderer = require("gui.task_tree")
local common = require("gui.common")
local production_checks = require("production_checks")
local production_gui_checks = require("production_gui_checks")
local factopedia_checks = require("factopedia_checks")
local factory_planner_checks = require("factory_planner_checks")
local mod_gui = require("mod-gui")
local panel_renderer = require("gui.compact_panel")
local loaded = false

local function find(root, name)
  local stack = {root}
  while #stack > 0 do
    local element = table.remove(stack)
    if element.name == name then return element end
    for _, child in ipairs(element.children) do stack[#stack + 1] = child end
  end
  error("Missing GUI element " .. name)
end

local function check_header(frame)
  local header = frame.children[1]
  assert(header.tags.todo_header)
  for _, element in ipairs(header.children) do
    if element.type == "sprite-button" then assert(element.style.name == "frame_action_button") end
  end
end

script.on_init(function()
  runtime.initialize()
  store.get().automation = {}
  local player = {index = 1, name = "Fixture", position = {x = 12, y = 34}, surface = game.surfaces[1]}
  local root = assert(tasks.create("Persistence fixture", player, game.tick))
  local child = assert(tasks.create("Saved child", player, game.tick, root.id, false))
  assert(tasks.update(root.id, {production = {type = "item", name = "todo-test-goal", recipe = "todo-test-alpha", quantity = 5}}))
  assert(tasks.update(child.id, {production = {type = "item", name = "todo-test-part", recipe = "todo-test-part", quantity = 6}}))
  child.source_recipe, child.source_ingredient = "todo-test-alpha", 1
  assert(tasks.update(child.id, {status = "IN_PROGRESS", priority = 3, description = "Saved notes"}))
  local prefs = store.player(1)
  prefs.pinned[root.id] = true
  prefs.collapsed[root.id] = true
  prefs.panel_visible = false
  prefs.panel_location = {x = 40, y = 80}
  prefs.panel_width = 380
  prefs.top_button = "icon"
  log("TODO_STORAGE_WRITTEN")
end)

script.on_load(function()
  runtime.loaded()
  loaded = true
end)

local function run_checks()
  local handlers = {
    on_player_created = runtime.player_created, on_player_joined_game = runtime.player_created,
    on_player_removed = runtime.player_removed, on_gui_click = runtime.clicked,
    on_gui_checked_state_changed = runtime.checked, on_gui_closed = runtime.closed,
    on_gui_elem_changed = runtime.production_changed, on_gui_selection_state_changed = runtime.production_changed,
    on_gui_text_changed = runtime.production_changed,
    on_string_translated = runtime.translated,
    on_gui_value_changed = runtime.setting_changed,
    on_lua_shortcut = runtime.shortcut, on_player_changed_surface = runtime.surface_changed,
    on_gui_location_changed = runtime.moved, on_player_display_resolution_changed = runtime.resized,
    on_player_display_scale_changed = runtime.resized, on_surface_deleted = runtime.refresh
  }
  for name, handler in pairs(handlers) do
    assert(script.get_event_handler(defines.events[name]) == handler, "Event wiring missing: " .. name)
  end
  assert(commands.commands.todo, "The /todo command must be registered")
  assert(loaded, "V1-AC2: checks must run after a real save/load")
  assert(store.get().schema_version == 3 and store.get().next_id == 3)
  assert(tasks.get(1).title == "Persistence fixture")
  assert(tasks.get(1).position.x == 12 and tasks.get(1).position.y == 34)
  assert(tasks.get(2).parent_id == 1 and tasks.get(2).status == "IN_PROGRESS")
  assert(tasks.get(2).description == "Saved notes" and tasks.get(2).priority == 3)
  assert(tasks.get(1).production.name == "todo-test-goal" and tasks.get(1).production.quantity == 5)
  assert(tasks.get(2).production.recipe == "todo-test-part" and tasks.get(2).source_ingredient == 1)
  assert(not tasks.get(2).position)
  local prefs = store.player(1)
  assert(prefs.pinned[1] and prefs.collapsed[1] and not prefs.panel_visible)
  assert(prefs.panel_location.x == 40 and prefs.panel_location.y == 80)
  assert(prefs.panel_width == 380)
  log("TODO_RELOAD_OK")
  local player = assert(game.get_player(1))
  player.set_controller{type = defines.controllers.god}
  model_checks(player)
  production_checks(player)
  runtime.player_created{player_index = player.index}
  local function click(element)
    assert(element and element.valid)
    runtime.clicked{player_index = player.index, element = element}
  end
  local function frame() return player.gui.screen.todo_manager_window end
  local function edit_frame() return player.gui.screen.todo_manager_editor end
  local function pane() return edit_frame().todo_body.todo_editor end
  local function tree() return frame().todo_tree end
  local function rows() return tree_renderer.rows(tree()) end
  local function panel() return player.gui.screen.todo_manager_panel end
  local function reminder_rows() return panel_renderer.rows(panel().todo_panel_tree) end
  assert(not panel())
  local open_button = mod_gui.get_button_flow(player).todo_manager_open
  assert(not player.gui.top.todo_manager_open and not player.gui.top.todo_manager_toggle_panel)
  assert(open_button.type == "sprite-button" and open_button.style.name == mod_gui.button_style)
  assert(helpers.is_valid_sprite_path(open_button.sprite))
  local shared_buttons = mod_gui.get_button_flow(player)
  assert(not shared_buttons.todo_manager_toggle_panel)
  local peer = shared_buttons.add{type = "sprite-button", name = "todo_test_peer", style = mod_gui.button_style,
    sprite = "item/iron-plate"}
  runtime.player_created{player_index = player.index}
  assert(peer.valid and peer.parent == open_button.parent and open_button.valid)
  peer.destroy()
  click(open_button)
  panel_renderer.toggle(player)
  assert(panel() and prefs.panel_visible)
  local _, reminder_order = panel_renderer.rows(panel().todo_panel_tree)
  assert(#reminder_order == 1 and not reminder_rows().task_2, "Unpinned children must stay out of the reminder")
  local grandchild = assert(tasks.create("Pinned grandchild", player, game.tick, 2, false))
  prefs.pinned[grandchild.id] = true
  panel_renderer.render(player)
  local nested = reminder_rows()["task_" .. grandchild.id]
  assert(nested and nested.tags.depth == 1 and nested.parent.name == "goal_1" and not reminder_rows().task_2)
  assert(nested.todo_indent.level_1.caption == "└", "Hidden intermediate tasks must not leave broken tree guides")
  assert(tasks.delete(grandchild.id))
  prefs.pinned[2] = true
  prefs.pinned[1] = nil
  panel_renderer.render(player)
  assert(not reminder_rows().task_1 and reminder_rows().task_2.tags.depth == 0)
  assert(reminder_rows().task_2.parent.name == "goal_2", "An independently pinned child must remain accessible")
  prefs.pinned[1] = true
  panel_renderer.render(player)
  local _, pinned_order = panel_renderer.rows(panel().todo_panel_tree)
  assert(#pinned_order == 2, "Explicit pins must remain visible when the management tree is collapsed")
  local reminder = panel()
  check_header(frame())
  assert(find(frame(), "todo_new").sprite == "utility/add_white")
  assert(not frame().children[1].todo_toggle_panel and find(frame(), "todo_toggle_archive").type == "button")
  assert(find(frame(), "todo_toggle_archive").caption[1] == "todo.archive-button")
  check_header(reminder)
  local revision = tasks.get(1).revision
  assert(panel_renderer.rows(reminder.todo_panel_tree).task_1.todo_edit.sprite == "item/todo-test-goal")
  click(panel_renderer.rows(reminder.todo_panel_tree).task_1.todo_edit)
  assert(panel() == reminder and tasks.get(1).revision == revision)
  assert(edit_frame() and pane().tags.task_id == 1)
  click(reminder_rows().task_2.todo_title)
  assert(pane().tags.task_id == 2, "A plain task must open from its reminder title")
  click(reminder_rows().task_2.todo_edit)
  assert(pane().tags.task_id == 2, "A plain task must open from its reminder icon")
  click(open_button)
  assert(frame() and not edit_frame() and not frame().todo_content)
  assert(rows().task_1 and not rows().task_2)
  click(rows().task_1.todo_collapse)
  assert(rows().task_2)
  assert(rows().task_1.parent == rows().task_2.parent)
  assert(rows().task_1.parent.name == "branch_1" and rows().task_1.parent.type == "frame")
  assert(rows().task_1.todo_collapse.visible and not rows().task_1.todo_branch_space.visible)
  assert(not rows().task_2.todo_collapse.visible and rows().task_2.todo_branch_space.visible)
  assert(not rows().task_1.todo_up and not rows().task_1.todo_down)
  assert(not rows().task_2.todo_up and not rows().task_2.todo_down)
  local function column_offsets(row)
    local offsets, cursor = {}, 0
    for _, element in ipairs(row.children) do
      if element.visible then
        offsets[element.name] = cursor
        cursor = cursor + element.style.minimal_width + row.style.horizontal_spacing
      end
    end
    return offsets
  end
  local root_columns = column_offsets(rows().task_1)
  local child_columns = column_offsets(rows().task_2)
  for _, name in ipairs({"todo_priority_label", "todo_progress", "todo_pin", "todo_new_child"}) do
    assert(root_columns[name] == child_columns[name], "Misaligned task column: " .. name)
  end
  assert(root_columns.todo_show_location == child_columns.todo_location_space)
  assert(child_columns.todo_status == root_columns.todo_status + 24)
  assert(child_columns.todo_branch_space == root_columns.todo_collapse + 24)
  assert(child_columns.todo_edit == root_columns.todo_edit + 24)
  assert(rows().task_1.todo_edit.style.minimal_width == rows().task_2.todo_edit.style.minimal_width + 24)
  assert(rows().task_1.todo_priority_label.caption == "" and rows().task_2.todo_priority_label.caption == "!!!")
  assert(rows().task_1.todo_edit.caption:find("^%[img=item/todo%-test%-goal%] "), "Goals show their icon left of the title")
  assert(common.icon_title("[item=iron-plate] Plates", "item/iron-plate") == "[item=iron-plate] Plates")
  assert(common.icon_title("Plates", "item/iron-plate") == "[img=item/iron-plate] Plates")
  assert(common.icon_title("Plates", nil) == "Plates")
  assert(common.plain_title("[img=item/iron-plate] Plates", "item/iron-plate") == "Plates")
  assert(common.plain_title("[item=copper-plate] Plates", "item/iron-plate") == "[item=copper-plate] Plates")
  local compact_root = reminder_rows().task_1
  local compact_child = reminder_rows().task_2
  assert(compact_root.todo_title.type == "label" and compact_child.todo_title.type == "label")
  assert(compact_child.todo_indent.style.minimal_width == compact_root.todo_indent.style.minimal_width + 36)
  assert(compact_root.parent == compact_child.parent and compact_root.parent.type == "frame")
  assert(compact_root.parent.todo_progressbar.value == 0)
  assert(tasks.update(2, {status = "DONE"}))
  assert(not prefs.pinned[2], "Finishing a task must unpin it")
  prefs.pinned[2] = true
  panel_renderer.render(player)
  assert(compact_root.parent.todo_progressbar.value == 1 and tasks.get(1).status == "TODO")
  assert(tasks.update(2, {status = "IGNORED"}))
  prefs.pinned[2] = true
  panel_renderer.render(player)
  assert(not compact_root.parent.todo_progressbar.visible)
  assert(tasks.update(2, {status = "IN_PROGRESS"}))
  panel_renderer.render(player)
  assert(#compact_root.todo_indent.children == 0)
  assert(compact_child.todo_indent.level_1.caption == "└")
  local reminder_root_columns = column_offsets(compact_root)
  local reminder_child_columns = column_offsets(compact_child)
  assert(reminder_child_columns.todo_edit > reminder_root_columns.todo_edit)
  assert(reminder_child_columns.todo_title == reminder_root_columns.todo_title + 30)
  for _, row in pairs(reminder_rows()) do
    for _, element in ipairs(row.children) do
      assert(element.type ~= "checkbox")
      if element.type == "sprite-button" then
        assert(element.tags.todo_action == "show_location" or element.tags.todo_action == "show_factory"
          or element.tags.todo_action == "edit" or element.tags.todo_action == "pin")
      elseif element.name == "todo_title" then
        assert(element.tags.todo_action == "edit" and not element.ignored_by_interaction)
      else assert(not element.tags.todo_action) end
    end
  end
  assert(reminder_rows().task_2)
  local original_width = reminder_rows().task_1.todo_title.style.minimal_width
  click(find(frame(), "todo_open_settings"))
  local settings = player.gui.screen.todo_manager_settings
  assert(settings and not frame())
  check_header(settings)
  local slider = settings.todo_settings_body.todo_panel_width
  local visible = settings.todo_settings_body.todo_panel_visible
  visible.state = false
  runtime.checked{player_index = player.index, element = visible}
  assert(not prefs.panel_visible and not panel())
  visible.state = true
  runtime.checked{player_index = player.index, element = visible}
  assert(prefs.panel_visible and panel())
  prefs.panel_width = 10000
  slider.slider_value = 444
  runtime.setting_changed{player_index = player.index, element = slider}
  assert(prefs.panel_width == 444 and panel().todo_panel_tree.style.minimal_width == 444)
  assert(reminder_rows().task_1.todo_title.style.minimal_width == original_width + 64)
  assert(reminder_rows().task_2.todo_indent.style.minimal_width == 36)
  click(find(panel(), "todo_toggle_panel"))
  panel_renderer.toggle(player)
  assert(panel().todo_panel_tree.style.minimal_width == 444)
  slider.slider_value = 380
  runtime.setting_changed{player_index = player.index, element = slider}
  assert(prefs.panel_width == 380)
  local top_mode = settings.todo_settings_body.todo_top_button
  local function top_button() return mod_gui.get_button_flow(player).todo_manager_open end
  local function select_top_mode(index)
    top_mode.selected_index = index
    runtime.production_changed{player_index = player.index, element = top_mode}
  end
  local button_index = open_button.get_index_in_parent()
  assert(prefs.top_button == "icon" and top_mode.selected_index == 1)
  select_top_mode(2)
  local chain = tasks.next_chain()
  local shown = chain[#chain]
  assert(prefs.top_button == "next" and #chain > 0)
  assert(top_button().type == "button" and top_button().style.name == mod_gui.button_style)
  assert(top_button().get_index_in_parent() == button_index and top_button().tags.todo_action == "open")
  assert(top_button().tags.task_id == shown.id and top_button().style.maximal_width == 320)
  assert(top_button().caption:find(shown.title, 1, true) and top_button().caption:find("[img=item/", 1, true),
    "The top button must show the next task with its production icon")
  local saved_status, saved_pin = shown.status, prefs.pinned[shown.id]
  runtime.clicked{player_index = player.index, element = top_button(), button = defines.mouse_button_type.left}
  assert(shown.status == saved_status and frame() and not player.gui.screen.todo_manager_settings)
  click(find(frame(), "todo_open_settings"))
  settings = player.gui.screen.todo_manager_settings
  top_mode = settings.todo_settings_body.todo_top_button
  assert(top_mode.selected_index == 2)
  runtime.clicked{player_index = player.index, element = top_button(), button = defines.mouse_button_type.right}
  assert(shown.status == "DONE" and not prefs.pinned[shown.id], "Right-click must complete and unpin the shown task")
  assert(top_button().tags.task_id ~= shown.id, "The top button must move on to the next task")
  assert(tasks.update(shown.id, {status = saved_status}))
  prefs.pinned[shown.id] = saved_pin
  select_top_mode(1)
  assert(prefs.top_button == "icon" and top_button().type == "sprite-button")
  assert(top_button().get_index_in_parent() == button_index)
  open_button = top_button()
  click(find(settings, "todo_open_export"))
  local exchange_frame = assert(player.gui.screen.todo_manager_exchange)
  assert(not player.gui.screen.todo_manager_settings)
  local exchange_body = exchange_frame.todo_exchange_body
  local all_text = exchange_body.todo_exchange_text.text
  assert(all_text:sub(1, 5) == "TODO1" and exchange_body.todo_exchange_text.read_only)
  assert(tonumber(exchange_body.todo_exchange_count.caption[2]) == #tasks.tree({}))
  exchange_body.todo_export_scope.selected_index = 2
  runtime.production_changed{player_index = player.index, element = exchange_body.todo_export_scope}
  local branch_text = exchange_body.todo_exchange_text.text
  local first_root = tasks.children(nil)[1]
  assert(branch_text:sub(1, 5) == "TODO1" and exchange_body.todo_export_scope.tags.values[2] == first_root.id)
  assert(tonumber(exchange_body.todo_exchange_count.caption[2]) == #tasks.tree({}, {first_root.id}))
  click(find(exchange_frame, "todo_close_exchange"))
  settings = assert(player.gui.screen.todo_manager_settings)
  click(find(settings, "todo_open_import"))
  exchange_body = player.gui.screen.todo_manager_exchange.todo_exchange_body
  exchange_body.todo_exchange_text.text = "not a string"
  click(exchange_body.todo_confirm_import)
  assert(exchange_body.todo_exchange_error.caption[1] == "todo.error-import_invalid")
  local import_start = store.get().next_id
  exchange_body.todo_exchange_text.text = branch_text
  exchange_body.todo_import_reset.state = true
  click(exchange_body.todo_confirm_import)
  assert(frame() and not player.gui.screen.todo_manager_exchange)
  local imported_root = assert(tasks.get(import_start))
  assert(not imported_root.parent_id and imported_root.status == "TODO" and imported_root.title == tasks.children(nil)[1].title)
  assert(tasks.delete(import_start, true))
  click(find(frame(), "todo_open_settings"))
  settings = assert(player.gui.screen.todo_manager_settings)
  click(find(settings, "todo_close_settings"))
  assert(frame() and not player.gui.screen.todo_manager_settings)
  panel_renderer.change_width(player, -10000)
  assert(prefs.panel_width == 300)
  panel_renderer.change_width(player, 10000)
  local maximum = math.max(300, math.floor(player.display_resolution.width / player.display_scale - 48))
  assert(prefs.panel_width == maximum)
  panel_renderer.resized{index = player.index, gui = player.gui, display_resolution = {width = 800, height = 600}, display_scale = 1.25}
  assert(panel().todo_panel_tree.style.minimal_width == 592 and prefs.panel_width == maximum)
  assert(not store.player(987654).panel_width)
  prefs.panel_width = 380
  panel_renderer.resized(player)
  local children_reads, actual_tree = 0, tree()
  local proxy = setmetatable({}, {__index = function(_, key)
    if key == "children" then children_reads = children_reads + 1 end
    return actual_tree[key]
  end})
  tree_renderer.render(proxy, player, false)
  assert(children_reads == 1, "Refresh must fetch the copied GUI children array only once")

  -- V1-AC1: command captures the current controller's position and surface.
  local before = store.get().next_id
  runtime.command{player_index = player.index, parameter = "  Build more furnaces  "}
  local root = assert(tasks.get(before))
  assert(rows()["task_" .. root.id].parent ~= rows().task_1.parent)
  assert(root.title == "Build more furnaces" and root.created_by == player.index)
  assert(root.position.x == player.position.x and root.surface_index == player.surface.index)
  assert(prefs.pinned[root.id] and reminder_rows()["task_" .. root.id])
  local plain_columns = column_offsets(reminder_rows()["task_" .. root.id])
  assert(plain_columns.todo_title == reminder_root_columns.todo_title)
  assert(plain_columns.todo_edit == reminder_root_columns.todo_edit)
  runtime.command{player_index = player.index, parameter = " "}
  assert(store.get().next_id == before + 1)
  click(find(frame(), "todo_new"))
  assert(not frame() and edit_frame() and pane().todo_title_row.todo_title)
  assert(pane().todo_title_row.todo_title.icon_selector and pane().todo_description.icon_selector)
  assert(pane().todo_planet and pane().todo_planet.tags.values[pane().todo_planet.selected_index] == player.surface.index,
    "A new goal must default to the current planet")
  check_header(edit_frame())
  click(find(pane(), "todo_save"))
  assert(not frame() and edit_frame())
  assert(store.get().next_id == before + 1)
  assert(pane().todo_error.caption[1] == "todo.error-title_required")
  pane().todo_title_row.todo_title.text = "Created in the window"
  pane().todo_description.text = "Plan a station [item=iron-chest]"
  local function editor_status(status) return pane().todo_options.todo_status_field.todo_status["todo_status_" .. status] end
  local function picked_status() return pane().todo_options.todo_status_field.tags.status end
  assert(picked_status() == "TODO" and not editor_status("IN_PROGRESS").toggled)
  click(editor_status("DONE"))
  assert(picked_status() == "DONE" and editor_status("DONE").toggled and pane().tags.dirty)
  click(editor_status("DONE"))
  assert(picked_status() == "TODO", "Clicking the lit editor status goes back to To do")
  click(editor_status("IN_PROGRESS"))
  assert(pane().todo_options.todo_status_field.todo_status_name.caption[1] == "todo.status-IN_PROGRESS")
  pane().todo_options.todo_priority.selected_index = 4
  click(find(pane(), "todo_save"))
  assert(frame() and not edit_frame())
  local ui_task = assert(tasks.get(before + 1))
  assert(ui_task.description == "Plan a station [item=iron-chest]" and ui_task.status == "IN_PROGRESS")
  assert(ui_task.priority == 3 and not ui_task.position and ui_task.surface_scope == player.surface.index)
  click(rows()["task_" .. ui_task.id].todo_new_child)
  assert(not pane().todo_planet, "Subtasks follow their root goal's planet")
  pane().todo_title_row.todo_title.text = "Window subtask"
  click(find(pane(), "todo_save"))
  local child = assert(tasks.get(before + 2))
  assert(child.parent_id == ui_task.id)
  local row = rows()["task_" .. child.id]
  assert(not row.todo_status.todo_status_DONE.toggled and row.todo_status.todo_status_IGNORED)
  click(row.todo_status.todo_status_DONE)
  assert(child.status == "DONE" and ui_task.status == "IN_PROGRESS")
  local done, total = tasks.progress(ui_task.id)
  assert(done == 1 and total == 1)
  assert(not rows()["task_" .. child.id], "A done task must leave the main list")
  click(find(frame(), "todo_toggle_archive"))
  assert(prefs.archive_view and find(frame(), "todo_toggle_archive").toggled)
  local archived_row = assert(rows()["task_" .. child.id], "A done task must appear in the archive")
  assert(not rows()["task_" .. ui_task.id] and not archived_row.todo_pin.enabled)
  assert(archived_row.todo_edit.caption[3] == ui_task.title and not archived_row.todo_move.visible)
  assert(archived_row.todo_status.todo_status_DONE.toggled, "The archive highlights the finished status")
  click(archived_row.todo_status.todo_status_DONE)
  assert(child.status == "TODO" and not rows()["task_" .. child.id])
  click(find(frame(), "todo_toggle_archive"))
  assert(not prefs.archive_view and rows()["task_" .. child.id] and rows()["task_" .. child.id].todo_pin.enabled)
  local toolbar = frame().todo_toolbar
  toolbar.todo_search.text = "Window subtask"
  runtime.production_changed{player_index = player.index, element = toolbar.todo_search}
  assert(prefs.search == "Window subtask" and rows()["task_" .. child.id] and rows()["task_" .. ui_task.id])
  assert(not rows().task_1, "Search must hide unrelated branches")
  toolbar.todo_search.text = "zzz-no-match"
  runtime.production_changed{player_index = player.index, element = toolbar.todo_search}
  assert(frame().todo_tree.todo_empty.caption[1] == "todo.no-match")
  click(toolbar.todo_clear_search)
  assert(not prefs.search and toolbar.todo_search.text == "" and rows().task_1)
  runtime.focus_search{player_index = player.index}
  prefs.planet_filter = "current"
  window.render(player)
  assert(toolbar.todo_planet.visible and toolbar.todo_planet.selected_index == 2)
  toolbar.todo_planet.selected_index = 1
  runtime.production_changed{player_index = player.index, element = toolbar.todo_planet}
  assert(not prefs.planet_filter and rows().task_1)
  local function confirm_title(text, control)
    local field = pane().todo_title_row.todo_title
    field.text = text
    runtime.confirmed{player_index = player.index, element = field, control = control, shift = false, alt = false}
  end
  local quick_start = store.get().next_id
  click(rows()["task_" .. ui_task.id].todo_new_child)
  confirm_title("Quick one", true)
  local quick_one = assert(tasks.get(quick_start))
  assert(quick_one.parent_id == ui_task.id and edit_frame() and not frame())
  assert(pane().tags.task_id == 0 and pane().tags.parent_id == ui_task.id and pane().todo_title_row.todo_title.text == "")
  confirm_title("", false)
  assert(edit_frame() and pane().todo_error.caption[1] == "todo.error-title_required")
  confirm_title("Quick two", false)
  local quick_two = assert(tasks.get(quick_start + 1))
  assert(quick_two.parent_id == ui_task.id and frame() and not edit_frame())
  click(rows()["task_" .. ui_task.id].todo_new_child)
  click(find(pane(), "todo_save_new"))
  assert(edit_frame() and pane().todo_error.caption[1] == "todo.error-title_required")
  click(find(edit_frame(), "todo_close_editor"))
  assert(tasks.delete(quick_one.id) and tasks.delete(quick_two.id))
  runtime.refresh()
  local branch_root = assert(tasks.create("Branch root", player, game.tick, nil, false))
  local branch_child = assert(tasks.create("Branch child", player, game.tick, branch_root.id, false))
  runtime.refresh()
  local function tick_done(id)
    click(rows()["task_" .. id].todo_status.todo_status_DONE)
  end
  tick_done(branch_root.id)
  local dialog = player.gui.screen.todo_manager_confirm
  assert(dialog and branch_root.status == "TODO", "Ticking a parent with open subtasks must ask first")
  click(dialog.todo_confirm_actions.todo_cancel_finish)
  assert(not player.gui.screen.todo_manager_confirm and frame() and branch_root.status == "TODO")
  assert(not rows()["task_" .. branch_root.id].todo_status.todo_status_DONE.toggled)
  tick_done(branch_root.id)
  click(player.gui.screen.todo_manager_confirm.todo_confirm_actions.todo_confirm_finish)
  assert(branch_root.status == "DONE" and branch_child.status == "DONE" and frame())
  assert(tonumber(find(frame(), "todo_toggle_archive").caption[2]) >= 2, "The archive button counts finished tasks")
  assert(tasks.update(branch_root.id, {status = "TODO"}))
  runtime.refresh()
  runtime.clicked{player_index = player.index, element = rows()["task_" .. branch_root.id].todo_edit,
    button = defines.mouse_button_type.right}
  assert(branch_root.status == "DONE" and not edit_frame(), "Right-click on a title must complete it")
  assert(tasks.delete(branch_root.id, true))
  runtime.refresh()
  runtime.clicked{player_index = player.index, element = rows()["task_" .. ui_task.id].todo_edit,
    button = defines.mouse_button_type.left, shift = true}
  assert(prefs.moving_id == ui_task.id and not edit_frame(), "Shift+click on a title must pick it up")
  click(rows()["task_" .. ui_task.id].todo_edit)
  assert(not prefs.moving_id)
  local pin_task = assert(tasks.create("Pin me", player, game.tick, nil, false))
  prefs.panel_visible = false
  runtime.refresh()
  click(rows()["task_" .. pin_task.id].todo_pin)
  assert(prefs.pinned[pin_task.id] and prefs.panel_visible and panel(), "Pinning must show the pinned-tasks panel")
  click(reminder_rows()["task_" .. pin_task.id].todo_pin)
  assert(not prefs.pinned[pin_task.id], "The reminder must offer an unpin button")
  prefs.pinned[pin_task.id] = true
  panel_renderer.render(player)
  local reminder_status = reminder_rows()["task_" .. pin_task.id].todo_status
  assert(reminder_status.todo_status_IN_PROGRESS and reminder_status.todo_status_DONE and not reminder_status.todo_status_IGNORED)
  click(reminder_status.todo_status_IN_PROGRESS)
  assert(pin_task.status == "IN_PROGRESS" and reminder_rows()["task_" .. pin_task.id].todo_status.todo_status_IN_PROGRESS.toggled)
  runtime.clicked{player_index = player.index, element = reminder_rows()["task_" .. pin_task.id].todo_title,
    button = defines.mouse_button_type.right}
  assert(pin_task.status == "DONE" and not prefs.pinned[pin_task.id], "Right-click in the reminder must complete")
  assert(tasks.delete(pin_task.id))
  local editor_root = assert(tasks.create("Editor root", player, game.tick, nil, false))
  local editor_child = assert(tasks.create("Editor child", player, game.tick, editor_root.id, false))
  runtime.refresh()
  click(rows()["task_" .. editor_root.id].todo_edit)
  assert(not pane().todo_finish_warning.visible)
  click(editor_status("DONE"))
  assert(pane().todo_finish_warning.visible and tonumber(pane().todo_finish_warning.caption[2]) == 1)
  click(find(pane(), "todo_save"))
  assert(editor_root.status == "DONE" and editor_child.status == "DONE", "Saving Done must finish open subtasks")
  assert(tasks.delete(editor_root.id, true))
  local hub = assert(tasks.create("Hub", player, game.tick, nil, false))
  local open_child = assert(tasks.create("Open child", player, game.tick, hub.id, false))
  local done_child = assert(tasks.create("Done child", player, game.tick, hub.id, false))
  assert(tasks.update(done_child.id, {status = "DONE"}))
  runtime.refresh()
  local function status_button(row, status) return row.todo_status["todo_status_" .. status] end
  click(status_button(rows()["task_" .. hub.id], "IN_PROGRESS"))
  assert(hub.status == "IN_PROGRESS" and status_button(rows()["task_" .. hub.id], "IN_PROGRESS").toggled)
  click(status_button(rows()["task_" .. hub.id], "IN_PROGRESS"))
  assert(hub.status == "TODO", "Clicking the highlighted status sets the task back to To do")
  click(rows()["task_" .. hub.id].todo_edit)
  local function subtask(id) return pane().todo_subtasks["subtask_" .. id] end
  assert(subtask(open_child.id) and subtask(done_child.id), "The editor lists done subtasks too")
  assert(status_button(subtask(done_child.id), "DONE").toggled)
  local heading = pane().todo_subtasks.children[2].caption
  assert(heading[1] == "todo.subtasks-count" and tonumber(heading[2]) == 1 and tonumber(heading[3]) == 2)
  store.get().automation.parents_progress = true
  click(status_button(subtask(open_child.id), "IN_PROGRESS"))
  assert(open_child.status == "IN_PROGRESS" and hub.status == "IN_PROGRESS" and edit_frame())
  assert(pane().tags.revision == hub.revision and picked_status() == "IN_PROGRESS",
    "The editor must adopt the status automation gave its task")
  store.get().automation.parents_progress = nil
  pane().todo_description.text = "Unsaved"
  runtime.production_changed{player_index = player.index, element = pane().todo_description}
  click(subtask(open_child.id).todo_open_task)
  assert(pane().tags.task_id == hub.id and pane().todo_error.caption[1] == "todo.error-unsaved_changes")
  click(find(pane(), "todo_reload_editor"))
  click(subtask(open_child.id).todo_open_task)
  assert(pane().tags.task_id == open_child.id and pane().todo_open_task.caption[1] == "todo.subtask-of")
  click(pane().todo_open_task)
  assert(pane().tags.task_id == hub.id, "The parent link must open the parent")
  click(pane().todo_subtasks.todo_add_subtask)
  assert(pane().tags.task_id == 0 and pane().tags.parent_id == hub.id and pane().todo_open_task)
  local nested = assert(tasks.create("Nested", player, game.tick, open_child.id, false))
  click(pane().todo_open_task)
  click(status_button(subtask(open_child.id), "DONE"))
  assert(player.gui.screen.todo_manager_confirm and edit_frame(), "Finishing from the editor asks and keeps the editor")
  click(player.gui.screen.todo_manager_confirm.todo_confirm_actions.todo_confirm_finish)
  assert(open_child.status == "DONE" and nested.status == "DONE" and edit_frame() and player.opened == edit_frame())
  local another = assert(tasks.create("Another", player, game.tick, hub.id, false))
  runtime.command{player_index = player.index}
  click(status_button(rows()["task_" .. hub.id], "IGNORED"))
  local ignore_dialog = player.gui.screen.todo_manager_confirm
  assert(ignore_dialog.todo_confirm_actions.todo_confirm_finish.caption[1] == "todo.finish-all-ignored")
  click(ignore_dialog.todo_confirm_actions.todo_confirm_finish)
  assert(hub.status == "IGNORED" and another.status == "IGNORED" and done_child.status == "DONE" and frame())
  assert(tasks.delete(hub.id, true))
  local trip = assert(tasks.create("Trip", player, game.tick, nil, false))
  local leg = assert(tasks.create("Leg", player, game.tick, trip.id, false))
  prefs.pinned[leg.id] = true
  runtime.refresh()
  local function toast_frame() return player.gui.screen.todo_manager_toast end
  local function undo_button() return toast_frame().todo_toast_body.todo_undo_finish end
  click(rows()["task_" .. trip.id].todo_edit)
  click(pane().todo_subtasks["subtask_" .. leg.id].todo_open_task)
  assert(pane().tags.task_id == leg.id)
  click(find(pane(), "todo_save"))
  assert(edit_frame() and pane().tags.task_id == trip.id, "Saving a subtask opened from its parent returns to the parent")
  click(pane().todo_subtasks.todo_add_subtask)
  pane().todo_title_row.todo_title.text = "Second leg"
  click(find(pane(), "todo_save"))
  assert(edit_frame() and pane().tags.task_id == trip.id and #tasks.children(trip.id) == 2)
  click(pane().todo_subtasks["subtask_" .. leg.id].todo_open_task)
  click(find(edit_frame(), "todo_close_editor"))
  assert(edit_frame() and pane().tags.task_id == trip.id, "Closing a subtask page returns to the parent")
  click(find(edit_frame(), "todo_close_editor"))
  assert(frame() and not edit_frame())
  click(rows()["task_" .. leg.id].todo_status.todo_status_DONE)
  assert(leg.status == "DONE" and not prefs.pinned[leg.id] and toast_frame(), "Finishing shows the undo message")
  click(undo_button())
  assert(leg.status == "TODO" and prefs.pinned[leg.id] and not toast_frame() and not prefs.toast,
    "Undo must restore the status and the pins")
  click(rows()["task_" .. trip.id].todo_status.todo_status_DONE)
  click(player.gui.screen.todo_manager_confirm.todo_confirm_actions.todo_confirm_finish)
  assert(trip.status == "DONE" and leg.status == "DONE" and toast_frame())
  local summary = toast_frame().todo_toast_body.children[2].children[1].caption
  assert(summary[2][1] == "todo.toast-DONE" and tonumber(summary[3][3][2]) == 2)
  click(undo_button())
  assert(trip.status == "TODO" and leg.status == "TODO", "Undo must reopen the whole branch")
  click(rows()["task_" .. leg.id].todo_status.todo_status_IGNORED)
  assert(toast_frame() and leg.status == "IGNORED")
  prefs.toast.expires = game.tick
  runtime.toast_tick()
  assert(not toast_frame() and not prefs.toast, "The undo message expires")
  assert(tasks.update(leg.id, {status = "TODO"}))
  runtime.refresh()
  local next_chain = tasks.next_chain(nil)
  local next_task = next_chain[#next_chain]
  local status_before = next_task.status
  runtime.finish_next{player_index = player.index}
  assert(next_task.status == "DONE" and toast_frame(), "The shortcut must finish the next task")
  click(undo_button())
  assert(next_task.status == status_before, "Undo restores the exact previous status")
  assert(tasks.delete(trip.id, true))
  runtime.refresh()
  local elsewhere = game.surfaces["todo-test-planet"] or game.create_surface("todo-test-planet")
  prefs.planet_filter = elsewhere.index
  local before_command = store.get().next_id
  runtime.command{player_index = player.index, parameter = "Planned elsewhere"}
  assert(tasks.get(before_command).surface_scope == elsewhere.index, "New goals must follow the planet filter")
  assert(tasks.delete(before_command))
  prefs.planet_filter = nil
  runtime.refresh()
  local root_order = tasks.children(nil)
  local first_root, ui_position = root_order[1], nil
  for position, task in ipairs(root_order) do if task.id == ui_task.id then ui_position = position end end
  assert(ui_position > 1)
  click(rows()["task_" .. ui_task.id].todo_move)
  assert(prefs.moving_id == ui_task.id and rows()["task_" .. ui_task.id].todo_move.toggled)
  assert(rows()["task_" .. ui_task.id].todo_edit.tags.todo_action == "move")
  assert(not rows()["task_" .. child.id].todo_edit.enabled and not rows()["task_" .. child.id].todo_move.enabled)
  local drop_target = rows()["task_" .. first_root.id]
  assert(drop_target.todo_move.sprite == "utility/hint_arrow_up" and drop_target.todo_edit.tags.todo_action == "drop")
  click(drop_target.todo_edit)
  assert(not prefs.moving_id and frame() and not edit_frame())
  assert(tasks.children(nil)[1].id == ui_task.id and tasks.children(nil)[2].id == first_root.id)
  assert(rows()["task_" .. child.id].todo_edit.enabled and rows()["task_" .. child.id].todo_edit.tags.todo_action == "edit")
  assert(rows()["task_" .. first_root.id].todo_move.sprite == "todo-planner-reorder")
  click(rows()["task_" .. ui_task.id].todo_move)
  click(rows()["task_" .. ui_task.id].todo_move)
  assert(not prefs.moving_id and tasks.children(nil)[1].id == ui_task.id)
  click(rows()["task_" .. ui_task.id].todo_move)
  local restore_target = rows()["task_" .. tasks.children(nil)[ui_position].id]
  assert(restore_target.todo_move.sprite == "utility/hint_arrow_down")
  click(restore_target.todo_move)
  for position, task in ipairs(tasks.children(nil)) do assert(task.id == root_order[position].id) end
  click(rows()["task_" .. ui_task.id].todo_move)
  click(find(frame(), "todo_close"))
  assert(not frame() and not prefs.moving_id)
  click(mod_gui.get_button_flow(player).todo_manager_open)
  assert(frame() and rows()["task_" .. ui_task.id].todo_edit.tags.todo_action == "edit")
  click(rows()["task_" .. child.id].todo_edit)
  assert(tasks.update(child.id, {description = "Concurrent change"}))
  assert(not editor.save(player))
  assert(pane().todo_error.caption[1] == "todo.error-conflict")
  click(find(pane(), "todo_reload_editor"))
  assert(not pane().todo_parent)
  click(find(pane(), "todo_save"))
  assert(child.parent_id == ui_task.id)
  assert(tasks.update(child.id, {parent_id = false}))
  runtime.refresh()

  -- V1-AC4: location removal preserves the task; position changes require saving.
  window.resize{index = player.index, gui = player.gui, display_resolution = {width = 900, height = 600}, display_scale = 1}
  assert(tree().style.minimal_width == 740)
  window.resize{index = player.index, gui = player.gui, display_resolution = {width = 900, height = 600}, display_scale = 1.5}
  assert(tree().style.minimal_width == 536)
  window.resize(player)
  assert(rows()["task_" .. root.id].todo_show_location.visible)
  assert(rows()["task_" .. root.id].todo_show_location.tooltip[2] == player.surface.name)
  local original_window = frame()
  assert(locations.charted(player.force, game.surfaces[root.surface_index], root.position),
    "View on map needs a charted place: the spawn area is charted before the checks start")
  click(rows()["task_" .. root.id].todo_show_location)
  assert(player.controller_type == defines.controllers.remote)
  assert(original_window.valid and frame() == original_window and player.opened == original_window)
  assert(player.position.x == root.position.x and player.position.y == root.position.y)
  local action_ok = pcall(function()
    common.preserve_window(player, function() error("Navigation fixture failure") end)
  end)
  assert(not action_ok and not common.is_preserving(player.index))
  click(rows()["task_" .. root.id].todo_edit)
  pane().todo_description.text = "Draft kept while another task changes"
  editor.resize{gui = player.gui, force = player.force, display_resolution = {width = 900, height = 600}, display_scale = 1}
  assert(pane().style.maximal_height == 450)
  assert(pane().todo_description.text == "Draft kept while another task changes")
  editor.resize{gui = player.gui, force = player.force, display_resolution = {width = 900, height = 600}, display_scale = 1.5}
  assert(pane().style.maximal_height == 250)
  assert(pane().todo_description.text == "Draft kept while another task changes")
  editor.resize(player)
  runtime.command{player_index = player.index, parameter = "Refresh"}
  assert(pane().todo_description.text == "Draft kept while another task changes")
  local original_editor = edit_frame()
  local function location_panel() return edit_frame().todo_body.todo_location_side end
  assert(location_panel().todo_view.todo_camera.type == "camera")
  assert(location_panel().todo_view.todo_camera.position.x == root.position.x)
  local draft_location = pane().tags
  local preview_surface = game.create_surface("todo-preview-surface", {width = 32, height = 32})
  local preview_tags = pane().tags
  preview_tags.position, preview_tags.surface_index = {x = 1, y = 2}, preview_surface.index
  pane().tags = preview_tags
  editor.refresh_location(player)
  assert(location_panel().todo_view.todo_camera.surface_index == preview_surface.index)
  game.delete_surface(preview_surface)
  preview_tags.surface_index = 987654321
  pane().tags = preview_tags
  editor.refresh_location(player)
  assert(not location_panel().todo_view.todo_camera and not location_panel().todo_location_go.enabled)
  assert(location_panel().todo_location_clear.enabled and location_panel().todo_location_clear.visible)
  assert(not location_panel().todo_location_go.visible and not location_panel().todo_location_hint.visible)
  assert(pane().todo_description.text == "Draft kept while another task changes")
  pane().tags = draft_location
  editor.refresh_location(player)
  click(find(location_panel(), "todo_location_go"))
  assert(original_editor.valid and edit_frame() == original_editor and player.opened == original_editor)
  assert(pane().todo_description.text == "Draft kept while another task changes")
  click(find(location_panel(), "todo_location_clear"))
  assert(not location_panel().todo_view.todo_camera and not location_panel().todo_location_go.enabled)
  assert(not location_panel().todo_view.visible and location_panel().todo_location_hint.visible,
    "Without a location the panel shows only the hint and Use my position")
  assert(not location_panel().todo_location_go.visible and not location_panel().todo_location_clear.visible)
  assert(location_panel().todo_location_current.visible)
  assert(root.position)
  click(find(pane(), "todo_save"))
  assert(tasks.get(root.id) and not root.position and not root.surface_index)
  assert(not rows()["task_" .. root.id].todo_show_location.visible)
  click(rows()["task_" .. root.id].todo_edit)
  assert(not location_panel().todo_location_go.enabled and not common.is_preserving(player.index))
  click(find(location_panel(), "todo_location_current"))
  assert(location_panel().todo_view.todo_camera.surface_index == player.surface.index)
  click(find(pane(), "todo_save"))
  assert(root.position.x == player.position.x)
  assert(rows()["task_" .. root.id].todo_show_location.visible)
  local physical = player.physical_position
  local physical_surface = player.physical_surface.index
  click(rows()["task_" .. root.id].todo_show_location)
  assert(player.controller_type == defines.controllers.remote)
  assert(player.physical_position.x == physical.x and player.physical_surface.index == physical_surface)

  local surface = game.create_surface("todo-remote-test", {width = 64, height = 64})
  surface.request_to_generate_chunks({0, 0}, 1)
  surface.force_generate_chunk_requests()
  player.force.chart(surface, {{-32, -32}, {32, 32}})
  player.set_controller{type = defines.controllers.remote, surface = surface, position = {24, -12}}
  local remote_id = store.get().next_id
  runtime.command{player_index = player.index, parameter = "Remote view"}
  assert(tasks.get(remote_id).position.x == 24 and tasks.get(remote_id).position.y == -12)
  assert(tasks.get(remote_id).surface_index == surface.index)
  storage.todo_smoke_surface, storage.todo_smoke_task = surface.index, remote_id
  player.set_controller{type = defines.controllers.god}
  player.teleport({0, 0}, game.surfaces[1])
  assert(game.delete_surface(surface))

  runtime.command{player_index = player.index}
  click(rows()["task_" .. ui_task.id].todo_edit)
  click(find(pane(), "todo_delete"))
  local confirmation = assert(player.gui.screen.todo_manager_delete)
  assert(tasks.get(ui_task.id) and not edit_frame().visible and player.opened == confirmation)
  assert(not confirmation.todo_delete_body.todo_keep_children, "A leaf needs no subtree choice")
  click(find(confirmation, "todo_cancel_delete"))
  assert(tasks.get(ui_task.id) and not player.gui.screen.todo_manager_delete and edit_frame().visible)
  click(find(pane(), "todo_delete"))
  click(find(player.gui.screen.todo_manager_delete, "todo_confirm_delete"))
  assert(not tasks.get(ui_task.id) and tasks.get(child.id))
  assert(frame() and not edit_frame())
  local cascade = assert(tasks.create("Delete this branch", player, game.tick, nil, false))
  local cascade_child = assert(tasks.create("Delete this child", player, game.tick, cascade.id, false))
  local cascade_leaf = assert(tasks.create("Delete this leaf", player, game.tick, cascade_child.id, false))
  editor.open(player, cascade.id)
  pane().todo_description.text = "Unsaved notes survive cancellation"
  click(find(pane(), "todo_delete"))
  confirmation = assert(player.gui.screen.todo_manager_delete)
  assert(confirmation.todo_delete_body.todo_keep_children.state and not confirmation.todo_delete_body.todo_delete_children.state)
  runtime.closed{player_index = player.index, element = confirmation}
  assert(not player.gui.screen.todo_manager_delete and edit_frame().visible and player.opened == edit_frame())
  assert(pane().todo_description.text == "Unsaved notes survive cancellation")
  click(find(pane(), "todo_delete"))
  confirmation = player.gui.screen.todo_manager_delete
  local choice = confirmation.todo_delete_body.todo_delete_children
  choice.state = true
  runtime.checked{player_index = player.index, element = choice}
  assert(not confirmation.todo_delete_body.todo_keep_children.state)
  assert(tonumber(find(confirmation, "todo_confirm_delete").caption[2]) == 3)
  assert(tasks.update(cascade_leaf.id, {description = "Another player's change"}))
  click(find(confirmation, "todo_confirm_delete"))
  assert(tasks.get(cascade.id) and tasks.get(cascade_child.id) and tasks.get(cascade_leaf.id))
  assert(confirmation.todo_delete_body.todo_delete_error.caption[1] == "todo.error-delete_conflict")
  click(find(confirmation, "todo_cancel_delete"))
  click(find(pane(), "todo_delete"))
  confirmation = player.gui.screen.todo_manager_delete
  choice = confirmation.todo_delete_body.todo_delete_children
  choice.state = true
  runtime.checked{player_index = player.index, element = choice}
  click(find(confirmation, "todo_confirm_delete"))
  assert(not tasks.get(cascade.id) and not tasks.get(cascade_child.id) and not tasks.get(cascade_leaf.id))
  assert(not player.gui.screen.todo_manager_delete and not edit_frame() and frame())
  panel().location = {x = 42, y = 99}
  runtime.moved{player_index = player.index, element = panel()}
  assert(prefs.panel_location.x == 42 and prefs.panel_location.y == 99)
  panel_renderer.toggle(player)
  assert(not panel() and not prefs.panel_visible)
  panel_renderer.toggle(player)
  assert(panel().location.x == 42 and panel().location.y == 99)
  local other = store.player(987654)
  assert(other.panel_visible and not other.pinned[root.id] and not other.collapsed[1])
  prefs.collapsed[1] = true
  assert(not other.collapsed[1])
  runtime.player_removed{player_index = 987654}
  assert(not store.get().players[987654])
  runtime.resized{player_index = player.index}
  runtime.closed{player_index = player.index, element = frame()}
  assert(not frame() and panel())
  runtime.command{}
  runtime.command{player_index = player.index}
  assert(frame())
  click(rows()["task_" .. root.id].todo_edit)
  runtime.closed{player_index = player.index, element = edit_frame()}
  assert(frame() and not edit_frame())
  local pinned = prefs.pinned
  prefs.pinned = {}
  runtime.refresh()
  assert(not panel() and prefs.panel_visible)
  runtime.player_created{player_index = player.index}
  assert(not panel())
  prefs.pinned = pinned
  runtime.refresh()
  assert(panel())
  original_window = frame()
  click(rows()["task_" .. root.id].todo_show_location)
  storage.todo_smoke_navigation_window = original_window
  storage.todo_smoke_started = true
end

-- Charting takes a few ticks, and View on map refuses places the force has not charted.
local spawn_chunk, spawn_area, chart_ticks = {x = 0, y = 0}, {{-64, -64}, {64, 64}}, 600

local function spawn_charted()
  local force, surface = game.forces.player, game.surfaces[1]
  if not storage.todo_smoke_chart_requested then
    surface.request_to_generate_chunks({0, 0}, 2)
    surface.force_generate_chunk_requests()
    force.chart(surface, spawn_area)
    storage.todo_smoke_chart_requested = true
  end
  assert(game.tick < chart_ticks, "The spawn area was not charted in time")
  return force.is_chunk_charted(surface, spawn_chunk)
end

script.on_nth_tick(1, function()
  if storage.todo_smoke_gui_reloaded then
    local player = game.get_player(1)
    assert(store.get().gui_revision == 37)
    assert(not player.gui.screen.todo_manager_panel, "Legacy empty pinned panel survived reload")
    assert(player.gui.screen.todo_manager_window.todo_tree, "Legacy listing layout survived reload")
    assert(not player.gui.screen.todo_manager_window.todo_content)
    assert(not player.gui.screen.todo_manager_target_picker and not store.player(1).target_picker)
    assert(not player.gui.top.todo_manager_open and not player.gui.top.todo_manager_toggle_panel)
    assert(mod_gui.get_button_flow(player).todo_manager_open.type == "sprite-button")
    assert(store.player(1).panel_visible and tasks.get(1).title == "Persistence fixture")
    assert(not store.player(1).pinned[storage.todo_smoke_finished_pin], "Migration must unpin finished tasks")
    log("TODO_UI_RELOAD_OK")
    log("TODO_RUNTIME_OK")
    script.finish_test()
    return
  end
  if not storage.todo_smoke_started then
    if spawn_charted() then run_checks() end
    return
  end
  assert(storage.todo_smoke_navigation_window.valid)
  assert(game.get_player(1).opened == storage.todo_smoke_navigation_window)
  assert(not game.surfaces[storage.todo_smoke_surface])
  local task = assert(tasks.get(storage.todo_smoke_task))
  assert(locations.describe(task)[2][1] == "todo.missing-surface")
  local player = game.get_player(1)
  local marker = tree_renderer.rows(player.gui.screen.todo_manager_window.todo_tree)["task_" .. task.id].todo_show_location
  assert(marker.visible and not marker.enabled and marker.tooltip[2][1] == "todo.missing-surface")
  local ok, err = locations.navigate(game.get_player(1), task)
  assert(not ok and err == "missing_surface")
  editor.open(player, task.id)
  local missing_preview = player.gui.screen.todo_manager_editor.todo_body.todo_location_side
  assert(not missing_preview.todo_view.todo_camera and not missing_preview.todo_location_go.enabled)
  editor.close(player)
  production_gui_checks(player)
  factopedia_checks(player)
  factory_planner_checks(player)
  store.player(1).pinned = {}
  local old_panel = player.gui.screen.todo_manager_panel
  old_panel.todo_panel_tree.clear()
  old_panel.todo_panel_tree.add{type = "label", caption = "Legacy empty panel"}
  window.close(player)
  local old_window = player.gui.screen.add{type = "frame", name = "todo_manager_window"}
  old_window.add{type = "flow", name = "todo_content"}
  player.gui.screen.add{type = "frame", name = "todo_manager_target_picker"}
  store.player(1).target_picker = {entries = {{kind = "item", name = "iron-plate"}}}
  player.gui.top.add{type = "button", name = "todo_manager_open", caption = "Legacy tasks"}
  player.gui.top.add{type = "button", name = "todo_manager_toggle_panel", caption = "Legacy pin"}
  local finished_pin = assert(tasks.create("Finished pin", player, game.tick, nil, false))
  assert(tasks.update(finished_pin.id, {status = "DONE"}))
  store.player(1).pinned[finished_pin.id] = true
  storage.todo_smoke_finished_pin = finished_pin.id
  store.get().gui_revision = nil
  storage.todo_smoke_gui_reloaded = true
  game.reload_mods()
end)
