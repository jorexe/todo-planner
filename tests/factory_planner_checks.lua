local runtime = require("scripts.runtime")
local tasks = require("scripts.task_manager")
local store = require("scripts.storage")
local factory_planner = require("integrations.factory_planner")
local factory_link = require("gui.factory_link")
local editor_gui = require("gui.task_editor")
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
  local function card() return factory_link.card(pane()) end
  local function dropdown() return card().todo_factory_row.todo_factory end
  local function open_button() return card().todo_factory_row.todo_open_factory end
  local function row(id) return tree_renderer.rows(window().todo_tree)["task_" .. id] end
  local function choose(caption)
    for index, item in ipairs(dropdown().items) do
      if item == caption or (type(item) == "table" and (item[1] == caption or item[2] == caption)) then
        dropdown().selected_index = index
        changed(dropdown())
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
  assert(not card(), "The card needs Factory Planner or an existing link")
  runtime.closed{player_index = player.index, element = editor()}

  remote.call(fixture, "install")
  assert(factory_planner.available())
  local listed = factory_planner.open_factories(player)
  assert(#listed == 1 and listed[1].id == 11, "Archived factories must not be offered")
  local summary = assert(factory_planner.summary({id = 11, player_index = 1, name = "Gears"}))
  assert(summary.recipes == 3, "Recipes are counted through subfloors")
  assert(#summary.products == 1 and summary.products[1] == "item/iron-gear-wheel")

  -- Without a link the card only offers the factories, beside the form on a wide screen.
  click(row(plain.id).todo_edit)
  assert(card().parent.name == "todo_side")
  assert(#dropdown().items == 2 and not card().todo_factory_info.visible)
  assert(not open_button().visible and not card().todo_factory_status.visible)

  -- Choosing a factory shows its products and recipe count; it opens once the task is saved.
  choose("Gears")
  local info = card().todo_factory_info
  assert(info.visible and info.todo_factory_products.visible)
  assert(info.todo_factory_products.children[1].sprite == "item/iron-gear-wheel")
  local recipes = info.todo_factory_recipes.caption
  assert(recipes[1] == "todo.factory-recipes" and recipes[2] == "3")
  -- A narrow screen moves the card into the form, after the production card, and keeps the choice.
  editor_gui.resize{index = player.index, gui = player.gui, force = player.force,
    display_resolution = {width = 800, height = 600}, display_scale = 1}
  assert(card().parent == pane() and card().get_index_in_parent() == pane().todo_production.get_index_in_parent() + 1)
  assert(dropdown().selected_index == 2 and dropdown().items[2] == "Gears" and card().todo_factory_info.visible)
  editor_gui.resize(player)
  assert(card().parent.name == "todo_side" and dropdown().selected_index == 2)
  assert(open_button().visible and not open_button().enabled)
  assert(open_button().tooltip[1] == "todo.factory-save-to-open")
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
  assert(dropdown().selected_index == 2 and open_button().enabled)
  assert(open_button().tooltip[1] == "todo.factory-open-help")
  -- Any unsaved edit disables it, rather than letting the click fail.
  pane().todo_description.text = "Draft"
  changed(pane().todo_description)
  assert(not open_button().enabled and open_button().tooltip[1] == "todo.factory-save-to-open")
  click(find(pane(), "todo_reload_editor"))
  assert(open_button().enabled)
  click(open_button())
  assert(opened()[2] == 11 and not editor() and not window())
  assert(shown(), "Factory Planner's window must stay shown")
  close_fake()

  -- A refusal (open dialogs in Factory Planner) keeps our windows.
  set("refuse", true)
  runtime.command{player_index = player.index}
  click(row(plain.id).todo_edit)
  click(open_button())
  assert(editor() and pane().todo_error.caption[1] == "todo.error-factory_open")
  set("refuse", nil)

  -- A factory Factory Planner fails to export is not reported as deleted, and still opens.
  set("broken", true)
  runtime.closed{player_index = player.index, element = editor()}
  click(row(plain.id).todo_edit)
  assert(card().todo_factory_status.caption[1] == "todo.factory-unreadable" and not card().todo_factory_info.visible)
  assert(open_button().enabled and open_button().tooltip[1] == "todo.factory-open-help")
  set("broken", nil)

  -- A deleted factory is reported and can be unlinked.
  set("deleted", true)
  runtime.closed{player_index = player.index, element = editor()}
  click(row(plain.id).todo_edit)
  assert(card().todo_factory_status.caption[1] == "todo.factory-missing" and not card().todo_factory_info.visible)
  assert(open_button().visible and not open_button().enabled)
  choose("todo.factory-none")
  click(find(pane(), "todo_save"))
  assert(tasks.get(plain.id).factory == nil)
  set("deleted", nil)

  -- Many products are capped, with a count of the rest.
  set("many", true)
  assert(tasks.update(plain.id, {factory = {id = 11, player_index = 1, name = "Gears"}}))
  click(row(plain.id).todo_edit)
  local products = card().todo_factory_info.todo_factory_products.children
  assert(#products == 6 and products[5].type == "sprite-button" and products[6].caption == "+2")
  runtime.closed{player_index = player.index, element = editor()}
  set("many", nil)

  -- A factory that only makes the task's own goal doesn't repeat its icon.
  assert(tasks.update(plain.id, {production = {type = "item", name = "iron-gear-wheel", recipe = "iron-gear-wheel"}}))
  click(row(plain.id).todo_edit)
  assert(card().todo_factory_info.visible and not card().todo_factory_info.todo_factory_products.visible)
  runtime.closed{player_index = player.index, element = editor()}
  assert(tasks.update(plain.id, {production = false}))

  -- An archived factory stays linked and says so.
  assert(tasks.update(plain.id, {factory = {id = 12, player_index = 1, name = "Old smelting"}}))
  click(row(plain.id).todo_edit)
  local archived = dropdown().items[dropdown().selected_index]
  assert(archived[1] == "todo.factory-archived" and archived[2] == "Old smelting")
  runtime.closed{player_index = player.index, element = editor()}
  assert(tasks.update(plain.id, {factory = false}))

  -- A player without open factories is told why the list is empty.
  set("empty", true)
  click(row(plain.id).todo_edit)
  assert(card().todo_factory_status.caption[1] == "todo.factory-empty")
  runtime.closed{player_index = player.index, element = editor()}
  set("empty", nil)

  -- Another player's link is kept and readable, and only its owner can open it.
  assert(tasks.update(plain.id, {factory = {id = 11, player_index = 2, name = "Gears"}}))
  runtime.refresh()
  assert(not row(plain.id).todo_show_factory.visible)
  click(row(plain.id).todo_edit)
  local foreign = dropdown().items[dropdown().selected_index]
  assert(foreign[1] == "todo.factory-owner" and card().todo_factory_info.visible)
  assert(card().todo_factory_status.caption[1] == "todo.factory-owner-only")
  assert(not open_button().enabled and open_button().tooltip[1] == "todo.factory-owner-only")
  runtime.closed{player_index = player.index, element = editor()}

  -- The pinned tasks panel has the same button.
  assert(tasks.update(plain.id, {factory = {id = 11, player_index = 1, name = "Gears"}}))
  store.player(player.index).pinned[plain.id] = true
  runtime.refresh()
  local function pinned() return panel_renderer.rows(panel_renderer.find(player).todo_panel_tree)["task_" .. plain.id] end
  assert(pinned().todo_show_factory.visible)

  local _, err = tasks.update(plain.id, {factory = {id = "11", player_index = 1, name = "Gears"}})
  assert(err == "invalid_factory")

  -- Without Factory Planner nothing of it shows, and saving keeps the link for when it's back.
  remote.call(fixture, "uninstall")
  runtime.refresh()
  assert(not row(plain.id).todo_show_factory.visible and not pinned().todo_show_factory.visible)
  click(row(plain.id).todo_edit)
  assert(not card())
  click(find(pane(), "todo_save"))
  assert(tasks.get(plain.id).factory.id == 11)
  runtime.closed{player_index = player.index, element = window()}
  assert(tasks.delete(plain.id))
  log("TODO_FACTORY_PLANNER_OK")
end
