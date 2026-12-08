-- Loopback "network" for standalone mode (Entangled Worlds disabled): same API as ew_adapter's message layer.
-- Everything is delivered locally; this client is always the host. Lets the full fight flow run solo.
local M = { handlers = {}, peer_id = "local" }
M.LOCAL_ONLY_TAG = nil      -- ew_adapter: the tag that keeps an entity off the network (nothing to keep off here)

function M.on(kind, fn) M.handlers[kind] = fn end

function M.send(kind, payload, target)
	if target and target ~= M.peer_id then return end
	local fn = M.handlers[kind]
	if fn then fn(payload or false, M.peer_id) end
end

M.send_fast = M.send

function M.is_host() return true end
function M.my_peer_id() return M.peer_id end
function M.players() return { [M.peer_id] = { peer_id = M.peer_id, name = "you" } } end
function M.roster() return { M.peer_id } end
function M.peer_entity(_)
	local list = EntityGetWithTag("player_unit")
	return list and list[1] or nil
end
function M.peer_name(peer) return peer == M.peer_id and "you" or tostring(peer) end
function M.peer_of_entity(_) return nil end
function M.proxy_option(_) return nil end
function M.force_update_inventory() end
function M.status_lines() return { "Standalone mode (Entangled Worlds disabled): solo tests only" } end
-- ew_adapter's setup API (0.3.9) - nothing to set up without Entangled Worlds
M.takeover = { active = true, attempted = true, removed = 0 }
function M.update(_) end
function M.setup_problems() return {} end
function M.is_ghost() return false end
function M.tether_range() return 0 end
function M.rebuild_peer_later(_, _) end   -- 0.3.17 (EW only: rebuild EW's copy of a player after their reset)

return M
