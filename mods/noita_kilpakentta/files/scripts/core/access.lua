-- Who may use the developer side of the mod (0.3.17; user 2026-12-06: "Non-hosts should not be allowed to have the
-- developer mod options ... a friend gave himself 25 instances of glass cannon ... there should be an elegant solution").
-- One rule: in another player's game you are a GUEST, and the developer side is the host's.
--   solo  - standalone (Entangled Worlds off): everything, as before
--   host  - Entangled Worlds, this game hosts the session: everything
--   guest - Entangled Worlds, someone else hosts:
--             * the dev panel is a read-only Info view (dev/dev_panel.lua); every dev tool refuses (dev/dev_tools.lua)
--             * the looks (All sight, Arena brightness, Time of day, Clear sky) are the host's (world/environment.lua,
--               sent with the host's state message); Arena lighting too (the fight tuning), and a game started with
--               another lighting shader is on the host's setup checklist (match/sync.lua)
--             * the Mod Settings menu shows a guest only his own settings while in a run (settings.lua reads the role
--               this file writes to the Mod Setting "role")
-- The test shortcuts were host-only already (core/app.lua run_test_shortcut).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")

local M = { role = nil }

M.SETTING = "noita_kilpakentta.role"   -- runtime value for settings.lua: "solo" | "host" | "guest"

-- every frame, every game (cheap: the Mod Setting is only written when the role changes)
function M.update(app)
	local role
	if app.mode ~= "ew" then
		role = "solo"
	elseif app.net.is_host() then
		role = "host"
	else
		role = "guest"
	end
	if role ~= M.role then
		M.role = role
		ModSettingSet(M.SETTING, role)
		local env = dofile_once("mods/noita_kilpakentta/files/scripts/world/environment.lua")
		env.guest = (role == "guest")
		log.info("access: this game is the %s - developer tools %s", role,
			role == "guest" and "are the host's (Info view only)" or "available")
	end
end

function M.is_guest() return M.role == "guest" end

-- the developer tools (dev panel tabs, dev actions): not for guests
function M.dev_allowed() return M.role ~= "guest" end

-- for dev actions: true (and a line on screen) when this game may not use them
function M.refuse(what)
	if M.dev_allowed() then return false end
	GamePrint("Developer tools are the host's (" .. tostring(what or "dev tool") .. ")")
	log.warn("dev tool refused (guest): %s", tostring(what))
	return true
end

return M
