-- Optional link to Factory Planner (2.1.24+) through its "fp-interface" remote interface.
-- Factories are read when they are shown, Factory Planner raises no change events.
local M = {}
local interface = "fp-interface"
local required = {"get_factories", "export_factory", "open_factory"}

function M.available()
  local functions = remote.interfaces[interface]
  if not functions then return false end
  for _, name in ipairs(required) do
    if not functions[name] then return false end
  end
  return true
end

local function call(name, ...)
  if not M.available() then return nil end
  local ok, result = pcall(remote.call, interface, name, ...)
  return ok and result or nil
end

function M.factories(player)
  local result = {}
  for _, factory in ipairs(call("get_factories", player.index) or {}) do result[#result + 1] = factory end
  return result
end

-- Factory Planner's own list entry for a link, nil once the factory is deleted.
local function listed(link)
  for _, factory in ipairs(call("get_factories", link.player_index) or {}) do
    if factory.id == link.id then return factory end
  end
end

-- Archived factories are left out: the link is for plans the player is still building.
function M.open_factories(player)
  local result = {}
  for _, factory in ipairs(M.factories(player)) do
    if not factory.archived then result[#result + 1] = factory end
  end
  return result
end

function M.link(player, factory)
  return {id = factory.id, player_index = player.index, name = factory.name}
end

-- Recipe lines, subfloors included (a subfloor's own lines start with the recipe it stands for).
local function count_recipes(floor)
  local count = 0
  for _, line in ipairs(floor.lines or {}) do
    if line.class == "Floor" then count = count + count_recipes(line)
    elseif line.class == "Line" then count = count + 1 end
  end
  return count
end

local function product_sprites(factory)
  local sprites = {}
  for _, item in ipairs(factory.items or {}) do
    local proto = item.proto
    local sprite = item.category == "product" and proto and proto.category and proto.name
      and proto.category .. "/" .. proto.name
    if sprite and helpers.is_valid_sprite_path(sprite) then sprites[#sprites + 1] = sprite end
  end
  return sprites
end

local function summary(link)
  local factory = call("export_factory", link.player_index, link.id)
  if type(factory) ~= "table" then return nil end
  return {name = factory.name or link.name, products = product_sprites(factory),
    recipes = count_recipes(factory.top_floor or {})}
end

-- nil when the factory is gone. Archived factories are not exported: their details aren't needed, and Factory
-- Planner 2.1.24 fails to export some of them. An export can still fail, which leaves summary nil.
function M.read(link)
  local factory = listed(link)
  if not factory then return nil end
  return {archived = factory.archived == true, summary = not factory.archived and summary(link) or nil}
end

function M.owned(player, link)
  return link ~= nil and link.player_index == player.index
end

function M.open(player, link)
  return M.owned(player, link) and call("open_factory", player.index, link.id) == true
end

-- Factory Planner's main window, which it keeps and hides when closed.
M.window_name = "fp_frame_main_dialog"

function M.sprite()
  return helpers.is_valid_sprite_path("fp_mod_gui") and "fp_mod_gui" or "utility/change_recipe"
end

return M
