-- Loopback "network" for standalone mode (Entangled Worlds disabled): same API as ew_adapter's message layer.
-- Everything is delivered locally; this client is always the host. Lets the full match flow run solo against a
-- training dummy (Phase 1).
local M = { handlers = {}, peer_id = "local" }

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
function M.proxy_option(_) return nil end
function M.force_update_inventory() end

return M
