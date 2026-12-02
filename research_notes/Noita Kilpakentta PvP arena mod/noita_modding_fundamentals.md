# Noita Modding Fundamentals and Development Workflow/Tooling (Windows, as of late 2026)

_Method note: the local install (Steam, stable `master` branch, build stamped "Jan 25 2025") was inspected strictly read-only. Official text files were read directly. `data/data.wak` was parsed read-only by a script that wrote nothing to the install (cited as "data.wak: <inner path>"). `noita.exe`, `noita_dev.exe` and `lua51.dll` were string-scanned with grep (cited as "string scan"); nothing was executed. Local sources are file:/// links. Web sources were fetched on 2026-12-01._

## 1. Mod anatomy: mod.xml, compatibility.xml, settings.lua, translations, workshop.xml

### Takeaway
A mod is a folder `Noita\mods\<mod_id>\`. The folder name is the mod ID used in every path (`mods/<mod_id>/files/...`) and every setting key (`<mod_id>.<setting>`). The minimum is `mod.xml` plus `init.lua`. The optional parts are:
- `settings.lua`: the settings UI and their scopes.
- `compatibility.xml`: `version_built_with`, where the current API version is 12.
- `data/`: overrides that replace game files of the same path.
- `files/`: the mod's own assets.
- `workshop.xml` plus `workshop_preview_image.png`: needed for Steam upload.

Translation-only mods are a special mode, set with `is_translation="1"`.

### Cited Findings

#### Folder layout
- The shipped example mod contains `mod.xml`, `init.lua`, `settings.lua`, `compatibility.xml`, `data/` and `files/`. Inside `data/` is an empty marker file literally named `any files here will override the game's default files`. Inside `files/` is one named `use this for mod-specific files to avoid name conflicts between mods` — [mods/example (local)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/)
- Mods for manual install or development go in `Noita/mods/`, and Workshop mods live in `steamapps/workshop/content/881100/`. "The root folder name is not the mod's display name. It is the base path you reference throughout the code" — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics)
- The mod ID equals the folder name: `local mod_id = "example" -- This should match the name of your mod's folder.` — [mods/example/settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/settings.lua). `ModIsEnabled( mod_id:string ) -> bool [Returns true if a mod with the id 'mod_id' is currently active. For example mod_id = "nightmare". ]` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- This install ships these bundled mods: `example`, `daily_practice`, `nightmare`, `starting_loadouts` and `translation_fi`. A file `mods/PLACE_MODS_HERE` contains "Place mods here." — [mods folder (local)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/)

#### mod.xml (verbatim example and every attribute seen in official files)
- The example mod's `mod.xml` — [mods/example/mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/mod.xml):
```xml
<Mod
	name="Example mod"
	description="This is an example mod for Noita.\nHave fun modding!"
	request_no_api_restrictions="0" 
> 
</Mod>
```
- Attributes, their meaning and source:

| Attribute | Meaning (official wording where available) | Source |
|---|---|---|
| `name` | Name in the mod list | [example mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/mod.xml), [Modding: Mod.xml](https://noita.wiki.gg/wiki/Modding:_Mod.xml) |
| `description` | Hover text in the mod list. `\n` makes a newline | same |
| `request_no_api_restrictions` | "If a mod requires access to the full lua api e.g. os.* io.* it has to request acesss via 'request_no_api_restrictions="1"'. It is recommended that other options are explored first, as we may completely disable those APIs in the future. By default mods have access to the table, string, math and bit libraries and to the APIs exposed by the game." | [example mod.xml comment](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/mod.xml) |
| `is_game_mode` | "if 'is_game_mode="1"', the mod will be display in the new game menu as a game mode and activates when playing that game mode." | [mods/daily_practice/mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/daily_practice/mod.xml) |
| `ui_newgame_name`, `ui_newgame_description` | Game-mode menu text. Accepts `$` translation keys, e.g. `ui_newgame_name="$gamemode_nightmare"` | [mods/nightmare/mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/nightmare/mod.xml) |
| `ui_newgame_gfx_banner_bg`, `ui_newgame_gfx_banner_fg` | Banner background and foreground, e.g. `mods/nightmare/files/menu_banner_background.png`. The wiki gives the standard size as 64x36 px and says the full `mods/yourmod/` path is required | [nightmare mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/nightmare/mod.xml), [Modding: Mod.xml](https://noita.wiki.gg/wiki/Modding:_Mod.xml) |
| `game_mode_supports_save_slots` | "April 1 2021 - a mod declared as game mode (is_game_mode="1") can enable support for multiple save slots via game_mode_supports_save_slots="1"" | [example mod.xml comment](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/mod.xml), [_release_notes.txt (Apr 2 2021)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt) |
| `is_translation` | "'is_translation="1"' turns of normal mod functionality, but makes the mod display under Language in the Options menu." | [mods/translation_fi/mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/translation_fi/mod.xml) |
| `translation_xml_path`, `translation_csv_path` | e.g. `mods/translation_fi/translation.xml` and `mods/translation_fi/translation.csv` | same |

- A community unsafe mod in the local install sets `request_no_api_restrictions="1"`, `is_game_mode="0"`, `translation_xml_path=""` and `translation_csv_path=""`. This shows that empty or zero values are accepted — [mods/quant.ew/mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/mod.xml)
- The wiki says `request_no_api_restrictions` "Applies only to the init.lua context; LuaComponents and other contexts stay restricted." — [Modding: Mod.xml](https://noita.wiki.gg/wiki/Modding:_Mod.xml)

#### compatibility.xml
- The example uses `<Mod version_built_with="1" > </Mod>` — [mods/example/compatibility.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/compatibility.xml). A recent community mod uses `version_built_with="12"` — [mods/quant.ew/compatibility.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/compatibility.xml)
- The first line of the API docs is `Current modding API version: 12`, and the API has `ModGetAPIVersion() -> int` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- The engine's string table contains `compatibility.xml` and `version_built_with`, so the engine does parse this file — [noita.exe string scan](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/noita.exe)

#### settings.lua (mod settings API)
- Header comments in the example, verbatim — [mods/example/settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/settings.lua):
  - "This file can't access other files from this or other mods in all circumstances."
  - "Settings will be automatically saved."
  - "Settings don't have access unsafe lua APIs."
  - "Use ModSettingGet() in the game to query settings."
  - "ModSettingSetNextValue() will set the buffered value, that will later become visible via ModSettingGet(), unless the setting scope is MOD_SETTING_SCOPE_RUNTIME."
- The scope constants are defined in `data/scripts/lib/mod_settings.lua`, quoted verbatim below — [data.wak: data/scripts/lib/mod_settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak):
```lua
MOD_SETTING_SCOPE_NEW_GAME = 0			-- setting change (that is the value that's visible when calling ModSettingGet()) is applied after a new run is started
MOD_SETTING_SCOPE_RUNTIME_RESTART = 1	-- setting change is applied on next game exe restart
MOD_SETTING_SCOPE_RUNTIME = 2			-- setting change is applied immediately
MOD_SETTING_SCOPE_ONLY_SET_DEFAULT = 3	-- this tells us that no changes should be applied. shouldn't be used in mod setting definition.
```
- The same file builds setting keys as `mod_id .. "." .. setting.id` (`mod_setting_get_id`). `mod_settings_get_version(mod_id)` reads `ModSettingGet("<mod_id>._version")` — [data.wak: data/scripts/lib/mod_settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak)
- The API signatures, verbatim — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt):
  - `ModSettingGet( id:string ) -> bool|number|string|nil` ["'id' should normally be in the format 'mod_name.setting_id'. Cache the returned value in your lua context if possible."]
  - `ModSettingSet( id:string, value:bool|number|string )`
  - `ModSettingGetNextValue( id:string ) -> bool|number|string|nil` ["Returns the latest value set by the user, which might not be equal to the value that is used in the game (depending on the 'scope' value selected for the setting)."]
  - `ModSettingSetNextValue( id:string, value:bool|number|string, is_default:bool )`
  - `ModSettingRemove( id:string ) -> was_removed:bool`
  - `ModSettingGetCount() -> int`
  - `ModSettingGetAtIndex( index:int ) -> (name, value, value_next) | nil` (the index is 0-based)
- Three settings.lua entry points are required for settings to work and show up — [mods/example/settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/settings.lua):
  - `ModSettingsUpdate( init_scope )`: "your mod's settings don't work if you don't have a function like this". It is called:
    - when entering the mod settings menu (ONLY_SET_DEFAULT);
    - "before mod initialization when starting a new game" (NEW_GAME);
    - "when entering the game after a restart";
    - "at the end of an update when mod settings have been changed via ModSettingsSetNextValue() and the game is unpaused" (RUNTIME).
  - `ModSettingsGuiCount()`: returns the number of visible setting widgets and is called every frame in the menu.
  - `ModSettingsGui( gui, in_main_menu )`: draws the UI.
  - The comments in the example use slightly different names (`MOD_SETTINGS_SCOPE_ONLY_SET_DEFAULT`, `MOD_SETTING_SCOPE_RESTART`). The real constants are the ones quoted above.
- The setting-definition fields demonstrated in the example are:
  - `id`, `ui_name`, `ui_description`, `value_default`;
  - `values` (an enum given as `{ {"small","Small"}, ... }`);
  - `value_min`, `value_max`, `value_display_multiplier`, `value_display_formatting` (e.g. `" $0 HP"`);
  - `text_max_length`, `allowed_characters` (text box);
  - `scope`;
  - `change_fn(mod_id, gui, in_main_menu, setting, old_value, new_value)`;
  - `ui_fn(mod_id, gui, in_main_menu, im_id, setting)` for custom widgets;
  - `hidden`, `not_setting`;
  - groups via `category_id` + `settings`, with `foldable` and `_folded`;
  - `image_filename` with `ui_fn = mod_setting_image`, and `mod_setting_vertical_spacing`;
  - the global `mod_settings_version` ("can be used to migrate settings to new mod versions").

  Source: [mods/example/settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/settings.lua)
- Condensed skeleton, taken from the official example — [mods/example/settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/settings.lua):
```lua
dofile("data/scripts/lib/mod_settings.lua") -- see this file for documentation on some of the features.
local mod_id = "my_mod" -- must match the mod folder name
mod_settings_version = 1
mod_settings = {
  { id = "difficulty", ui_name = "Difficulty", ui_description = "Challenge amount.",
    value_default = "easy", values = { {"easy","Easy"}, {"normal","Normal"}, {"hard","Hard"} },
    scope = MOD_SETTING_SCOPE_RUNTIME },
  { id = "extra_health", ui_name = "Extra starting health", ui_description = "Extra HP",
    value_default = 4, value_min = 0, value_max = 10, value_display_multiplier = 25,
    value_display_formatting = " $0 HP", scope = MOD_SETTING_SCOPE_NEW_GAME },
}
function ModSettingsUpdate( init_scope )
  local old_version = mod_settings_get_version( mod_id )
  mod_settings_update( mod_id, mod_settings, init_scope )
end
function ModSettingsGuiCount() return mod_settings_gui_count( mod_id, mod_settings ) end
function ModSettingsGui( gui, in_main_menu ) mod_settings_gui( mod_id, mod_settings, gui, in_main_menu ) end
-- in init.lua / scripts:  local d = ModSettingGet("my_mod.difficulty")
```
- `OnModSettingsChanged()` "Will be called when the game is unpaused, if player changed any mod settings while the game was paused." — [data.wak: data/scripts/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak)
- Epilogue 2 (Apr 8 2024) fixed a bug: "ModSettingGetNextValue returned setting key if no next value is set for the setting (now returns nil)" — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt)
- The save folder contains `save00/mod_settings.bin` next to `mod_config.xml` — [local save00 listing](file:///C:/Users/samsu/AppData/LocalLow/Nolla_Games_Noita/save00/)

#### Translations
- Translation-only mods: the shipped `translation_fi` README says:
  - The `<Language key=...>` must be "a unique value, not matching any of the column names in data/translations/common.csv".
  - Configure `ui_action_info_offset2`, `ui_wand_info_offset1` and `ui_wand_info_offset2`.
  - See `jp.xml`, `ko.xml` and `zh-cn.xml` for CJK fonts.
  - "new and updated text strings will be added to the bottom of data/translations/common.csv, and marked with the date".
  - "The standard mod functionality is not available in translation mods."

  Source: [mods/translation_fi/README.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/translation_fi/README.txt)
- Example `translation.xml`: `<Language key="fi-es" name="Finnish" font_default="data/fonts/font_pixel.xml" ... fonts_utf8="1" fonts_pixel_font="1" ui_action_info_offset2="10" ui_wand_info_offset1="10" ui_wand_info_offset2="20">` — [mods/translation_fi/translation.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/translation_fi/translation.xml)
- The base CSV ships loose (not in data.wak) as `Noita\data\translations\common.csv` (about 1.5 MB). Its header row is `,en,ru,pt-br,es-es,de,fr-fr,it,pl,zh-cn,jp,ko,,NOTES – use \n for newline,max length` — [data/translations/common.csv](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/translations/common.csv)
- A normal (non-translation) mod adds strings by appending its own CSV rows to `common.csv` during init. Pattern from the locally installed Entangled Worlds mod — [mods/quant.ew/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua):
```lua
local loc_content = ModTextFileGetContent("data/translations/common.csv")
local append_content = ModTextFileGetContent("mods/quant.ew/translations.csv") -- same header row; header dropped via clear_count
if not loc_content:match("\n$") then loc_content = loc_content .. "\n" end
ModTextFileSetContent("data/translations/common.csv", loc_content .. new_append_content .. "\n")
```
- Strings are referenced with `$` keys: `ui_newgame_name="$gamemode_daily_practice_run"` ([daily_practice/mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/daily_practice/mod.xml)) and `GameTextGet( value and "$option_on" or "$option_off" )` ([example settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/settings.lua)).
- Apr 15 2021: "Localization - loading translation files now reports errors" — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt)

#### workshop.xml and the preview image (details in Section 10)
- `workshop.xml` takes `name`, `description`, `tags`, `dont_upload_folders` and `dont_upload_files`. Separately, a `workshop_preview_image.png` with a 16:9 aspect ratio goes in the mod folder — [READ_ME_FIRST.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/READ_ME_FIRST.txt)

### Inferences
- New mods should use `<Mod version_built_with="12">` in `compatibility.xml`, matching "Current modding API version: 12". The example's value of "1" probably predates API versioning.
- Prefix everything global with the mod ID: setting IDs (done automatically by `mod_setting_get_id`), translation keys, entity and component tags, and `GlobalsSetValue` keys. Tags are global across all mods (see Section 3), and `common.csv` keys share one namespace.
- For a PvP/arena game mode, `is_game_mode="1"` with `ui_newgame_*` banners gives a dedicated New Game entry. `game_mode_supports_save_slots="1"` is optional.

### Gaps
- No official or wiki text explains what the engine does with `version_built_with`, such as warnings or compatibility shims. I found only evidence that the engine reads it.
- No documented `mod.xml` attribute declares dependencies or load order. "mod dependencies" exists only as a Workshop tag. Load order is the order of the in-game mod list (Section 11).

## 2. init.lua lifecycle callbacks

### Takeaway
The engine recognizes exactly 14 global callback names in a mod's `init.lua`:
- `OnModPreInit`, `OnModInit`, `OnModPostInit`
- `OnMagicNumbersAndWorldSeedInitialized`, `OnBiomeConfigLoaded`, `OnWorldInitialized`
- `OnPlayerSpawned(player_entity)`, `OnPlayerDied(player_entity)`
- `OnWorldPreUpdate`, `OnWorldPostUpdate`
- `OnPausedChanged(is_paused, is_inventory_pause)`, `OnModSettingsChanged`, `OnPausePreUpdate`
- `OnCountSecrets` (returns `total, found`)

Data-patching `Mod*` functions such as `ModLuaFileAppend`, `ModTextFileSetContent` and `ModMaterialsFileAdd` belong in top-level `init.lua` code or the `OnMod*Init` callbacks. `OnMagicNumbersAndWorldSeedInitialized` is the last point at which they're available.

### Cited Findings
- A string scan of both executables finds exactly these `On*` callback names, identical in `noita.exe` and `noita_dev.exe`: OnBiomeConfigLoaded, OnCountSecrets, OnMagicNumbersAndWorldSeedInitialized, OnModInit, OnModPostInit, OnModPreInit, OnModSettingsChanged, OnPausePreUpdate, OnPausedChanged, OnPlayerDied, OnPlayerSpawned, OnWorldInitialized, OnWorldPostUpdate, OnWorldPreUpdate — [noita.exe string scan](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/noita.exe), [noita_dev.exe string scan](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/noita_dev.exe)
- The callbacks are not listed in `lua_api_documentation.txt`. They are documented in the comments of the base game's own `data/scripts/init.lua` and the example mod's `init.lua`. Verbatim from data.wak — [data.wak: data/scripts/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak):
```lua
-- function OnPlayerSpawned( player_entity )
-- function OnPlayerDied( player_entity )
-- function OnMagicNumbersAndWorldSeedInitialized()
-- function OnBiomeConfigLoaded()
-- function OnWorldInitialized()
-- function OnWorldPreUpdate()
-- function OnWorldPostUpdate()
-- function OnPausedChanged( is_paused, is_inventory_pause )
-- function OnModSettingsChanged() -- Will be called when the game is unpaused, if player changed any mod settings while the game was paused.
-- function OnPausePreUpdate() -- Will be called when the game is paused, either by the pause menu or some inventory menus. Please be careful with this, as not everything will behave well when called while the game is paused.
```
- What each callback does and when it fires:

| Callback | When / notes (official wording in quotes) | Source |
|---|---|---|
| top-level `init.lua` code | "This code runs when all mods' filesystems are registered" | [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua) |
| `OnModPreInit()` | "First this is called for all mods" | same |
| `OnModInit()` | "After that this is called for all mods" | same |
| `OnModPostInit()` | "Then this is called for all mods" | same |
| `OnMagicNumbersAndWorldSeedInitialized()` | "this is the last point where the Mod* API is available. after this materials.xml will be loaded." The base game says "the last point where many Mod* lua API functions are available" | [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua), [data.wak: data/scripts/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak) |
| `OnBiomeConfigLoaded()` | The base game calls `init_biome_modifiers()` here. The wiki says it "runs when the biome config loads" | [data.wak: data/scripts/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak), [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics) |
| `OnWorldInitialized()` | "called once the game world is initialized. Doesn't ensure any world chunks actually exist. Use OnPlayerSpawned to ensure the chunks around player have been loaded or created." | [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua) |
| `OnPlayerSpawned( player_entity )` | "This runs when player entity has been created" | same |
| `OnPlayerDied( player_entity )` | The base game's own handler runs `GameDestroyInventoryItems( player_entity )` and then `GameTriggerGameOver()` | [data.wak: data/scripts/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak) |
| `OnWorldPreUpdate()` / `OnWorldPostUpdate()` | "called every time the game is about to start updating the world" / "has finished updating the world". The base game drives weather from PreUpdate | [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua), [data.wak: data/scripts/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak) |
| `OnPausedChanged( is_paused, is_inventory_pause )` | Runs on pause and unpause | [data.wak: data/scripts/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak) |
| `OnModSettingsChanged()` / `OnPausePreUpdate()` | See the quotes above | same |
| `OnCountSecrets()` | Added Mar 30 2021 ("Added OnCountSecrets hook (Accessible via init.lua)"). The base implementation returns `total,found` over orbs and progress flags | [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt), [data.wak: data/scripts/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak) |

- The wiki repeats the same list and says `OnModPreInit`, `OnModInit` and `OnModPostInit` are "called in order when loading a new game" — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics)
- Functions restricted to init time, verbatim from the API docs — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt):
  - `ModLuaFileAppend` and `ModLuaFileSetAppends`: "Available only in init.lua. Should not be called after OnMostPostInit(should be avoided after that because changes might not propagate, or could work in non-deterministic manner)." ("OnMostPostInit" is a typo for OnModPostInit.)
  - `ModTextFileSetContent`: the same restriction, plus "ModTextFileWhoSetContent might also return incorrect values if this is used after OnMostPostInit."
  - `ModImageMakeEditable`: "Available only in init.lua during mod init."
  - `ModMagicNumbersFileAdd`, `ModMaterialsFileAdd`, `ModRegisterAudioEventMappings` and `ModRegisterMusicBank`: "Available only during mod initialization in init.lua."
  - `ModDevGenerateSpriteUVsForDirectory`: "Available only during mod initialization in init.lua via noita_dev.exe".
- Explicitly "available everywhere": `ModLuaFileGetAppends`, `ModTextFileGetContent`, `ModTextFileWhoSetContent`, `ModImageIdFromFilename`, `ModImageGetPixel`, `ModImageSetPixel`, `ModImageWhoSetContent` and `ModImageDoesExist` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- Official guard idiom for init-only functions: `if ModImageMakeEditable ~= nil then -- needed to avoid error if this file is hotloaded after init` — [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua)
- `GetUpdatedEntityID()` returns the entity the script runs on via a LuaComponent and "doesn't work in init.lua". The wiki shows a run-once-per-new-game pattern using `GlobalsGetValue(LOAD_KEY, "0")` and `GlobalsSetValue(LOAD_KEY, "1")` in `OnPlayerSpawned`, so code doesn't run again on save loads — [Modding: Lua Scripting](https://noita.wiki.gg/wiki/Modding:_Lua_Scripting)
- `OnProjectileFired` and `OnProjectileFiredPost` are not engine callbacks; they are absent from `noita.exe`. They come from NoitaPatcher's DLL, enabled via `np.InstallShootProjectileFiredCallbacks()` — [noitapatcher.dll string scan / mods/quant.ew/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua)
- "Noita runs lua scripts inside multiple lua contexts" — [lua_debugging.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_debugging.txt)

### Inferences
- The likely startup order is:
  1. top-level `init.lua` for each mod;
  2. `OnModPreInit` for all mods, then `OnModInit` for all, then `OnModPostInit` for all;
  3. `OnMagicNumbersAndWorldSeedInitialized`;
  4. materials load;
  5. `OnBiomeConfigLoaded`;
  6. `OnWorldInitialized`;
  7. `OnPlayerSpawned`;
  8. every frame: `OnWorldPreUpdate` and `OnWorldPostUpdate`.

  Steps 1–4 are stated in the docs. The exact order of 5–7 comes from the descriptions, not from an explicit statement.
- PvP-relevant: the base game's `OnPlayerDied` immediately destroys the inventory and triggers game over. An arena mod that wants rounds and respawns will probably need to stop the player reaching death, for example by intercepting damage or HP or by polymorph-style tricks. It can't rely on reacting in `OnPlayerDied`. This is untested.
- Put heavy per-frame logic in `OnWorldPreUpdate` or `OnWorldPostUpdate` sparingly, and prefer entity-attached LuaComponents for per-entity behaviour (Section 3).

### Gaps
- I found no official statement of the exact order of `OnBiomeConfigLoaded`, `OnWorldInitialized` and `OnPlayerSpawned`, or of whether `OnPlayerSpawned` fires again after polymorph or respawn.
- I found no official statement on whether all mods' `init.lua` files share one Lua state or each get their own.

## 3. Overriding and extending game data (virtual filesystem, append APIs, materials, magic numbers, audio, images, dofile)

### Takeaway
The game reads data through a virtual filesystem in which a mod's `mods/<id>/data/...` file transparently replaces `data/...`. Use that only for whole-asset replacement. To stay compatible with other mods:
- Append to Lua with `ModLuaFileAppend`.
- Patch text files in memory with `ModTextFileGetContent`/`ModTextFileSetContent`; each call sees the content as already modified by earlier mods.
- Add materials and magic numbers with `ModMaterialsFileAdd` and `ModMagicNumbersFileAdd`.
- Register FMOD banks.
- Edit images in memory with `ModImage*`.

All of these are init-time only.

### Cited Findings
- The virtual filesystem equivalence: `"mods/mod/data/file.xml" and "data/file.xml" point to the same file` (in `ModTextFileGetContent` and `ModTextFileSetContent`); `ModTextFileGetContent( filename ) -> string [Returns the current (modded or not) content of the data file 'filename'. Allows access only to data files and files from enabled mods.]` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- The wiki's rules for `data/` versus `files/` — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics):
  - Use `data/` "ONLY" for new enemies or sprite replacement, because direct overrides prevent other mods from editing the same file.
  - `files/` is the right choice in almost all cases.
  - Paths under `data/` are written partially (`"data/scripts/lib/utilities.lua"`). Everything else needs the full mod path (`"mods/myAwesomeMod/files/..."`). The same rule applies inside XML.
  - "To modify base-game Lua, append via the Lua API. To modify base-game XML, use nxml."
- `ModLuaFileAppend( to_filename, from_filename )`: "Basically calls dofile(from_filename) at the end of 'to_filename'." Related functions: `ModLuaFileGetAppends( filename ) -> {string}` (everywhere) and `ModLuaFileSetAppends( filename, {string} )` (init only) — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt). "Appended code runs in the player's mod load order." — [Modding: Lua Scripting](https://noita.wiki.gg/wiki/Modding:_Lua_Scripting)
- The official example of adding a spell. `init.lua` contains `ModLuaFileAppend( "data/scripts/gun/gun_actions.lua", "mods/example/files/actions.lua" )`, and the appended file does `table.insert( actions, { id = "SEA_OF_SWAMP", name = ..., description = ..., sprite = "mods/example/files/actions/sea_swamp.png", type = ACTION_TYPE_MATERIAL, spawn_level = "0,4,5,6", spawn_probability = "1,1,1,1", price = 350, mana = 140, max_uses = 3, action = function() add_projectile("mods/example/files/actions/sea_swamp.xml"); c.fire_rate_wait = c.fire_rate_wait + 15 end } )` — [mods/example/files/actions.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/files/actions.lua)
- The official example of in-memory text patching — [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua):
```lua
local coal_xml = ModTextFileGetContent( "data/biome/coalmine.xml" )
coal_xml = coal_xml:gsub([[audio_music_2="coalmine"]], [[audio_music_2="thebiome"]] )
ModTextFileSetContent( "data/biome/coalmine.xml", coal_xml )
```
- `ModTextFileWhoSetContent( filename ) -> string`: "Returns the id of the last mod that called ModTextFileSetContent with 'filename', or ''." Epilogue 2 "exposed ModTextFileGetContent and ModTextFileWhoSetContent to all lua scripts" and "Added 'json' to accepted file types of ModTextFileGet/SetContent and workshop uploader" — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt), [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt)
- Materials:
  - `ModMaterialsFileAdd( "mods/example/files/materials_rainbow.xml" ) -- Adds a new 'rainbow' material`. The file is a `<Materials><CellData name="rainbow" ui_name="rainbow" tags="[liquid],[water],[magic_liquid],[impure]" cell_type="liquid" wang_color="80ff024e" ...><Graphics texture_file="mods/example/files/materials_gfx/rainbow.png" color="88E8BD5C"/>...</CellData></Materials>` — [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua), [materials_rainbow.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/files/materials_rainbow.xml)
  - `ModMaterialFilesGet() -> {string}` lists the material source files (added in Epilogue 2) — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- Magic numbers: `ModMagicNumbersFileAdd( "mods/example/files/magic_numbers.xml" ) -- Will override some magic numbers`. Example file: `<MagicNumbers VIRTUAL_RESOLUTION_X="427" VIRTUAL_RESOLUTION_Y="242" ></MagicNumbers>` — [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua), [example magic_numbers.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/files/magic_numbers.xml). The base defaults live in `data/magic_numbers.xml` (7,990 bytes in data.wak), for example `BIOME_MAP="data/scripts/biome_map.lua"` — [data.wak: data/magic_numbers.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak)
- Audio:
  - "ModRegisterAudioEventMappings( "mods/example/files/audio_events.txt" ) -- Use this to register custom fmod events. Event mapping files can be generated via File -> Export GUIDs in FMOD Studio."
  - "ModRegisterMusicBank( "mods/example/files/music.bank" ) -- ... ModRegisterAudioEventMappings also needs to be called to make the game recognize the events."
  - An entity plays mod audio with `<AudioComponent file="mods/example/files/my_mod_audio.bank" event_root="snd_mod" .../>`.

  Sources: [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua), [sea_swamp.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/files/actions/sea_swamp.xml). The FMOD Studio project ships in `tools_modding/noita-fmod-project/`, and "Noita uses FMOD 2.01.05." — [noita-fmod-project/READ_ME_FIRST.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/noita-fmod-project/READ_ME_FIRST.txt)
- Sprite UV maps: `ModDevGenerateSpriteUVsForDirectory( directory_path:string, override_existing:bool = false )`. "Please supply a path starting with "mods/YOUR_MOD_HERE/" or "data/"... UV maps are generated when you start or continue a game with your mod enabled. Available only during mod initialization in init.lua via noita_dev.exe" — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- The image API (all added in Epilogue 2) — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt), [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt):
  - `ModImageMakeEditable( filename, width, height ) -> id,w,h` (init only).
    - If the file doesn't exist, it creates an in-memory image of the given size and adds it to the VFS.
    - It returns 0 when called after init with a filename it wasn't used on during init.
    - "R and B channels are sometimes swapped".
    - Images the game already loaded "probably" won't change.
    - Edits "need to be done again on each game restart/new game".
  - `ModImageIdFromFilename( filename ) -> id,w,h`
  - `ModImageGetPixel( id, x, y ) -> uint` (ABGR, 0-based)
  - `ModImageSetPixel( id, x, y, color:uint )`
  - `ModImageWhoSetContent( filename ) -> string`
  - `ModImageDoesExist( filename ) -> bool`
- The official recolor example loops `ModImageGetPixel`, then `color_abgr_split`, halves R and B, then `color_abgr_merge`, then `ModImageSetPixel` over `data/enemies_gfx/player.png` and the player arm sprites — [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua)
- `dofile` and `dofile_once`, verbatim — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt):
  - `dofile( filename:string ) -> (nil|script_return_type)|(nil,error_string) [Returns the script's return value, if any. Returns nil,error_string if the script had errors.]`
  - `dofile_once( filename ) ... [Runs the script only once per lua context ... For performance reasons it is recommended scripts use dofile_once(), unless the standard dofile behaviour is required.]`
  - The wiki adds that `dofile_once("mods/MODNAME/files/somefile.lua")` replaces `require` in sandboxed mods — [Modding: Lua Scripting](https://noita.wiki.gg/wiki/Modding:_Lua_Scripting)
- Entity XML inheritance:
  - Inheritance uses `<Base file="...">`, and overriding a component requires the base entity to define it. Tags live in `tags` and component tags in `_tags`, and "Custom tags are global across all mods" — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics)
  - Epilogue 2 added "_remove_from_base (on Base components) to exclude components from base entities" — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt)
- The biome map: "Default biome map loads via 'data/scripts/biome_map.lua' (makes biome map multi-mod editing less of a hassle)". `BiomeMapSetSize`, `BiomeMapSetPixel`, `BiomeMapLoadImage` and similar are available "if BIOME_MAP in magic_numbers.xml points to a lua file, in the context of that file." — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt), [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- The official potion append replaces the whole tables (`materials_standard = { {material="lava", cost=300} }`, and likewise `materials_magic`) via `ModLuaFileAppend( "data/scripts/items/potion.lua", "mods/example/files/potion_appends.lua" )` — [potion_appends.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/files/potion_appends.lua)
- The key lists to append to, per the wiki: `data/materials.xml`, `data/scripts/perks/perk_list.lua`, `data/scripts/items/potion.lua`, `data/scripts/gun/gun_actions.lua` and `data/scripts/status_effects/status_list.lua` — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics)
- Library helpers for compatibility, from the wiki's useful-tools list — [Modding: Useful Tools](https://noita.wiki.gg/wiki/Modding:_Useful_Tools):
  - LuaNXML (github.com/NathanSnail/luanxml) parses and edits XML from Lua.
  - Starting Potion Lib (FatalUserK) reduces conflicts in `potion_starting.lua`.
  - StringStore (zatherz) stores structured data via the Globals API.
- Entity-tag limits:
  - The wiki cites community testing of "roughly 224 `tags` and 210 `_tags` before limits are hit" — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics).
  - This is superseded by the Jan 25 2025 patch: "EntityTags - increased the max entity tag count to 512 (from 256)" — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt), [itch.io devlog Jan 25 2025](https://nollagames.itch.io/noita/devlog/874512/bugfixes-jan-25-2025)
- An early-init trick seen in a community mod: settings.lua runs before init.lua, so `ModLuaFileAppend` can target the base `data/scripts/init.lua` from there. The comment reads "Early init stuff, called before main "mod" is loaded. Meaning we can append to data/scripts/init.lua" — [mods/quant.ew/settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/settings.lua)

### Inferences
- Best-practice hierarchy for compatibility:
  1. Add new files under `files/` and register or append them.
  2. Patch with gsub or LuaNXML through `ModTextFileGetContent`/`SetContent`. Because GetContent returns the already-modded content, changes chain across mods.
  3. Use whole-file `data/` overrides only for assets nobody else will edit.
- When you append to Lua lists (`actions`, `perk_list`), use `table.insert`. Never reassign the table the way the example potion append does, because reassignment wipes other mods' additions.
- Use `ModTextFileWhoSetContent` or `ModImageWhoSetContent` in a debug build to detect which mod last clobbered a file.

### Gaps
- I didn't verify how the VFS resolves two mods that both ship the same `data/` path; most likely the later mod in load order wins, but there's no official statement.
- Hooking `data/scripts/init.lua` from `settings.lua` is undocumented community behaviour and may be fragile.

## 4. Unpacking and browsing the game's data files

### Takeaway
`tools_modding\data_wak_unpack.bat` contains only `noita.exe -wizard_unpak`. It extracts `data\data.wak` into the user profile at `%USERPROFILE%\AppData\LocalLow\Nolla_Games_Noita\`, per the wiki. It does not extract into the install folder. Every archive path starts with `data/`, so the tree should land in `...\Nolla_Games_Noita\data\...`. Treat that tree as a read-only reference, and re-unpack after game updates.

### Cited Findings
- `data_wak_unpack.bat` contains exactly `noita.exe -wizard_unpak` — [data_wak_unpack.bat](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/data_wak_unpack.bat)
- Official steps: "1) Copy all files from Noita\tools_modding into the Noita root directory (contains Noita.exe) copy *.* .. 2) Run data_wak_unpack.bat 3) See Noita\mods\example, Noita\mods\nightmare or Noita\mods\starting_loadouts for example mods 4) Find basic documentation under Noita\tools_modding" — [READ_ME_FIRST.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/READ_ME_FIRST.txt)
- Output location: "Open the extracted data in `%UserProfile%/AppData/LocalLow/Nolla_Games_Noita`", with "Hidden items" enabled in Explorer if needed. On Linux/Proton, set the Steam launch option `-wizard_unpak`, start once, and the data lands in `.steam/steam/steamapps/compatdata/881100/pfx/drive_c/users/steamuser/AppData/LocalLow/Nolla_Games_Noita/` — [Modding Development](https://noita.wiki.gg/wiki/Modding_Development)
- The local machine has not been unpacked yet: `%USERPROFILE%\AppData\LocalLow\Nolla_Games_Noita\data` doesn't exist. The folder holds only `save00`–`save06`, `save_rec` and `save_shared` — [local LocalLow listing](file:///C:/Users/samsu/AppData/LocalLow/Nolla_Games_Noita/)
- The archive facts: `Noita\data\data.wak` is 42,467,033 bytes and contains 14,745 files. A read-only parse shows an uncompressed archive with:
  - a 16-byte header: u32 0, u32 file count, u32 TOC-end offset, u32 0;
  - per-file entries: u32 offset, u32 size, u32 name length, then the UTF-8 path.

  The game folder also ships loose `data/audio`, `data/fonts`, `data/schemas`, `data/translations` and `data/video` beside the .wak — [data.wak (local, parsed read-only)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak)
- `-wizard_unpak` "Extracts game files from data.wak, which is useful for mod making." A `-wizard_pak` option also exists but is undocumented — [Launch Options](https://noita.wiki.gg/wiki/Launch_Options)
- Community tools:
  - WPAK (github.com/zatherz/wpak) "can extract as well as repack" data.wak and has the command `wpak.lua list data.wak` — [search result: zatherz/wpak](https://github.com/zatherz/wpak)
  - noita_unicorn (SaphireLattice) is "A util to mess with PRNG of Noita and unpack the data.wak" — [search result](https://github-redirect.dependabot.com/SaphireLattice/noita_unicorn)
  - The format is reverse-engineered in the noitadocs wiki — [Reversing data.wak](https://github.com/noita-player/noitadocs/wiki/Reversing-data.wak) (page not fetched).

### Inferences
- With a read-only install, you can skip the "copy tools_modding into root" step. Run the bat's one command from the game folder instead (`cd /d "C:\Program Files (x86)\Steam\steamapps\common\Noita"` then `noita.exe -wizard_unpak`), or add `-wizard_unpak` once as a Steam launch option as in the Linux instructions. The copy step exists only because the .bat files use relative paths.
- Point the editor workspace, grep or ripgrep, and LuaLS `workspace.library` at the unpacked `...\Nolla_Games_Noita\data` to resolve `data/scripts/lib/utilities.lua`, `gun_actions.lua` and so on.
- The ~42 MB / ~14.7k-file archive suggests unpacking is quick (seconds to a minute), but this was not measured.

### Gaps
- I found no source for how long `-wizard_unpak` takes, or what its window shows on Windows.
- I found no authoritative source on whether loose files placed in `Noita\data\` (next to data.wak) are read by `noita_dev.exe` or `noita.exe` in preference to data.wak. The current wiki pages are silent. Don't copy unpacked data into the install, both because of that uncertainty and because of the read-only constraint.

## 5. noita_dev.exe (the dev build)

### Takeaway
`noita_dev.exe` now ships in the game root next to `noita.exe`. It adds:
- a developer console showing `print()` output and Lua/XML errors;
- debug keys (F1 key map, F5 debug mode, F7 menus, entity inspector, profiler, Alt+C restart, and more);
- dev-only APIs (`EntitySave`, `ModDevGenerateSpriteUVsForDirectory`);
- `-debug_lua` for the Decoda debugger;
- the Steam Workshop uploader (`-workshop_upload`);
- partial, unreliable hot-loading.

It runs slower than `noita.exe`. No documented CLI switch enables a specific regular mod; use the in-game Mods menu, which is persisted in `save00\mod_config.xml`.

### Cited Findings
- Both executables are in the install root: `noita.exe` is 15,460,864 bytes and `noita_dev.exe` is 17,007,104 bytes — [install root listing](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/). The wiki contradicts this: it says the dev exe is "located in `tools_modding/`" but "can only be started from the root folder" — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics). That text appears outdated for the current build.
- The wiki on the dev build — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics):
  - It starts with a development console, "the best way to find Lua/XML errors as they happen".
  - `F1` shows keybinds and `F5` enables most debugging features.
  - `print()` output appears only in the dev build, while `GamePrint()` works in both and renders in the lower-left corner.
  - It "is known to decrease performance".
  - The game "is supposed to detect" mod file changes and hard-restart, but this "is known to not work too reliably", so expect to fully exit and relaunch frequently.
- The debug key map, abridged from the shipped file — [data.wak: data/debug_keys.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak):
  - Top level:
    - `F1` Show/Hide debug key map
    - `F2,F3,F4` Screenshot / select area for gif / record gif
    - `F5` Toggle debug mode
    - `F5 + SHIFT` Opens debug_menu.lua
    - `F7 (+SHIFT/CTRL)` Open various debug menus
    - `F8` Toggle shaders
    - `F9` Toggle Log levels
    - `SHIFT + F9` Clears the debug log
  - DEBUG MODE:
    - `I + Click` Open hovered entity in the inspector
    - `CTRL + O` Load an entity
    - `CTRL + S` Save the inspected entity into a file
    - `CTRL + U` Pause/unpause the simulation
    - `CTRL+TAB` Material Menu
    - `CTRL+LMOUSE` Debug draw material
    - `RETURN` Spawn/despawn player
    - `L` Open world state entity
    - `CTRL + P` Profiler
    - `CTRL + ALT + P` Frame Viewer
  - Extra keys:
    - `F12` Trailer recording mode
    - `CTRL + R` Reloads the Pixel Scenes
    - `CTRL + C` Take control of the selected entity
    - `ALT + C` Restarts the game
    - `ALT + 0-9` Changes language
- Hot-loading evidence:
  - `noita_dev.exe` contains the strings " Hot Reload", "hotload", "hotloader" and "Text_UpdateHotload", which are absent from `noita.exe`. Both share `AVImageHotLoader` and `DEBUG_HOTLOAD_MATERIAL_EDGES` — [noita_dev.exe string scan](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/noita_dev.exe)
  - The example init.lua guards against being "hotloaded after init" — [example init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua)
  - Epilogue 2 fixed "EntitySerializer couldn't always update entities on hot load changes" — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt)
- Dev-only APIs: `EntitySave( entity_id, filename ) [Note: works only in dev builds.]`, `DebugGetIsDevBuild() -> bool`, and `ModDevGenerateSpriteUVsForDirectory` ("via noita_dev.exe") — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- `-debug_lua` "Enables debugging hooks. Only works with noita_dev.exe" and enables Lua sandbox escape exploits — [Launch Options](https://noita.wiki.gg/wiki/Launch_Options), [lua_debugging.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_debugging.txt)
- The Workshop upload runs through the dev exe: `workshop_upload.bat` contains `noita_dev.exe -workshop_upload` followed by `pause` — [workshop_upload.bat](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/workshop_upload.bat)
- Command-line flags present in both executables' string tables:
  - `-wizard_unpak`, `-wizard_pak`
  - `-workshop_upload`, `-workshop_upload_change_notes`, `-show_workshop_legal_agreement`
  - `-debug`, `-debug_lua`
  - `-enable_unsafe_paths`, `-enable_recording_stuff`
  - `-gamemode`, `-gamemode_mod_name`, `-gamemode_mod_workshop_item_id`, `-save_slot`, `-daily_run`
  - `-magic_numbers`, `-no_logo_splashes`, `-single_threaded_loading`
  - `-clean_save`, `-clean_config`, `-clean_stats`, `-clean_everything`
  - `-fullscreen`, `-windowed`
  - `-always_store_userdata_in_appdata`, `-always_store_userdata_in_workdir`
  - `-load_test_save`, `-fix_stats`, `-splice_pixel_scene`, `-no_extra_config`
  - `-build_schemas_n_exit`, `-build_lua_api_documentation_n_exit`, `-write_documentation_n_exit`

  Source: [noita.exe string scan](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/noita.exe)
- What the wiki says about these flags — [Launch Options](https://noita.wiki.gg/wiki/Launch_Options):
  - `-gamemode` "Starts the game in a gamemode given as a 0-indexed integer, where 0 is Default".
  - `-no_logo_splashes` skips the logo screens.
  - `-magic_numbers <path>` "Loads Magic Numbers from the given path" (with `_DEBUG_DONT_SAVE_MAGIC_NUMBERS=1` to avoid overwriting the file), and it "does not count as playing modded, so achievements remain enabled".
  - `-gamemode_mod_name` is listed without a description.
  - The wiki names the other one `-gamemode_mod_workshop_id`, but the binary string is `-gamemode_mod_workshop_item_id`.
- Enabling mods: there's an in-game Mods menu, and the toggle that permits unsafe mods is "located to the right of the mods list" — [Mod:Component Explorer](https://noita.wiki.gg/wiki/Mod:Component_Explorer). The state is stored as `<Mods><Mod enabled="0" name="example" settings_fold_open="0" workshop_item_id="0" ></Mod>...</Mods>` in `save00\mod_config.xml` — [local mod_config.xml](file:///C:/Users/samsu/AppData/LocalLow/Nolla_Games_Noita/save00/mod_config.xml)
- The release notes mention a restart prompt: "Possible fix for "Game will restart due to mod changes" without changes" — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt)

### Inferences
- Fast iteration loop for Lua changes:
  1. Edit the files.
  2. Start a New Game from the pause menu, or press `ALT + C` in the dev build. Mod `init.lua` and settings re-run when a run starts.
  3. Fully restart the exe after changing `mod.xml`, the enabled-mods list or `RUNTIME_RESTART` settings.
- To pre-enable a mod for automated launches, edit `save00\mod_config.xml` (`enabled="1"`; list order is load order) while the game is closed. This format was observed locally, but this use of it is unverified.
- `-gamemode_mod_name <folder>` probably launches straight into a game-mode mod, which would be useful for an arena game mode. This is untested.
- Guard dev-only code with `if DebugGetIsDevBuild() then ... end`.

### Gaps
- I found no official list of which file types hot-reload in `noita_dev.exe`, such as entity XML, Lua or translations.
- `-debug` and `-gamemode_mod_name` have no documented semantics.
- I found no documented CLI flag that enables an arbitrary non-game-mode mod.

## 6. Logging and debugging (logger.txt, print/GamePrint, Decoda, luacheck)

### Takeaway
Use these tools for logging and debugging:
- **Logging:** `print()` goes to the dev console and log, `GamePrint`/`GamePrintImportant` go on screen, and `logger.txt` sits in the game root.
- **Breakpoints:** `noita_dev.exe -debug_lua` with the Decoda IDE is the only official debugger setup.
- **Static checks:** `luacheck_all.bat` with the shipped `luacheck_config.lua`, whose `read_globals` cover the whole API.
- **In game:** Component Explorer, with UnsafeExplorer for its logger window.

I found no Noita-specific VS Code step debugger.

### Cited Findings
- The full text of `lua_debugging.txt`, condensed but complete — [lua_debugging.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_debugging.txt):
  - "Please note that running the game with the -debug_lua parameter enables some lua sandbox escape exploits, so you shouldn't do that when any untrusted mods are enabled."
  - Steps:
    1. Install Decoda IDE (https://unknownworlds.com/decoda/download/).
    2. Start it.
    3. Project → Settings.
    4. Set "Command" to noita_dev.exe.
    5. Set "Command arguments" to `-debug_lua`.
    6. Set "Working directory" to the noita_dev.exe folder.
    7. Debug → Start debugging (F5).
    8. F9 toggles breakpoints.
  - Tips: drag a Lua file into Project Explorer to set breakpoints before it loads; "Adding _G to the Watch window allows you to watch the entire state of a lua context"; "Noita runs lua scripts inside multiple lua contexts."
  - luacheck: get `luacheck.exe` (precompiled 64-bit: https://github.com/mpeterv/luacheck/releases/download/0.23.0/luacheck.exe), put it in `Noita/tools_modding`, set that as the working directory, and run `luacheck_all`.
- `luacheck_all.bat`, verbatim — [luacheck_all.bat](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/luacheck_all.bat):
```bat
pushd ..
tools_modding\luacheck . --exclude-files **/_legacy/*.lua **/_legacy/lua_tests/*.lua --config tools_modding/luacheck_config.lua -quiet --allow-defined --no-max-line-length --ignore 131 211 212 213 311 542 611 612 614 --globals print_error dofile_once async wait GameRegisterStatusEffect Reflection_RegisterProjectile RegisterPerk RegisterGun BIOME_NAME
popd
```
- `luacheck_config.lua` is a `read_globals = { "EntityLoad", "EntityLoadEndGameItem", ... }` list naming every engine API function (10 KB) — [luacheck_config.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/luacheck_config.lua)
- Output functions — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt):
  - `GamePrint( log_line:string )`
  - `GamePrintImportant( title:string, description:string = "", ui_custom_decoration_file:string = "" )`
  - `DEBUG_MARK( x, y, message = "", color_r = 1, color_g = 0, color_b = 0 )`
  - `DEBUG_GetMouseWorld() -> x,y`
- `logger.txt` is written to the install root even by the release exe. The local file shows a header `Noita (Jan 25 2025) - 20261124-220418` followed by engine error lines — [logger.txt (local)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/logger.txt). The wiki says logging to file needs specific magic numbers or a helper mod (https://modworkshop.net/mod/25910), and that logs go to `Noita/logger.txt` — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics). Another helper, the "Enable Logger" Workshop mod (id 2124936579), is listed without a description — [Modding: Useful Tools](https://noita.wiki.gg/wiki/Modding:_Useful_Tools)
- Logging and Lua-debug magic-number names in the exe:
  - `DEBUG_LOG_LEVEL`, `DEBUG_LOG_STD_COUT`, `DEBUG_LOG_INSTANT_FLUSH`, `DEBUG_LOG_NEVER_VISIBLE`, `DEBUG_LOG_SOLID_BACKGROUND`, `DEBUG_LOG_TODO_ERRORS`
  - `DEBUG_LUA`, `DEBUG_LUA_DONT_REPEAT_ERRORS`, `DEBUG_LUA_REPORT_PRINT_FILES`, `DEBUG_LUA_REPORT_SLOW_SCRIPTS`, `DEBUG_LUA_LOG_BIOME_SPAWN_SCRIPTS`, `DEBUG_LUA_REPORT_BIOME_SPAWN_ERRORS`
  - `DEBUG_KEYS_ENABLED`, `_DEBUG_DONT_SAVE_MAGIC_NUMBERS`

  Source: [noita.exe string scan](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/noita.exe). `data/magic_numbers.xml` sets `DEBUG_LOG_INSTANT_FLUSH="0"`, and `data/magic_numbers_disable_debug.xml` sets `DEBUG_KEYS_ENABLED="0"`, `DEBUG_LOG_STD_COUT="0"`, `DEBUG_LOG_TODO_ERRORS="0"`, `DEBUG_SCREENSHOTTER_ENABLED="0"`, `DEBUG_EXTRA_SCREENSHOT_KEYS_ENABLED="0"`, `DEBUG_LUA_REPORT_BIOME_SPAWN_ERRORS="0"` — [data.wak](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak)
- Debugging changes in the changelog — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt):
  - Epilogue 2 added "lua error stack traces" and "DEBUG_LUA_DONT_REPEAT_ERRORS magic number to log recurring, consecutive errors only once (defaults to 1)".
  - Mar 2021 added "DEBUG_LUA_REPORT_PRINT_FILES for tracking down lua log spam" and "Profiler displays LuaComponent 'script_source_file' names".
  - Mar 11 2023 added "F9 - now allows for not displaying the debug log" and "SHIFT + F9 - now clears the debug log".
- Component Explorer, by dextercd — [Mod:Component Explorer](https://noita.wiki.gg/wiki/Mod:Component_Explorer):
  - It provides an entity and component viewer, a Lua console, a logger.txt window and overlay, and Magic Numbers and Debug editors (Steam only).
  - Keys: CTRL+SHIFT+E entity picker, CTRL+SHIFT+K entity list, CTRL+SHIFT+L Lua console, CTRL+SHIFT+U logger window, CTRL+SHIFT+O logger overlay.
  - The optional UnsafeExplorer unlocks the logger window and overlay plus user scripts.
- Searches for EmmyLua, LuaPanda or mobdebug setups for Noita found no Noita-specific guide; the only Noita-specific result was the Decoda method — [search summary sources: Comp Explorer wiki](https://noita.wiki.gg/wiki/Comp_Explorer), [Useful Tools](https://noita.wiki.gg/wiki/Modding:_Useful_Tools)

### Inferences
- Practical logging recipe:
  - Run `noita_dev.exe` and use `print()` for the console.
  - Use `GamePrint` for on-screen checks in either build.
  - Add `DEBUG_LUA_REPORT_PRINT_FILES` through `ModMagicNumbersFileAdd` when you need to find spammy prints.
  - Keep Component Explorer's Lua console open to poke entities live.
- To lint only your mod, from the Noita root: `tools_modding\luacheck mods\my_mod --config tools_modding/luacheck_config.lua --allow-defined --no-max-line-length --ignore 131 211 212 213 311 542 611 612 614 --globals dofile_once`. This is adapted from `luacheck_all.bat`. Putting luacheck.exe elsewhere and pointing `--config` at the shipped config avoids writing into the install.
- An unsafe mod can extend `package.cpath` and `require` native DLLs (Section 9), so attaching a socket-based debugger such as mobdebug or EmmyLua is plausible. It's unverified, and it can't ship through the Workshop.

### Gaps
- The exact magic-number values that make `noita.exe` write `print()` output to `logger.txt` aren't documented on the pages I read. The Steam page for "Enable Logger" returned HTTP 429.
- I found no maintained Noita-specific VS Code debug adapter.

## 7. Community dev tools, editor and type-annotation setup, and API documentation sites

### Takeaway
The core community stack in 2026 is:
- **In game:** Component Explorer plus Noita Dear ImGui (dextercd); NoitaPatcher for engine hooks in unsafe mods; CheatGUI, Spell Lab Shugged and Conjurer Reborn for testing.
- **Editor:** VS Code with `sumneko.lua` (LuaLS), plus evaisa's "Noita Lua API" extension or NathanSnail's `AutoLuaAPI/out.lua` annotations, and the noita_xml_dtd XSD with `redhat.vscode-xml` for XML.
- **Reference:** the noita.wiki.gg Modding pages.

### Cited Findings
- Editor and LSP projects listed by the wiki — [Modding](https://noita.wiki.gg/wiki/Modding), [Modding Development](https://noita.wiki.gg/wiki/Modding_Development):
  - "Noita API" VS Code extension: `evaisa.vscode-noita-api` (https://marketplace.visualstudio.com/items?itemName=evaisa.vscode-noita-api)
  - "Noita File Autocomplete": `Nathansnail.noita-file-autocomplete`
  - "Noita API def" (alternative to evaisa's, "with type safety"): https://github.com/NathanSnail/AutoLuaAPI/blob/master/out.lua
  - "Noita XML def" (XSD schema for most Noita XML files): https://github.com/NathanSnail/noita_xml_dtd
  - "Noita Type Stubs" (for some files in `/data/`): https://github.com/NathanSnail/noita_stubs
  - Required language support: Lua (VSCode, `sumneko.lua`) or LuaLS (https://github.com/LuaLS/lua-language-server), and XML (VSCode, `redhat.vscode-xml`) or lemminx.
- The evaisa extension "Noita Lua API": autocomplete for API functions, callbacks and enums, plus a button that "generates a default modding workspace". It requires the sumneko Lua extension and is version 1.4.2 per the asset URL — [VS Marketplace](https://marketplace.visualstudio.com/items?itemName=evaisa.vscode-noita-api)
- AutoLuaAPI README — [NathanSnail/AutoLuaAPI](https://github.com/NathanSnail/AutoLuaAPI):
  - "Add `out.lua` to your Lua library path". In VS Code, edit the sumneko extension's `Workspace: Library`.
  - It aims at "beta function support and full type safety".
  - Entity IDs are typed as classes, not integers.
  - Neovim config, verbatim: `runtime = { version = "LuaJIT" }, workspace = { ignoreSubmodules = false, checkThirdParty = false, library = { "~/Documents/code/AutoLuaAPI/out.lua" } }, completion = { callSnippet = "Replace", autoRequire = true }`.
- An older stub: a gist that converts `lua_api_documentation.txt` into a Lua stub for sumneko autocompletion — [Cr4xy gist](https://gist.github.com/Cr4xy/c7e444173f609b23e404b6e9fc2fa408) (from search results; not fetched).
- Component Explorer — [Mod:Component Explorer](https://noita.wiki.gg/wiki/Mod:Component_Explorer):
  - Source and releases are at github.com/dextercd/Noita-Component-Explorer, and it's on Steam Workshop as id 3073419779.
  - It requires Noita Dear ImGui (`NoitaDearImGui-X.Y.Z.zip` from GitHub), loaded above it in the mod list.
  - "Unsafe mods" must be set to "Allowed".
- The wiki calls Component Explorer "Practically essential for mod debugging and development" — [Modding Development](https://noita.wiki.gg/wiki/Modding_Development). A Steam changelog entry says it requires at least Noita Dear ImGui 1.15.0, and the 1.17.0 release was found in a gist — [Component Explorer changelog](https://steamcommunity.com/sharedfiles/filedetails/changelog/3073419779), [dextercd gist](https://gist.github.com/dextercd/f90b2d3be1b9d4ab0dc7f1bf34502528) (from search results).
- Noita Dear ImGui (github.com/dextercd/Noita-Dear-ImGui) is "An alternative GUI library" — [Modding: Useful Tools](https://noita.wiki.gg/wiki/Modding:_Useful_Tools)
- NoitaPatcher: an "Unofficial Noita modding API extension" by dextercd, with docs at https://dexter.döpping.eu/NoitaPatcher — [github.com/dextercd/NoitaPatcher](https://github.com/dextercd/NoitaPatcher). Real-world usage, verbatim — [mods/quant.ew/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua), [NoitaPatcher/load.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/NoitaPatcher/load.lua):
```lua
dofile_once("mods/quant.ew/NoitaPatcher/load.lua")   -- load.lua extends package.cpath/path to the NoitaPatcher folder
np = require("noitapatcher")                          -- loads noitapatcher.dll (unsafe mods only)
np.InstallShootProjectileFiredCallbacks()             -- enables OnProjectileFired / OnProjectileFiredPost
np.EnableGameSimulatePausing(false)
np.InstallDamageDetailsPatch()
np.SilenceLogs("Warning - streaming didn't find any chunks it could stream away...\n")
```
- Testing mods:
  - CheatGUI: Steam Workshop 1984977713 and github.com/probable-basilisk/cheatgui, for spawning items, perks and wands, teleporting and adding health — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics)
  - Spell Lab Shugged (https://github.com/shoozzzh/Spell-Lab-Shugged) edits wands in game.
  - Conjurer Reborn (https://github.com/KagiamamaHIna/conjurer_reborn; Workshop 3390660504) is a sandbox for spawning materials and entities, with hitbox and ragdoll display.

  Sources: [Modding Development](https://noita.wiki.gg/wiki/Modding_Development), [Modding: Useful Tools](https://noita.wiki.gg/wiki/Modding:_Useful_Tools)
- Frameworks and other tools — [Modding: Useful Tools](https://noita.wiki.gg/wiki/Modding:_Useful_Tools):
  - EZWand and DialogSystem (TheHorscht)
  - StringStore (zatherz)
  - LuaNXML (NathanSnail)
  - Noita Parallax (alex-3141)
  - FMOD Audio System (EvaisaDev; unsafe)
  - NoitaWangTiler (thehorscht.github.io/NoitaWangTiler)
  - noita-utils (ryyst; spritesheet tools)
  - fevlist (zatherz; lists FMOD bank events)
  - noita-gif-generator
  - Alchemy Lib (Workshop 2263831584)
- Maps: noitamap.com is the homepage of "NoitaMap – Ultrafast Superzoom Map for Noita" (GitHub org acidflow-noita); captures come from noita-mapcap (github.com/Dadido3/noita-mapcap) — [project listing](https://opencollective.ecosyste.ms/projects/298113), [noita-mapcap](https://www.github.com/Dadido3/noita-mapcap)
- Wiki documentation hub — [Modding](https://noita.wiki.gg/wiki/Modding):
  - Lua API (`/wiki/Modding:_Lua_API`) and Utility Scripts (`/wiki/Modding:_Utilities`)
  - Component docs (`/wiki/Category:Documentation`) and Enums
  - List of all tags, Special tags, Tags System, Component Update Order
  - Magic Numbers (`/wiki/Modding:_Magic_Numbers`)
  - Sound events, Spell, Perk and Material IDs
  - Guides for spells, perks, enemies, materials, environments, audio, Steam Workshop and CMake
- There's no official template repo; the wiki suggests copying `mods/example`. The community Discord is https://discord.gg/SZtrP2r (channels `#mod-development` and `#mod-support`) — [Modding Development](https://noita.wiki.gg/wiki/Modding_Development)

### Inferences
- A suggested `.luarc.json` at the mod repo root, adapted from AutoLuaAPI's lua_ls settings. Paths are placeholders; the second library entry is the unpacked data from Section 4:
```json
{
  "runtime": { "version": "LuaJIT" },
  "workspace": {
    "library": [
      "C:/tools/AutoLuaAPI/out.lua",
      "C:/Users/<you>/AppData/LocalLow/Nolla_Games_Noita/data/scripts/lib"
    ],
    "checkThirdParty": false
  },
  "completion": { "callSnippet": "Replace" },
  "diagnostics": { "globals": ["OnModPreInit", "OnModInit", "OnModPostInit", "OnPlayerSpawned", "OnWorldPreUpdate", "OnWorldPostUpdate", "ModSettingsUpdate", "ModSettingsGuiCount", "ModSettingsGui", "mod_settings", "mod_settings_version"] }
}
```
- Pick one API definition source (evaisa's extension or AutoLuaAPI) to avoid duplicate-definition warnings. AutoLuaAPI's class-typed entity IDs give stronger checks for AI coding agents.

### Gaps
- I couldn't confirm the maintenance status or last-update dates of evaisa's extension, AutoLuaAPI or noita_stubs.
- I couldn't load noitamap.com directly.
- I couldn't fetch NoitaPatcher's function list from its docs site; the functions above are the ones seen in local usage.

## 8. Official local documentation and modding API changes 2023–2025

### Takeaway
`tools_modding\lua_api_documentation.txt` (and an `.html` version) is a flat list of about 400 signatures with bracketed notes, headed "Current modding API version: 12". `component_documentation.txt` documents 165 components and their fields. Lifecycle callbacks are documented only in `data/scripts/init.lua` and the example mod. Epilogue 2 (Apr 8 2024) was the last large API expansion: input, physics-body, image-editing, polymorph-table, append-list and fog-of-war functions. Later patches were small: Apr 30 2024, Aug 12 2024, and Jan 25 2025, which raised the entity tag limit to 512.

### Cited Findings
- `lua_api_documentation.txt` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt):
  - It is 407 lines. Line 1 is `Current modding API version: 12`.
  - Each line is `Name( param:type = default ) -> returns [notes]`, with "Debugish" notes in parentheses for `Input*`.
  - Functions appear in family blocks: Entity*, Component*, Game*, Physics*, Gui*, Biome*, Mod*, Streaming*, and others.
  - It ends with the gun-system functions (`RegisterProjectile`, `BeginProjectile`, `StartReload`, `OnActionPlayed`, `BaabInstruction`...), then `SetValueNumber`/`GetValue*`, then `dofile`/`dofile_once`.
- `lua_api_documentation.html` (2,065 lines) has the same content as a styled HTML table, using CSS classes `.function`, `.field_name` and `.description` — [lua_api_documentation.html](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.html)
- `component_documentation.txt` (2,775 lines) has 165 component sections such as `AIAttackComponent`. Each lists fields under ` - Members -----` and ` - Privates -----`, with columns for type, name, default, `[min, max]` and "description" — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt). The wiki calls these two text files "the most up-to-date references" — [Modding Development](https://noita.wiki.gg/wiki/Modding_Development). `-write_documentation_n_exit` generates `component_documentation.txt` — [Launch Options](https://noita.wiki.gg/wiki/Launch_Options)
- Performance notes in the docs: `ComponentGetValue2` is "up to 7.5x faster" and `ComponentSetValue2` "up to 20x faster" than the old string-based functions, which are marked "Deprecated" — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- Changelog entries by date — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt):
  - **Mar 11 2023:**
    - "Lua - added GameGetAllInventoryItems()" and "GameCreateCosmeticParticle()"
    - MagicNumber `PARTICLE_EMITTER_MAX_PARTICLES`
    - the F9 and Shift+F9 log controls
  - **2023 to Feb 2024:** only "security vulnerability in the modding API" fixes (Feb 28, Jun 19, Aug 29, Dec 13 2023; Jan 18, Feb 14 2024), many credited to Dexter Castor Döpping, plus "Fixed a potential issue in regards to file paths" (Dec 13 2023).
  - **EPILOGUE 2 UPDATE (Apr 8 2024), new Lua functions:**
    - Polymorph tables: `PolymorphTableAddEntity`, `PolymorphTableRemoveEntity`, `PolymorphTableGet`, `PolymorphTableSet`
    - `LoadRagdoll`, `ComponentGetTags`, `ComponentGetEntity`
    - Keyboard and mouse: `InputIsKeyDown`, `InputIsKeyJustDown`, `InputIsKeyJustUp`, `InputGetMousePosOnScreen`, `InputIsMouseButtonDown`, `InputIsMouseButtonJustDown`, `InputIsMouseButtonJustUp`
    - Joystick: `InputIsJoystickButtonDown`, `InputIsJoystickButtonJustDown`, `InputGetJoystickAnalogButton`, `InputIsJoystickConnected`, `InputGetJoystickAnalogStick`
    - Physics components and coordinates: `PhysicsComponentGetTransform`, `PhysicsComponentSetTransform`, `PhysicsPosToGamePos`, `GamePosToPhysicsPos`
    - Physics bodies (lookup and transform): `PhysicsBodyIDGetFromEntity`, `PhysicsBodyIDQueryBodies`, `PhysicsBodyIDGetTransform`, `PhysicsBodyIDSetTransform`, `PhysicsBodyIDGetWorldCenter`, `PhysicsBodyIDGetBodyAABB`
    - Physics bodies (forces): `PhysicsBodyIDApplyForce`, `PhysicsBodyIDApplyTorque`, `PhysicsBodyIDApplyLinearImpulse`
    - Physics bodies (damping and gravity): `PhysicsBodyIDGetDamping`, `PhysicsBodyIDSetDamping`, `PhysicsBodyIDGetGravityScale`, `PhysicsBodyIDSetGravityScale`
    - Mod files: `ModDoesFileExist`, `ModMaterialFilesGet`, `ModRegisterMusicBank` (init.lua)
    - Images: `ModImageMakeEditable`, `ModImageIdFromFilename`, `ModImageSetPixel`, `ModImageGetPixel`, `ModImageWhoSetContent`, `ModImageDoesExist`
    - Append lists: `ModLuaFileGetAppends`, `ModLuaFileSetAppends`
    - Sky and fog of war: `GameGetSkyVisibility`, `GameGetFogOfWar`, `GameGetFogOfWarBilinear`, `GameSetFogOfWar`
    - Pixel scenes: `RemovePixelSceneBackgroundSprite(s)`
    - Post-FX: `GameSetPostFxTextureParameter`, `GameUnsetPostFxTextureParameter`
    - Other: `EntitiesGetMaxID`, `EntityGetHotspot`, `EntityRemoveStainStatusEffect`
  - **Epilogue 2, changed functions and behaviour:**
    - `GameCreateCosmeticParticle` gained `gravity_x`/`gravity_y`; `LoadPixelScene` gained `allow_duplicate`; `EntityGetAllChildren` gained an optional `tag`.
    - `ModTextFileGetContent`/`WhoSetContent` are now usable in all scripts.
    - `ComponentGet/SetValue2` is "up to 300% faster" and supports `types::iaabb`.
    - `GuiText`, `GuiButton` and `GuiGetTextDimensions` gained font and scale options; `EntityConvertToMaterial` gained new parameters.
    - Lua error stack traces were added, along with `DEBUG_LUA_DONT_REPEAT_ERRORS`.
  - **Epilogue 2, other modding changes:**
    - New components: `PhysicsKeepInWorldComponent`, `AttachToEntityComponent`, `BiomeTrackerComponent`; LuaComponent gained `limit_all_callbacks`.
    - Entity XML gained `_remove_from_base`.
    - `json` was added to accepted file types; the default biome map now comes from `data/scripts/biome_map.lua`.
    - About ten new design/glitch magic numbers, e.g. `GLITCH_ALLOW_5TH_WAND_CARRY` and `DEBUG_DISPLAY_INTERNAL_ID_IN_PROGRESS_MENU`.
    - "Optimized file system performance when using mods".
  - **Apr 30 2024:**
    - "Lua - added CellFactory_HasTag"
    - "BossHealthBarComponent added"
    - "MagicNumber BUGFIX_NEVER_DEFAULT_SERIALIZE_PLAYER added to control how player entity is serialized"
    - "-enable_unsafe_paths command argument added, it allows the game to access all files on your hard drives"
    - "-enable_recording_stuff command argument added, allows debug recording tools to be used"
  - **Aug 12 2024:** bugfixes only (camera-bounds crash, XML parsing).
  - **Jan 25 2025 (latest; top of the file, undated there):** "MODDING: EntityTags - increased the max entity tag count to 512 (from 256)".
- The itch.io devlog confirms that the Jan 25 2025 patch contained only that modding line and that no newer devlog exists — [itch.io: BUGFIXES - JAN 25 2025](https://nollagames.itch.io/noita/devlog/874512/bugfixes-jan-25-2025). A web search summary wrongly attributed the Epilogue 2 function list to Jan 25 2025; the local changelog and the itch page contradict that.

### Inferences
- To search the docs, `rg -n "^Mod" lua_api_documentation.txt` lists all Mod* functions. `rg -n "^DamageModelComponent$" -A 120 component_documentation.txt` shows a component's fields. The `.html` file is easier to browse in a browser.
- Because callbacks and the settings framework aren't in the txt docs, an AI agent should also index `data/scripts/init.lua`, `data/scripts/lib/mod_settings.lua`, `data/scripts/lib/utilities.lua` and `data/debug_keys.txt` from the unpacked data.

### Gaps
- The local changelog doesn't say whether the beta branch has API functions beyond master (AutoLuaAPI mentions "beta function support"). I didn't fetch the current beta notes.
- `tools_modding\wang_gen.exe` is shipped but no documentation for it was found.

## 9. Unsafe mods (request_no_api_restrictions)

### Takeaway
By default mods get only the `table`, `string`, `math` and `bit` libraries plus the game API. `io`, `os` and `require` are blocked, and `dofile_once` replaces `require`. With `request_no_api_restrictions="1"`, which per the wiki applies only to the `init.lua` context:
- `os.*` and `io.*` become available.
- `require`/`package.cpath` work, so native DLLs can load.
- LuaJIT's `ffi` becomes usable.

The player must set Unsafe mods to "Allowed" in the Mods menu. Unsafe mods "don't work through Steam Workshop", and the runtime is LuaJIT 2.0.4 (Lua 5.1 semantics).

### Cited Findings
- The official wording on default libraries and the warning that "we may completely disable those APIs in the future" — [example mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/mod.xml)
- The sandbox restricts "IO, OS, and require" (the wiki calls its list incomplete). `dofile_once` replaces `require` and `GameGetDateAndTimeLocal()` replaces `os.time()`. "Without IO, persistent data is limited to flags or the mod_settings file." — [Modding: Lua Scripting](https://noita.wiki.gg/wiki/Modding:_Lua_Scripting)
- The unsafe flag applies only to the `init.lua` context; LuaComponents and other contexts stay restricted — [Modding: Mod.xml](https://noita.wiki.gg/wiki/Modding:_Mod.xml)
- What unsafe mods actually do, observed in a local mod with `request_no_api_restrictions="1"` — [mods/quant.ew/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua), [quant.ew files (grep)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/util.lua):
  - It sets `package.cpath = package.cpath .. ";./mods/quant.ew/?.dll"` and calls `require("ewext")` to load `ewext.dll`.
  - It calls `require("noitapatcher")`.
  - Several files call `local ffi = require("ffi")`.
- Players enable unsafe mods with "Unsafe mods" set to "Allowed", located to the right of the mods list — [Mod:Component Explorer](https://noita.wiki.gg/wiki/Mod:Component_Explorer)
- "Mods that have request_no_api_restrictions="1" don't work through Steam Workshop." The uploader also uploads only `.txt .csv .bmp .xml .png .lua .frag .vert .bank .bin .plz` (plus `.json` since Epilogue 2), so no `.dll` — [READ_ME_FIRST.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/READ_ME_FIRST.txt), [Publishing to Steam Workshop](https://noita.wiki.gg/wiki/Modding:_Publishing_mods_to_Steam_Workshop)
- The runtime: `lua51.dll` embeds the string `LuaJIT 2.0.4` along with `jit.util` and `jit.opt` — [lua51.dll string scan](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/lua51.dll)
- Security context:
  - There were repeated "security vulnerability in the modding API" fixes in 2023–2024, and Epilogue 2 "Improved overall security of modding API" — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt)
  - `-debug_lua` "enables some lua sandbox escape exploits" — [lua_debugging.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_debugging.txt)
  - `-enable_unsafe_paths` "allows the game to access all files on your hard drives" — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt)
- This install also contains `noita_proxy.exe` (40 MB) and `mods/quant.ew/` ("Quant's Entangled worlds", "Yet another Noita multiplayer mod"), which ships `ewext.dll`, `NoitaPatcher/noitapatcher.dll` and a `.pdb`. This is a real example of a GitHub-distributed unsafe, DLL-based multiplayer mod — [install root](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/), [quant.ew/mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/mod.xml)

### Inferences
- Stay within the safe API unless the feature truly needs it. The safe API covers Workshop distribution, settings persistence (`ModSettingSet`), cross-context state (`GlobalsSetValue` strings, VariableStorage components) and keyboard input (`InputIsKeyJustDown`).
- Networking for multiplayer PvP needs unsafe mode (DLLs, sockets, FFI) or an existing framework such as Entangled Worlds. Either way, distribution goes through GitHub or modworkshop, not the Workshop.
- LuaJIT 2.0.4 means Lua 5.1 semantics with LuaJIT extensions. LuaJIT 2.0 does accept `goto`/labels, but there is no integer division `//`, no native bitwise operators (use the `bit` library, which mods get by default), and no `utf8` library. This is general LuaJIT knowledge, not from a Noita source.

### Gaps
- I found no official, complete list of which globals unsafe mode exposes, such as `package`, `debug`, `load` or `loadstring`, or whether `jit`/`ffi` exist in safe mode. Only usage evidence is available.
- I found no official statement that unsafe mode is limited to the init.lua context; that claim is wiki-only.

## 10. Publishing (Steam Workshop and manual/GitHub distribution)

### Takeaway
Steam Workshop upload works like this:
1. Put the mod in `Noita\mods\<folder>\`.
2. Add `workshop.xml` (name, description, tags, ignore lists) and a 16:9 `workshop_preview_image.png`.
3. Run `noita_dev.exe -workshop_upload` (wizard). For non-interactive batch upload, run `noita_dev.exe -workshop_upload <folder> -workshop_upload_change_notes "<notes>"`.

A `workshop_id.txt` in the mod folder links it to the existing item. READ_ME_FIRST implies the uploader creates this file, since it must be deleted to re-upload a removed item. Keep it to update the same item. Unsafe mods go out as zips on GitHub or modworkshop.net, extracted into `Noita\mods\`.

### Cited Findings
- The official `workshop.xml` template, verbatim — [READ_ME_FIRST.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/READ_ME_FIRST.txt):
```xml
<Mod
	name="YOUR_MOD_NAME_HERE"
	description="YOUR_MOD_DESCRIPTION_HERE"
	tags="TAGS"
	dont_upload_folders="FOLDER_TO_IGNORE1|FOLDER_TO_IGNORE2"
	dont_upload_files="FILE_TO_IGNORE1|FILE_TO_IGNORE2"
> 
</Mod>
```
- Rules for `workshop.xml` — [READ_ME_FIRST.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/READ_ME_FIRST.txt):
  - An empty description is allowed ("the description is not updated if the field is empty").
  - Tags are comma-separated and must be lowercase, exactly: gameplay, graphics, quality of life, translations, perks, spells, player characters, loadouts, biomes, total conversions, game modes, creatures, bosses, alchemy, tweaks, items, audio, cheats, funny, streaming integration, mod dependencies.
  - Folders to ignore are `|`-separated, e.g. `ignore_this|files\ignore_this_subfolder`.
  - The preview `workshop_preview_image.png` should be 16:9.
  - `.git` folders are ignored automatically.
  - "If you remove your mod from Steam Workshop and upload it again later, workshop_id.txt has to be first removed from the mod folder. "Steam - workshop upload failed: 2" might be an indicator of this."
  - Upload commands: `noita_dev.exe -workshop_upload` (or `workshop_upload.bat`), and batch mode `noita_dev.exe -workshop_upload MOD_NAME -workshop_upload_change_notes CHANGE_NOTES`, which "allows uploading mods without any interrupts from the UI". You need the Steam version of the game.
- The wiki repeats these steps, adds "Log in to Steam" and "Open a command line in your Noita directory", and lists `.json` among the uploaded types. Its `dont_upload_files` example is a typo (`dont_upload_folders`), also present in READ_ME_FIRST — [Publishing mods to Steam Workshop](https://noita.wiki.gg/wiki/Modding:_Publishing_mods_to_Steam_Workshop). The local READ_ME_FIRST list omits `.json`; the Epilogue 2 changelog ("Added 'json' to accepted file types of ... workshop uploader") confirms the wiki is current — [_release_notes.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_release_notes.txt)
- `-show_workshop_legal_agreement` exists as a flag (undocumented) — [Launch Options](https://noita.wiki.gg/wiki/Launch_Options), [noita.exe string scan](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/noita.exe)
- Subscribed Workshop mods install to `steamapps/workshop/content/881100/` — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics). `mod_config.xml` tracks a `workshop_item_id` per mod — [local mod_config.xml](file:///C:/Users/samsu/AppData/LocalLow/Nolla_Games_Noita/save00/mod_config.xml)
- GitHub distribution convention: release zips of the mod folder, e.g. `ComponentExplorer-X.Y.Z.zip` and `NoitaDearImGui-X.Y.Z.zip` — [Mod:Component Explorer](https://noita.wiki.gg/wiki/Mod:Component_Explorer). modworkshop.net hosts Noita mods at https://modworkshop.net/game/noita — [Modding Development](https://noita.wiki.gg/wiki/Modding_Development)

### Inferences
- Updating an item means re-running the upload from the same folder; the uploader uses the existing `workshop_id.txt`. Commit `workshop_id.txt` to your repo so CI or other machines update the same item.
- Use `dont_upload_folders` for dev-only folders (`tests`, `.vscode`). The file-type whitelist already silently drops anything unlisted, such as `.md`, `.dll` and `.ase`/`.psd` sources.
- The uploader reads from `Noita\mods\`, so a Windows directory junction (`mklink /J`) from a repo elsewhere is a common pattern. Its compatibility with the game's file watcher and uploader is unverified.

### Gaps
- I found no official doc on Workshop visibility defaults, the change-notes format, or a full list of uploader error codes.

## 11. Branches, save folder locations and the Modding Agreement

### Takeaway
- **Branch:** the installed branch is `master`, a build from Jan 25 2025. Public beta notes on the wiki are stale (last April 2024), and `GameIsBetaBuild()` lets code detect beta.
- **Saves:** user data lives in `%USERPROFILE%\AppData\LocalLow\Nolla_Games_Noita\`. `save00\` holds the run plus `mod_config.xml` (enabled flags and order) and `mod_settings.bin`, and `save_shared\config.xml` holds the real config.
- **Agreement:** free, non-commercial mods are allowed. You keep ownership but grant Nolla a perpetual license to use and distribute your mod. You may not redistribute substantial game assets or binaries, work around DRM, or include malware or unconsented data collection. Finnish law applies.

### Cited Findings
- `_branch.txt` contains `master`, `_version_hash.txt` contains `9dbd52ced019a643169a2db02f46c77f8766c6e5`, and `steam_appid.txt` contains `881100` — [_branch.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_branch.txt), [_version_hash.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/_version_hash.txt). `logger.txt` reports the build as `Noita (Jan 25 2025)` — [logger.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/logger.txt)
- `GameIsBetaBuild() -> bool` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt). The wiki keeps a "Current Beta Changes" page whose newest visible entries date to April 2024; it points to "How To Play Guide For Noita#Beta" for installing the beta branch — [Release Notes/Beta](https://noita.wiki.gg/wiki/Release_Notes/Beta) (from search summary)
- Save locations:
  - The README says: "Type %appdata%\..\LocalLow\Nolla_Games_Noita\ to your explorer" — [README.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/README.txt)
  - The install-root `config.xml` "only holds the default values"; "The coveted True config.xml" is `%appdata%\..\LocalLow\Nolla_Games_Noita\save_shared\config.xml` — [config.xml (install root)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/config.xml)
- Observed layout — [local LocalLow listing](file:///C:/Users/samsu/AppData/LocalLow/Nolla_Games_Noita/):
  - `save00\`: `mod_config.xml`, `mod_settings.bin`, `player.xml`, `world_state.xml`, `session_numbers.salakieli`, `steam_autocloud.vdf`, and `world\`, `stats\`, `persistent\`
  - `save01`–`save06`
  - `save_rec`
  - `save_shared`
- Recovery flags — [README.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/README.txt), [Launch Options](https://noita.wiki.gg/wiki/Launch_Options):
  - `-clean_save` deletes `save00/world` plus `player.xml`, `world_state.xml` and the session files.
  - `-clean_config` deletes `save_shared`.
  - `-clean_stats` deletes the stats.
  - `-clean_everything` resets save00, save_shared and save_rec: "YOUR STATS AND PROGRESS WILL BE DESTROYED!"
- Modding Agreement v1.00. READ_ME_FIRST says "Modding Noita is only allowed if you agree to the separate Modding Agreement" — [READ_ME_FIRST.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/READ_ME_FIRST.txt). Key terms — [Noita-ModdingAgreement-v100.rtf](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/Noita-ModdingAgreement-v100.rtf):
  - It is a binding agreement with Nolla Games Oy that you accept "By creating or distributing any Mod". "Mods are ONLY permitted with the Full/Paid Version of the Software."
  - License: "non-exclusive, non-transferrable, royalty-free licence to use, modify and adapt the content in the Software through the modding API, to create a Mod that adds new content, and distribute that Mod for non-commercial purposes". It is revocable "for any reason at any time by notice".
  - Ownership: "You own any Mods you create; to the extent they are distinct from the Software." You grant Nolla "an irrevocable, perpetual, royalty-free, non-exclusive licence to use, copy, modify, and adapt your Mod" and authorise distribution with the game, with attribution.
  - Commercial use: "You may not sell, impose a fee, or distribute any mod for any commercial purpose ... without our prior express consent in writing" (contact business@nollagames.com).
  - Assets: you "must not distribute a substantial part of our copyrightable code, content, assets"; "Mods may not contain any original or modified object files or binaries that are part of the Software."
  - Mods must not:
    - bring Nolla into disrepute;
    - "Work around any digital rights management (DRM)";
    - "Recreate or mimic the data or functionality of the Software (e.g. ports to another OS)";
    - include defamatory, illegal or obscene content;
    - include "malware, spyware, virus, or third party self installing software";
    - use third-party trademarks without consent;
    - infringe IP.
  - Privacy: mods must comply with privacy laws and "may not collect or store any personal information of end users without first obtaining express consent".
  - Other terms: an indemnity clause ("You are entirely and solely responsible for your Mod"); Nolla may update the terms via its website or a game update; "The laws of the Finland apply ... courts of Helsinki"; disputes first go to business@nollagames.com.
  - The document is CC BY-SA 3.0, adapted from a Greenheart Games/IDEALAW template.

### Inferences
- A free GitHub- or Workshop-distributed PvP mod is permitted. Do not bundle copies of `data.wak` content beyond small necessary modified files: use appends and patches instead of copying whole base files, and never ship game binaries. Note that a networked mod that collects player identifiers, such as Steam names or IPs for matchmaking, triggers the agreement's consent requirement.
- Never write to `save00` while the game runs. Back up `save00` before experimenting with `mod_config.xml` edits or `-clean_*` flags.

### Gaps
- I found no official description of `save01`–`save06`; they are presumably the game-mode save slots enabled by `game_mode_supports_save_slots` and `-save_slot`.
- I didn't verify the current beta branch contents or any 2025–2026 beta API additions.
- I found no newer Modding Agreement version than v1.00 locally.
