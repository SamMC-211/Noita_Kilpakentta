-- Arena music (0.3.18, user 2026-12-06: "a good folder for me to put custom music that I want to play during the arena
-- fights (packaged into the mod build) ... randomly shuffle play from any of the added songs in the playlist at the same
-- volume as the game, provide a slider within the mod settings to allow players to be able to turn the music down or
-- off"; answers: a new song each fight, everyone hears the same song, songs as mastered + per-song trims).
--
--   * The songs: <project>/music/ -> tools/audio/build_music.py -> files/audio/nk_music.bank (FMOD 2.01, events
--     music/nk_arena/01..NN routed to the game's own music bus, so the game's Music volume applies), the event
--     mapping (init.lua registers it) and nk_music_playlist.lua (ids, titles, lengths). A zip built with -NoMusic has
--     no bank: nothing plays and nothing breaks.
--   * The host's game shuffles (every song once before any repeats) and sends PER_FIGHT song ids with each fight start
--     (fight_controller: payload.music). Every game plays them from FIGHT!: the first one, then the next if the fight
--     outlasts it. When the fight ends the song fades out; the next fight starts a new one from the beginning.
--   * Playback ("Sound loop", the default): an entity at the camera with an AudioLoopComponent playing the song; every
--     frame GameEntityPlaySoundLoop passes the volume as the event's "intensity" parameter, which the song's volume
--     follows (40*log10 of it in dB, see build_music.py) - so the Music volume slider works at once. The fallback
--     ("Noita's music system", a restart): GameTriggerMusicEvent - the game's Music volume only.
--   * While a song plays the game's own music is faded out (Mod Settings > Audio).
-- Nothing here is synced but the host's choice of songs: each game plays its own copy.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")

local M = {
	loaded = false, available = false, status = "not loaded",
	tracks = {}, by_id = {}, built = nil,
	engine = nil,             -- "loop" | "music_system" (read once: the music system needs a restart to change)
	bag = {}, last_picked = nil,
	fight_n = nil,            -- the fight whose songs play (nil: none)
	queue = nil, qi = 0, gave_up = false,
	cur = nil,                -- { track, entity, started, ends, fade }
	fading = {},              -- earlier songs fading out: { entity, fade }
	vol = nil,                -- 0..1, the player's Music volume
	notice = nil,             -- { text, start }
	next_hush = 0,
	swept = false,
}
M.BANK = "mods/noita_kilpakentta/files/audio/nk_music.bank"
M.PLAYLIST = "mods/noita_kilpakentta/files/audio/nk_music_playlist.lua"
M.TAG = "nk_music"                -- the AudioLoopComponent's tag (GameEntityPlaySoundLoop) and the entity's tag
M.PER_FIGHT = 3                   -- songs sent per fight (a long fight goes on to the next)
M.FADE_IN, M.FADE_OUT = 45, 120   -- frames
M.NOTICE_TIME = 300               -- frames the "Now playing" line shows
M.HUSH_EVERY = 180                -- frames between fading out the game's own music while a song plays

local function setting(id, default)
	local v = ModSettingGet("noita_kilpakentta." .. id)
	if v == nil then return default end
	return v
end

-- ------------------------------------------------------------------------------------------- the playlist
function M.load()
	if M.loaded then return M.available end
	M.loaded = true
	M.engine = setting("music_engine", "loop")
	if not (ModDoesFileExist and ModDoesFileExist(M.BANK) and ModDoesFileExist(M.PLAYLIST)) then
		M.status = "no music in this build"
		return false
	end
	local ok, list = pcall(dofile_once, M.PLAYLIST)
	if not ok or type(list) ~= "table" or type(list.tracks) ~= "table" then
		M.status = "the playlist could not be read"
		log.warn("music: %s could not be read (%s)", M.PLAYLIST, tostring(list))
		return false
	end
	for _, t in ipairs(list.tracks) do
		if type(t) == "table" and t.id and t.event and tonumber(t.seconds) then
			t.seconds = tonumber(t.seconds)
			table.insert(M.tracks, t)
			M.by_id[t.id] = t
		end
	end
	M.built = list.built
	M.available = #M.tracks > 0
	M.status = M.available and string.format("%d song(s)", #M.tracks) or "the playlist is empty"
	log.info("music: %s (built %s, %s)", M.status, tostring(M.built), M.engine)
	return M.available
end

-- ------------------------------------------------------------------------------------------- host: the shuffle
-- An own little generator (Park-Miller), seeded from the clock: it leaves the game's Random() alone.
local rng = nil
local function rand(n)
	if not rng then
		local y, mo, d, h, mi, s = GameGetDateAndTimeLocal()
		rng = ((((((y or 0) * 13 + (mo or 0)) * 32 + (d or 0)) * 24 + (h or 0)) * 60 + (mi or 0)) * 60 + (s or 0)
			+ GameGetFrameNum() * 7919) % 2147483647
		if rng <= 0 then rng = 12345 end
	end
	rng = (rng * 16807) % 2147483647
	return 1 + rng % n
end

local function refill()
	local ids = {}
	for _, t in ipairs(M.tracks) do table.insert(ids, t.id) end
	for i = #ids, 2, -1 do
		local j = rand(i)
		ids[i], ids[j] = ids[j], ids[i]
	end
	-- the bag is used from its end: never the same song twice in a row across a refill
	if #ids > 1 and ids[#ids] == M.last_picked then ids[#ids], ids[1] = ids[1], ids[#ids] end
	M.bag = ids
end

local function next_id()
	if #M.bag == 0 then refill() end
	local id = table.remove(M.bag)
	M.last_picked = id
	return id
end

-- the host: song ids for the next fight (nil = no music in the host's build - then nobody hears any)
function M.pick_for_fight()
	if not M.load() then return nil end
	local out = {}
	for _ = 1, math.min(M.PER_FIGHT, #M.tracks) do table.insert(out, next_id()) end
	return out
end

-- ------------------------------------------------------------------------------------------- playback
local function spawn_loop(app, track)
	local cx, cy = GameGetCameraPos()
	local e = EntityCreateNew("nk_music")
	EntitySetTransform(e, cx, cy)
	EntityAddTag(e, M.TAG)
	if app and app.net and app.net.LOCAL_ONLY_TAG then EntityAddTag(e, app.net.LOCAL_ONLY_TAG) end
	EntityAddComponent2(e, "AudioLoopComponent", {
		_tags = M.TAG, file = M.BANK, event_name = track.event,
		auto_play = false, calculate_material_lowpass = false, volume_autofade_speed = 0.25,
	})
	return e
end

local function fade_out_current()
	local c = M.cur
	if not c then return end
	M.cur = nil
	if M.engine == "music_system" then
		GameTriggerMusicFadeOutAndDequeueAll(1.5)
	elseif c.entity then
		table.insert(M.fading, { entity = c.entity, fade = c.fade or 1 })
	end
end

local function start_next(app, now)
	local q = M.queue or {}
	for _ = 1, #q do
		M.qi = M.qi % #q + 1
		local t = M.by_id[q[M.qi]]
		if t then
			M.cur = { track = t, started = now, ends = now + math.floor(t.seconds * 60 + 0.5), fade = 0 }
			if M.engine == "music_system" then
				local cx, cy = GameGetCameraPos()
				GameTriggerMusicFadeOutAndDequeueAll(4.0)
				GameTriggerMusicEvent(t.event, false, cx, cy)
				M.cur.fade = 1
			else
				M.cur.entity = spawn_loop(app, t)
			end
			M.notice = { text = t.title or t.id, start = now }
			log.info("music: fight %s plays %s '%s' (%.0f s)", tostring(M.fight_n), t.id, tostring(t.title), t.seconds)
			return
		end
	end
	M.gave_up = true                     -- none of the host's songs is in this game's build (another zip)
	log.info("music: the host's songs for fight %s are not in this build - no music", tostring(M.fight_n))
end

-- one playing loop: at the camera, at its volume (must be called every frame, or the loop fades out by itself)
local function drive_loop(e, intensity)
	if not e or not EntityGetIsAlive(e) then return false end
	local cx, cy = GameGetCameraPos()
	EntitySetTransform(e, cx, cy)
	GameEntityPlaySoundLoop(e, M.TAG, math.max(0, math.min(1, intensity)))
	return true
end

-- every frame, every game. fight = fight_client.fight
function M.update(app, fight, now)
	if not M.swept then
		-- loops left in a saved game from a session that ended mid-song: gone
		M.swept = true
		for _, e in ipairs(EntityGetWithTag(M.TAG) or {}) do EntityKill(e) end
	end
	if not M.load() then return end
	if M.vol == nil or now % 30 == 0 then
		M.vol = math.max(0, math.min(1, (tonumber(setting("music_volume", 100)) or 100) / 100))
	end
	local live = fight ~= nil and fight.phase == "live" and type(fight.music) == "table" and #fight.music > 0
	if live and M.vol > 0.001 then
		if M.fight_n ~= fight.n then                         -- a new fight: its first song from the beginning
			M.fight_n, M.queue, M.qi, M.gave_up = fight.n, fight.music, 0, false
			fade_out_current()
			start_next(app, now)
		elseif not M.gave_up and (M.cur == nil or now >= M.cur.ends) then   -- the song ended (or the volume came back)
			fade_out_current()
			start_next(app, now)
		end
	else
		fade_out_current()
		if not live then M.fight_n = nil end
	end
	-- the loops: the current one fades in, earlier ones fade out and go
	if M.engine ~= "music_system" then
		local c = M.cur
		if c then
			c.fade = math.min(1, (c.fade or 0) + 1 / M.FADE_IN)
			if not drive_loop(c.entity, M.vol * c.fade) then M.cur = nil end
		end
		for i = #M.fading, 1, -1 do
			local f = M.fading[i]
			f.fade = f.fade - 1 / M.FADE_OUT
			if f.fade <= 0 or not drive_loop(f.entity, M.vol * f.fade) then
				if f.entity and EntityGetIsAlive(f.entity) then EntityKill(f.entity) end
				table.remove(M.fading, i)
			end
		end
		-- the game's own music fades out while a song plays (its music system would play over ours)
		if c and setting("music_mute_game", "mute") == "mute" and now >= M.next_hush then
			GameTriggerMusicFadeOutAndDequeueAll(2.0)
			M.next_hush = now + M.HUSH_EVERY
		end
	end
end

-- "Now playing: ..." for a few seconds at the bottom of the screen (display only)
function M.draw_notice(gui, now, widgets)
	local n = M.notice
	if not n then return end
	local t = now - n.start
	if t > M.NOTICE_TIME or setting("music_show_title", true) == false then
		if t > M.NOTICE_TIME then M.notice = nil end
		return
	end
	local a = math.min(1, t / 20, (M.NOTICE_TIME - t) / 40)
	local s = "Now playing: " .. tostring(n.text)
	local sw, sh = GuiGetScreenDimensions(gui)
	local tw, th = GuiGetTextDimensions(gui, s)
	local x, y = math.floor((sw - tw) / 2), sh - th - 26
	widgets.backing(gui, 1, x - 6, y - 3, tw + 12, th + 6, 0.55 * a)
	widgets.text(gui, x, y, s, { 0.95, 0.85, 0.55, a })
end

-- dev panel
function M.status_line()
	M.load()
	if not M.available then return "Music: " .. M.status end
	local c = M.cur
	local playing = c and string.format("playing %s '%s'", c.track.id, tostring(c.track.title)) or "not playing"
	return string.format("Music: %s (%s), %s, volume %d%%", M.status, M.engine or "?", playing,
		math.floor((M.vol or 1) * 100 + 0.5))
end

return M
