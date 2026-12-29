local M = {}

function M.capture(player)
  return {
    position = {x = player.position.x, y = player.position.y},
    surface_index = player.surface.index
  }
end

function M.surface_name(surface)
  if surface.planet then return surface.planet.prototype.localised_name end
  if surface.platform then return surface.platform.name end
  return surface.name
end

function M.planets()
  local result, fallback = {}, {}
  for _, surface in pairs(game.surfaces) do
    fallback[#fallback + 1] = surface
    if surface.planet or surface.platform then result[#result + 1] = surface end
  end
  result = #result > 0 and result or fallback
  table.sort(result, function(a, b) return a.index < b.index end)
  return result
end

function M.describe(task)
  if not task.position or not task.surface_index then return {"todo.no-location"} end
  local surface = game.surfaces[task.surface_index]
  return {"todo.location", surface and surface.name or {"todo.missing-surface"},
    string.format("%.1f", task.position.x), string.format("%.1f", task.position.y)}
end

local chunk_size = 32

-- Remote view only draws chunks the player's force has charted. A surface built under another
-- force, such as a mod's planning surface, stays black there even though a camera can show it.
function M.charted(force, surface, position)
  local chunk = {x = math.floor(position.x / chunk_size), y = math.floor(position.y / chunk_size)}
  return force.is_chunk_charted(surface, chunk)
end

function M.navigate(player, task)
  if not task.position or not task.surface_index then return nil, "no_location" end
  local surface = game.surfaces[task.surface_index]
  if not surface then return nil, "missing_surface" end
  if not M.charted(player.force, surface, task.position) then return nil, "not_charted" end
  local ok = pcall(function()
    player.set_controller{
      type = defines.controllers.remote, position = task.position, surface = surface
    }
  end)
  if not ok or player.controller_type ~= defines.controllers.remote
      or player.surface.index ~= surface.index
      or math.abs(player.position.x - task.position.x) > 1 / 256
      or math.abs(player.position.y - task.position.y) > 1 / 256 then return nil, "navigation_unavailable" end
  return true
end

return M
