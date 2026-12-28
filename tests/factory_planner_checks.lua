local runtime = require("scripts.runtime")
local tasks = require("scripts.task_manager")
local store = require("scripts.storage")
local factory_planner = require("integrations.factory_planner")
local tree_renderer = require("gui.task_tree")
local panel_renderer = require("gui.compact_panel")

local function find(root, name)
  if root.name == name then return root end
  for _, child in ipairs(root.children) do
    local found = find(child, name)
    if found then return found end
  end
end

local fixture = "todo-factory-planner-fixture"  -- tests/factory_planner_fixture.lua, in the fixture mod

local function set(key, value) remote.call(fixture, "set", key, value) end
local function opened() return remote.call(fixture, "opened") end

return function(player)
  local function click(element) runtime.clicked{player_index = player.index, element = element} end
  local function changed(element) runtime.production_changed{player_index = player.index, element = element} end
  local function window() return player.gui.screen.todo_manager_window end
  local function editor() return player.gui.screen.todo_manager_editor end
  local function pane() return editor().todo_body.todo_editor end
  local function row(id) return tree_renderer.rows(window().todo_tree)["task_" .. id] end
  local function choose(caption)
    for index, item in ipairs(pane().todo_factory.items) do
      if item == caption or (type(item) == "table" and (item[1] == caption or item[2] == caption)) then
        pane().todo_factory.selected_index = index
        changed(pane().todo_factory)
        return
      end
    end
    error("Factory missing in selector: " .. caption)
  end
  local function close_fake() remote.call(fixture, "hide", player.index) end
  -- Factory Planner shows its window, and nothing of ours reopens over it while it does.
  local function shown()
    return remote.call(fixture, "shown", player.index) and #remote.call(fixture, "appeared") == 0
  end

  assert(not factory_planner.available())
  runtime.command{player_index = player.index, parameter = "Without Factory Planner"}
  local plain = assert(tasks.get(store.get().next_id - 1))
  runtime.command{player_index = player.index}
  click(row(plain.id).todo_edit)
  assert(not pane().todo_factory, "The section needs Factory Planner or an existing link")
  runtime.closed{player_index = player.index, element = editor()}

  remote.call(fixture, "install")
  assert(factory_planner.available())
  local listed = factory_planner.open_factories(player)
  assert(#listed == 1 and listed[1].id == 11, "Archived factories must not be offered")
  local summary = assert(factory_planner.summary({id = 11, player_index = 1, name = "Gears"}))
  assert(summary.done == 2 and summary.total == 3, "Lines are counted through subfloors")
  assert(#summary.products == 1 and summary.products[1] == "item/iron-gear-wheel")

  -- Linking from the editor shows the factory and saves the link with the task.
  click(row(plain.id).todo_edit)
  assert(#pane().todo_factory.items == 2 and not pane().todo_factory_info.visible)
  choose("Gears")
  local info = pane().todo_factory_info
  assert(info.visible and info.todo_factory_products.caption == "[img=item/iron-gear-wheel]")
  local progress = info.todo_factory_status.caption
  assert(progress[1] == "todo.factory-progress" and progress[2] == "2" and progress[3] == "3")
  assert(info.todo_open_factory.visible)
  click(find(pane(), "todo_open_factory"))
  assert(pane().todo_error.caption[1] == "todo.error-unsaved_changes" and #opened() == 0)
  click(find(pane(), "todo_save"))
  local link = tasks.get(plain.id).factory
  assert(link.id == 11 and link.player_index == 1 and link.name == "Gears")

  -- The list opens it, and Factory Planner's window replaces ours.
  local button = row(plain.id).todo_show_factory
  assert(button.visible and button.tooltip[1] == "todo.factory-open-help")
  click(button)
  assert(opened()[1] == 11 and not window() and not editor())
  assert(shown(), "Factory Planner's window must stay shown")
  close_fake()

  runtime.command{player_index = player.index}
  click(row(plain.id).todo_edit)
  assert(pane().todo_factory.selected_index == 2)
  click(find(pane(), "todo_open_factory"))
  assert(opened()[2] == 11 and not editor() and not window())
  assert(shown(), "Factory Planner's window must stay shown")
  close_fake()

  -- A refusal (open dialogs in Factory Planner) keeps our windows.
  set("refuse", true)
  runtime.command{player_index = player.index}
  click(row(plain.id).todo_edit)
  click(find(pane(), "todo_open_factory"))
  assert(editor() and pane().todo_error.caption[1] == "todo.error-factory_open")
  set("refuse", nil)

  -- A deleted factory is reported and can be unlinked.
  set("deleted", true)
  runtime.closed{player_index = player.index, element = editor()}
  click(row(plain.id).todo_edit)
  assert(pane().todo_factory_info.todo_factory_status.caption[1] == "todo.factory-missing")
  assert(not pane().todo_factory_info.todo_open_factory.visible)
  choose("todo.factory-none")
  click(find(pane(), "todo_save"))
  assert(tasks.get(plain.id).factory == nil)
  set("deleted", nil)

  -- Another player's link is kept, readable, and only its owner can open it.
  assert(tasks.update(plain.id, {factory = {id = 11, player_index = 2, name = "Gears"}}))
  runtime.refresh()
  assert(not row(plain.id).todo_show_factory.visible)
  click(row(plain.id).todo_edit)
  local foreign = pane().todo_factory.items[pane().todo_factory.selected_index]
  assert(foreign[1] == "todo.factory-owner" and pane().todo_factory_info.todo_factory_status.caption[1] == "todo.factory-missing")
  runtime.closed{player_index = player.index, element = editor()}

  -- The pinned tasks panel has the same button.
  assert(tasks.update(plain.id, {factory = {id = 11, player_index = 1, name = "Gears"}}))
  store.player(player.index).pinned[plain.id] = true
  runtime.refresh()
  local function pinned() return panel_renderer.rows(panel_renderer.find(player).todo_panel_tree)["task_" .. plain.id] end
  assert(pinned().todo_show_factory.visible)

  local _, err = tasks.update(plain.id, {factory = {id = "11", player_index = 1, name = "Gears"}})
  assert(err == "invalid_factory")

  -- Without Factory Planner, links stay but nothing calls it.
  remote.call(fixture, "uninstall")
  runtime.refresh()
  assert(not row(plain.id).todo_show_factory.visible and not pinned().todo_show_factory.visible)
  click(row(plain.id).todo_edit)
  assert(pane().todo_factory_info.todo_factory_status.caption[1] == "todo.factory-unavailable")
  runtime.closed{player_index = player.index, element = editor()}
  runtime.closed{player_index = player.index, element = window()}
  assert(tasks.delete(plain.id))
  log("TODO_FACTORY_PLANNER_OK")
end
