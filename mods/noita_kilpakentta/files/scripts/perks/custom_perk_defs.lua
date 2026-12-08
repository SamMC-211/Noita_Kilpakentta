-- The mod's own perks (0.3.20, user 2026-12-07, "Custom Perks"). Plain data, read in two places:
--   * perks/perk_list_append.lua (appended to the game's data/scripts/perks/perk_list.lua, init.lua): the real perks -
--     the game's perk pickup, the HUD icon and Entangled Worlds' perk sync (it gives a player's perks to its copies of
--     him in the other games) all work as for the game's own perks;
--   * progression/offers.lua: the perk pick and the pool editor (their own "Modded perks" section, user: "in their own
--     area below where the base game perks are"; right click = the perk's settings when it has any).
-- The behaviour lives in perks/custom_perks.lua (the mod's frame loop), not in the perks themselves: what the others
-- must see or feel travels as protocol "perk_fx". Ids are prefixed NK_ (the game's flags become PERK_PICKED_NK_...).
-- Names and descriptions are plain English (no translation keys).
local M = {}

M.LIST = {
	{
		id = "NK_COMEBACK", name = "Monstrous Return",
		-- 0.3.31: the clock (30 s to take a life, +30 s for each - host's settings)
		desc = "When you would die in a fight, you rise again as one of the strongest creatures of the depths, with 30 seconds to take a life. Every life it takes adds 30 seconds; when the time runs out, you fall. Once per fight.",
		icon = "mods/noita_kilpakentta/files/ui_gfx/perk_icons/nk_comeback.png", status = "ok", cfg = "creatures",
		-- user: "A perk that allows a player to come back chaotic polymorphed as a possibly enemy that exists in the chaotic
		-- polymorph pool but only one of the stronger possible enemies"; answer: the creature until it dies
	},
	{
		id = "NK_AQUATIC", name = "Child of the Deep",
		desc = "In water you swim far faster and never drown, and tentacles lash out from you at enemies close by.",
		icon = "mods/noita_kilpakentta/files/ui_gfx/perk_icons/nk_aquatic.png", status = "ok", cfg = "aquatic",
		-- user: "When submerged in water gain significant movement speed and nearby enemies get attacked with the tentacle
		-- attacked, you also can't drown in water (This should replace the existing breathless perk and that perk should
		-- be disabled by default)"
	},
	{
		id = "NK_STILLNESS", name = "Mending Sigil",
		desc = "Stand still: a shield rises around you and a great sigil is drawn beneath you. Hold still until it is complete and you heal to full. Moving or casting breaks it.",
		icon = "mods/noita_kilpakentta/files/ui_gfx/perk_icons/nk_stillness.png", status = "ok", cfg = "stillness",
		-- user: "While holding still and not moving gain a basic shield and start an 8s countdown, when this countdown
		-- completes you heal to full health (there should be a bright sigil that slowly gets drawn outwardly ...) but the
		-- sigil should be much of a larger radius than the base sigil size so other players are able to see"; answer:
		-- moving or casting resets it, repeatable
	},
	{
		id = "NK_DIVINE", name = "Divine Intervention",
		desc = "When you fall in a fight, a holy bomb is left where you fell. It goes off after 2 seconds - if its blast takes a life, you rise again there with half your health. Once per fight.",
		icon = "mods/noita_kilpakentta/files/ui_gfx/perk_icons/nk_divine.png", status = "ok", cfg = "divine",
		-- user 2026-12-07: "Make a custom perk that releases a holy bomb on death, the holy bomb should detonate after 1
		-- second and (granted there are more than 1 players left) if the holy bomb kills anyone, you respawn into the
		-- arena fight with 50% health"; the name: "Divine Intervention". perks/divine.lua
	},
	{
		id = "NK_DUCKS", name = "Duck you!",
		desc = "When an enemy hurts you, a Flock of Ducks flies at the nearest enemy - and the ducks home in. Then it needs 7 seconds to recharge.",
		icon = "mods/noita_kilpakentta/files/ui_gfx/perk_icons/nk_ducks.png", status = "ok", cfg = "ducks",
		-- user 2026-12-07: "Create another custom perk called "Duck you!" where upon taking damage, cast a "Flock of Ducks"
		-- spell towards the nearest enemy. The ducks should home in on enemies but otherwise should behave as normal. The
		-- perk should have a cooldown of 7 seconds (editable in the custom perk settings area)". perks/ducks.lua
	},
	{
		id = "NK_REFLUX", name = "Acid Reflux",
		desc = "Every 10 seconds in a fight you throw up a stream of acid for 3 seconds, wherever you aim. Acid can't hurt you any more.",
		icon = "mods/noita_kilpakentta/files/ui_gfx/perk_icons/nk_reflux.png", status = "ok", cfg = "reflux",
		-- user 2026-12-07: "every 10 seconds you throw up a stream acid for 3 seconds (throwing up is a thing that already
		-- happens in this game so utilize that feature but change the liquid to be acid". perks/reflux.lua
	},
}

M.BY_ID = {}
for i, p in ipairs(M.LIST) do
	p.order = i
	M.BY_ID[p.id] = p
end

-- the swim drag a player with Child of the Deep gets (CharacterPlatformingComponent; the game's own 0.95 / 0.9 - "when
-- in water velocity *= swim_drag"): about twice the top speed in water. perks/custom_perks.lua adds a push on top.
M.AQUATIC_DRAG = { swim_drag = 0.975, swim_extra_horizontal_drag = 0.95 }
M.VANILLA_DRAG = { swim_drag = 0.95, swim_extra_horizontal_drag = 0.9 }

return M
