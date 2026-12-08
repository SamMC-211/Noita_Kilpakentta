# Noita custom maps & arenas: level/world content formats and authoring tools (hand-made and generated)

Scope note: the local official docs are the authoritative source. They are in `C:\Program Files (x86)\Steam\steamapps\common\Noita\tools_modding\` ("Current modding API version: 12", files dated 2025-10-09). data.wak is not unpacked locally, so vanilla data-file contents come from GitHub copies: Noita Telescope's extracted data, Apotheosis's modified `_pixel_scenes.xml`, and Noita Arena's sources. Nothing was run and nothing in the Noita install was modified. Where the notes say "analysis", I downloaded the cited file and measured it with Python/Pillow.

---

## 1. Pixel scenes: LoadPixelScene, `_pixel_scenes.xml`, how colors map to materials, material colors, visual and background layers, entities/physics/spawn markers, size and performance

### Takeaway
A pixel scene is one, two or three PNGs of the same size, placed with their top-left corner at a world coordinate:
- a **material map**, where each pixel's RGB is a material's `wang_color`
- an optional **visual/"colors" PNG** that recolors pixels
- an optional **background sprite**

You place a scene either from Lua with `LoadPixelScene(...)` or from XML (`<PixelScenes><mBufferedPixelScenes><PixelScene .../>`), which the world loader and `BiomeMapLoad_KeepPlayer` read. A pixel color that is not a material calls a biome spawn function registered with `RegisterSpawnFunction`, and this is how spawn points and props are placed. Noita Arena builds its 896×688 arenas exactly this way.

### Cited Findings

**API (authoritative)**
- Exact signature: `LoadPixelScene( materials_filename:string, colors_filename:string, x:number, y:number, background_file:string, skip_biome_checks:bool = false, skip_edge_textures:bool = false, color_to_material_table:{string-string} = {}, background_z_index:int = 50, load_even_if_duplicate:bool = false )`. The doc gives no return value and no further description. — [lua_api_documentation.txt l.131](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- Related calls:
  - `LoadBackgroundSprite( background_file:string, x:number, y:number, background_z_index:number = 40.0, check_biome_corners:bool = false )`
  - `RemovePixelSceneBackgroundSprite( background_file, x, y ) -> bool`, which "Removes the pixel scene sprite if the name and position match"
  - `RemovePixelSceneBackgroundSprites( x_min, y_min, x_max, y_max )`
  — [lua_api_documentation.txt l.132–134](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- `DoesWorldExistAt( min_x, min_y, max_x, max_y ) -> bool` "Returns true if the area inside the bounding box defined by the parameters has been streamed in and no pixel scenes are loading in the area." — [lua_api_documentation.txt l.172](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- History from the release notes:
  - Epilogue 2, Apr 8 2024: "LoadPixelScene - now with allow_duplicate param" and "added RemovePixelSceneBackgroundSprite and RemovePixelSceneBackgroundSprites".
  - Feb 24 2020: "Lua - added LoadBackgroundSprite()".
  - The current doc calls the parameter `load_even_if_duplicate`.
  — [Release Notes](https://noita.wiki.gg/wiki/Release_Notes)
- PixelSceneComponent is the entity-based equivalent and documents the same semantics:
  - `pixel_scene`: "loads this pixel scene file"
  - `pixel_scene_visual`: "this is the colors that get used for the pixels, if empty will use material colors"
  - `pixel_scene_background`: "this is the background file that gets loaded, if empty won't do anything"
  - `background_z_index` (default 50): "the standard z_index of pixel scene backgrounds"
  - `offset_x`: "Top left corner is where it loads the pixel scene"
  - `skip_biome_checks`: "biome check is on by default - it will check that pixel scene is loaded so that every corner is in the same biome"
  - `skip_edge_textures`: "if on - won't do the edge textures for the pixel scene"
  — [component_documentation.txt, PixelSceneComponent](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt)
- The biome config also has `skip_edge_textures` ("skips edge texture generation"), and the wiki advises turning edge textures off for pixel scenes. — [Documentation: Biome](https://noita.wiki.gg/wiki/Documentation:_Biome)
- `color_to_material_table` in use (Noita Arena "remnant"):
  - `local colors = {ffc13fd8 = get_random_liquid(), ff5e3fd8 = get_random_liquid()}`
  - then `LoadPixelScene( ".../materials_new.png", ".../visuals_new.png", x, y, ".../background_new.png", false, false, colors)`
  - Keys are "ffRRGGBB" hex strings and values are material names. This swaps placeholder colors for random liquids.
  — [remnant/arena.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/remnant/arena.lua)
- Minimal "hole-carving" use: Entangled Worlds' PvP mode calls `LoadPixelScene("mods/quant.ew/files/system/pvp/tp.png", "", x - 6, y - 6, "", true, true)`, with empty colors and background, at a teleport destination. — [EW pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)

**Scene-list XML format (`_pixel_scenes.xml` and per-arena scene files)**
- `data/biome/_pixel_scenes.xml` defines global pixel scenes at absolute world coordinates (for example the tree left of spawn and the desert skull). The path is hard-coded, so removing vanilla scenes means overwriting the file. — [Horscht biome guide (gist)](https://gist.github.com/TheHorscht/1befe590a5777d82cbcfab01dd397a4a); [CN wiki biome guide](https://noita.wiki.gg/zh/wiki/Mod:%E5%88%B6%E4%BD%9C%E4%B8%80%E4%B8%AA%E8%87%AA%E5%AE%9A%E4%B9%89%E7%94%9F%E7%89%A9%E7%BE%A4%E7%B3%BB)
- Structure, taken from Apotheosis's modified copy of the vanilla file:
  - root `<PixelScenes>`
  - `<PixelSceneFiles><File>data/biome_impl/spliced/tree.xml</File>…</PixelSceneFiles>`, a list of "spliced" multi-part scene XMLs
  - `<BackgroundImages><Image filename="data/biome_impl/hidden/boss_arena.png" x="3425" y="12650" ></Image>…`
  - `<mBufferedPixelScenes>` containing elements like `<PixelScene DEBUG_RELOAD_ME="0" background_filename="data/biome_impl/fishing_hut_background.png" clean_area_before="0" colors_filename="data/biome_impl/fishing_hut_visual.png" material_filename="data/biome_impl/fishing_hut.png" pos_x="-12600" pos_y="140" skip_biome_checks="1" skip_edge_textures="1" >`
  - and entity-only entries such as `<PixelScene pos_x="14698" pos_y="-90" just_load_an_entity="data/entities/props/music_machines/music_machine_00.xml" />`
  - Attribute counts in that file: pos_x/pos_y 153; just_load_an_entity 116; material_filename, colors_filename and background_filename 29 each; DEBUG_RELOAD_ME, clean_area_before, skip_biome_checks and skip_edge_textures 37 each (analysis).
  — [Apotheosis files/biome/special/_pixel_scenes.xml](https://github.com/Conga0/Apotheosis/blob/HEAD/files/biome/special/_pixel_scenes.xml)
- The scene element is `<PixelScene>`, a child of the container `<mBufferedPixelScenes>`; there is no `<BufferedPixelScene>` tag. Both Apotheosis and Noita Arena use this form. — [Apotheosis _pixel_scenes.xml](https://github.com/Conga0/Apotheosis/blob/HEAD/files/biome/special/_pixel_scenes.xml); [Noita Arena coalpit/scenes.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/coalpit/scenes.xml)
- Complete single-scene arena file (Noita Arena "coalpit"): `<PixelScenes><mBufferedPixelScenes><PixelScene clean_area_before="0" background_filename="mods/evaisa.arena/content/arenas/coalpit/background.png" colors_filename="mods/evaisa.arena/content/arenas/coalpit/overlay.png" material_filename="mods/evaisa.arena/content/arenas/coalpit/materials.png" pos_x="-448" pos_y="-344" skip_biome_checks="0" ></PixelScene></mBufferedPixelScenes></PixelScenes>` — [coalpit/scenes.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/coalpit/scenes.xml)
- Noita Arena strips every vanilla global scene by shipping `<PixelScenes><mBufferedPixelScenes></mBufferedPixelScenes></PixelScenes>` as `data/biome/_pixel_scenes.xml`. — [evaisa.arena/data/biome/_pixel_scenes.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/data/biome/_pixel_scenes.xml)
- Spliced form, for large maps cut into 512-px tiles (Noita Arena "kasuron"): four `<PixelScene DEBUG_RELOAD_ME="1" background_filename=".../spliced/0_background.png" clean_area_before="1" colors_filename=".../spliced/0_visual.plz" material_filename=".../spliced/0.plz" pos_x="-448" pos_y="-344" skip_biome_checks="1">` entries at 512-px steps (x −448/64, y −344/168). "lava_bowl" is built the same way from 6 tiles, some with `colors_filename=""`. — [kasuron/kasuron.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/kasuron/kasuron.xml); [lava_bowl/lava_bowl.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/lava_bowl/lava_bowl.xml)
- `.plz` files:
  - "Steam Workshop uploader supports .plz files" (Mar 30 2021) — [Release Notes](https://noita.wiki.gg/wiki/Release_Notes)
  - `.plz` is in the list of uploadable file types — [READ_ME_FIRST.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/READ_ME_FIRST.txt)
  - The executable has a `-splice_pixel_scene` launch option, but no description or arguments are published. — [Launch Options](https://noita.wiki.gg/wiki/Launch_Options)
- Save-side dedup: `world_pixel_scenes.bin` "contains information about whether a pixel scene was loaded yet or not". Deleting it restores all pixel scenes and their entities, and they "will then overlap with the already loaded world". — [Guide: Useful save modding](https://noita.wiki.gg/wiki/Steam_cloud)

**How the material image maps colors to materials**
- Colors in wang tiles and pixel scenes stand for materials through each material's `wang_color` in `data/materials.xml`. — [World generation (wiki staging)](https://noita.wiki.gg/wiki/User:NoitaArena/Staging/World_generation); [Horscht gist](https://gist.github.com/TheHorscht/1befe590a5777d82cbcfab01dd397a4a)
- Spawn colors work in pixel scenes too. On `scripts/wang_scripts.csv`: "Any names defined here are available to all wang tiles and pixel scenes … All biome will still need an implementation for these functions separately." — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics)
- White `FFFFFF` in a pixel scene "pulls materials from the current biome", so you do not need to draw it. — [CN wiki biome guide](https://noita.wiki.gg/zh/wiki/Mod:%E5%88%B6%E4%BD%9C%E4%B8%80%E4%B8%AA%E8%87%AA%E5%AE%9A%E4%B9%89%E7%94%9F%E7%89%A9%E7%BE%A4%E7%B3%BB)
- Vanilla scene images (Nolla copies hosted by Noita Telescope) write liquids as opaque RGB even when the liquid's `wang_color` alpha is below FF (analysis):
  - `acidtank.png` (PNG mode RGB, no alpha) has 11,090 px of `00FF12`; acid's wang is `4B00FF12`.
  - `essenceroom_submerged.png` has 229,732 px of `2F554C`; water's wang is `902F554C`.
  - `tank_liquid_3.png` uses `F86868`; berserkium's wang is `80F86868`.
  — [telescope data/pixel_scenes/general](https://github.com/Lymm37/noita-telescope/tree/main/data/pixel_scenes/general); [material_data.json](https://github.com/Lymm37/noita-telescope/blob/main/data/material_data.json)
- The same vanilla images contain four kinds of non-material area (analysis):
  - large pure-black `000000` areas (orbroom 179,739 px, eyespot 12,527 px, acidtank 12,395 px)
  - explicit air `000042` (bunker 21,153 px)
  - white `FFFFFF` (cauldron 66,337 px, cliff 52,367 px)
  - fully transparent pixels (altar.png has 14,194 px with alpha 0; physics_tank.png has alpha-0 white)
  — [telescope data/pixel_scenes](https://github.com/Lymm37/noita-telescope/tree/main/data/pixel_scenes)
- Noita Telescope re-implements vanilla scene placement. When compositing scenes onto terrain, its `makeBlackTransparent` treats `000000` as transparent: "if R=0, G=0, B=0 … Set Alpha to 0". — [telescope js/image_processing.js](https://github.com/Lymm37/noita-telescope/blob/main/js/image_processing.js); [js/pixel_scene_generation.js](https://github.com/Lymm37/noita-telescope/blob/main/js/pixel_scene_generation.js)
- Of 467 materials, every `wang_color` is unique on RGB alone except one pair: magic_gas_hp_regeneration `7FA1F18C` and magic_liquid_hp_regeneration_unstable `80A1F18C` (analysis). — [material_data.json](https://github.com/Lymm37/noita-telescope/blob/main/data/material_data.json)
- Noita Arena "coalpit" materials.png (analysis):
  - 896×688 px, PNG mode RGB (no alpha), interlaced, with Photoshop XMP metadata ("Adobe Photoshop 23.5 (Windows)").
  - 15 colors: air `FF000042` (382,827 px), rock_static_grey `FF1244A4` (194,693 px), coal_static, wood_player_b2, wood_static, coal, gunpowder_tnt, wood_wall.
  - Spawn-function pixels: 17 × `ffff54e3` (spawn_point), 21 × `ff50db46` (lamp), and one each of `ff0050ff`, `ff0150ff`, `ff0250ff` (wheels) and `ffff50ff` (hanger).
  — [coalpit/materials.png](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/coalpit/materials.png); [coalpit/arena.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/coalpit/arena.lua)
- Noita Arena "foundry" materials.png (analysis):
  - 896×688 RGBA with 25 colors: rock_hard, steel_static_unmeltable, lava (19,437 px), rock_hard_border, steelpipe_static, rock_box2d_hard, oil, glass_static, and water written as opaque `FF2F554C`.
  - Every color that is not a material is a spawn function registered in foundry/arena.lua: `0xffa1a2a3` drain_pipe, `0xff4cacab` forge_item_check, `0xffa1a2b3`/`d3`/`e3` suspended container/chain/cage, `0xffa1a2f3`/`a4` physics_lantern(_small), `0xffa1a2b4` physics_minecart.
  — [foundry/arena.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/foundry/arena.lua)

**Visual ("colors") and background layers**
- In coalpit, overlay.png (the colors file) is RGBA: 609,048 px have alpha 0 and 7,400 px alpha 255. background.png is RGBA with 582,106 transparent and 34,342 opaque px (analysis). — [coalpit folder](https://github.com/EvaisaDev/noita-arena/tree/main/evaisa.arena/content/arenas/coalpit)
- The visual file is "applied only on top of materials, so it has no effect on air". — [CN wiki biome guide](https://noita.wiki.gg/zh/wiki/Mod:%E5%88%B6%E4%BD%9C%E4%B8%80%E4%B8%AA%E8%87%AA%E5%AE%9A%E4%B9%89%E7%94%9F%E7%89%A9%E7%BE%A4%E7%B3%BB)

**Entities, physics objects and spawn markers inside scenes**
- Spawn-marker pattern:
  - biome script: `RegisterSpawnFunction( 0xffff54e3, "spawn_point" )` with `function spawn_point( x, y ) EntityLoad( "mods/evaisa.arena/files/entities/misc/spawn_point.xml", x, y ) end`
  - the marker entity is just `<Entity tags="spawn_point">` (its sprite is commented out)
  — [files/scripts/world/biomes/arena.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/world/biomes/arena.lua); [spawn_point.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/entities/misc/spawn_point.xml)
- In XML, `just_load_an_entity` loads an entity at pos_x/pos_y with no images. — [Apotheosis _pixel_scenes.xml](https://github.com/Conga0/Apotheosis/blob/HEAD/files/biome/special/_pixel_scenes.xml)
- "Scene loader" trick:
  - remnant's XML loads a tiny `scene_loader.png` (pos 0,0; clean_area_before="1"; skip_biome_checks="1")
  - its single pixel `0xffdd00ff` calls `spawn_scene`
  - `spawn_scene` then calls `LoadPixelScene` with a randomized `color_to_material_table`
  — [remnant/arena_scenes.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/remnant/arena_scenes.xml); [remnant/arena.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/remnant/arena.lua)
- Physics bodies from images:
  - `PhysicsAddBodyImage( entity_id:int, image_file:string, material:string = "", offset_x:number = 0, offset_y:number = 0, centered:bool = false, is_circle:bool = false, material_image_file:string = "", use_image_as_colors:bool = true ) -> int_body_id`, documented as "Does not work with PhysicsBody2Component". — [lua_api_documentation.txt l.241](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
  - `PhysicsImageShapeComponent` fields: `image_file` ("the png file from which the body is created from"), `material`, `centered`, `is_circle`, `body_id`, `offset_x/y`, `use_sprite`. — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt)
- Material images also contain box2d-tagged materials:
  - vanilla physics_tank.png uses wood_prop `966400` (tags `[box2d]`)
  - coalpit uses wood_player_b2 `FF613E02` (`[static],[box2d]`) and wood_wall `FF644600` (`[box2d]`)
  — [material_data.json](https://github.com/Lymm37/noita-telescope/blob/main/data/material_data.json) + analysis of [telescope pixel scenes](https://github.com/Lymm37/noita-telescope/tree/main/data/pixel_scenes/general)

**Size and performance**
- Noita Arena ships both forms:
  - single PNGs of 896×688 at (−448, −344), centered on the world origin (coalpit, foundry, kasuron's unspliced scenes.xml)
  - 512-px spliced `.plz` tiles (kasuron, lava_bowl)
  — [noita-arena content/arenas](https://github.com/EvaisaDev/noita-arena/tree/main/evaisa.arena/content/arenas)
- One biome-map pixel is one 512×512 chunk — [Horscht gist](https://gist.github.com/TheHorscht/1befe590a5777d82cbcfab01dd397a4a). Terrain is saved per 512-px chunk as `world_[x]_[y].png_petri` — [save guide](https://noita.wiki.gg/wiki/Steam_cloud).
- Grid simulation runs "in 32x32 regions". `GRID_MAX_UPDATES_PER_FRAME` limits the number of such steps per frame, and the mapcap comment warns: "With too few, objects can glitch through the terrain/explode". — [noita-mapcap modification.lua](https://github.com/Dadido3/noita-mapcap/blob/HEAD/files/modification.lua)

**Common material colors (`wang_color`, ARGB as written in materials.xml; paint the RGB part into an opaque PNG)**
Sources:
- Colors come from Noita Telescope's extracted [material_data.json](https://github.com/Lymm37/noita-telescope/blob/main/data/material_data.json) (467 materials).
- I cross-checked them against the wiki's Cargo material table ([Special:CargoTables/Materials](https://noita.wiki.gg/wiki/Special:CargoTables/Materials), CargoExport JSON). All 94 colors present in both match, with 0 mismatches.
- Durability and hp ("hardness") come from the same Cargo data. "—" means the field is not defined there.

| material id (UI name) | wang_color | durability / hp | notes |
|---|---|---|---|
| air | FF000042 | — | explicit empty |
| rock_static (Rock) | FF353923 | 10 / 100000 | rendered color FF313B36 |
| rock_static_noedge | FF003345 | 10 / 200000 | rock without edge sprites |
| rock_hard (Dense Rock) | FF003344 | 10 / 200000 | |
| rock_hard_border (Extremely Dense Rock) | FF104344 | 12 / 200000 | biome wall material in Noita Arena "kasuron" |
| rock_static_grey | FF1244A4 | — | Noita Arena coalpit's main rock |
| rock_vault (Vault Rock) | FF003349 | 10 / 200000 | |
| rock_magic_gate (Magic Gate) | FFAB3347 | 12 / 400000 | |
| rock_static_cursed (Cursed Rock) | FF3F4D3E | 14 / 160000 | tag `[matter_eater_ignore_list]` |
| skullrock (Hell Rock) | FF00A344 | 14 / 200000 | |
| the_end (Hell Rock) | FF026C05 | 14 / 100000 | |
| templebrick_static (Brickwork, Holy Mountain) | FF786C42 | 14 / 1000000 | |
| templebrick_noedge_static | FF786C44 | 14 / 1000000 | |
| templebrick_thick_static | FF646C58 | 14 / 100000 | |
| templebrick_golden_static / templebrickdark_static | FFB07E13 / FF5B5047 | — | |
| templerock_static | FF6F5439 | 14 / 10000 | |
| templeslab_static | FF947059 | 10 / 100000 | |
| wizardstone (Odd Brickwork) | FF4C4356 | 10 / 120000 | |
| steel_static (Steel) | FF404041 | 12 / 130000 | |
| steel_static_strong (Dense Steel) | FF404A41 | 12 / 130000 | see conflict in Gaps |
| steel_static_unmeltable (Hardened Steel) | FF404F50 | 12 / 130000 | |
| steelpipe_static / steelsmoke_static | FF64C455 / FF646455 | — | |
| concrete_static | FF767677 | — / 30000 | |
| glass_static | FFA16065 | — / 30000 | |
| wood_static | FF413F24 | 10 / 2000 | burnable |
| sand_static ("Ground") | FF524F2D | 10 / 19000 | |
| coal_static | FF124444 | 10 / 25000 | |
| gold_static (Gold Vein) | FF4AAF41 | 10 / 2000 | |
| ice_static | FFCFF7C8 | — / 30000 | meltable |
| snow_static (Packed Snow) / snowrock_static | FFEBEBEC / FFDBDBDC | — / 1000 (snow_static) | |
| lavarock_static (Volcanic Rock) | FF5F2621 | — / 90000 | |
| meat_static | FF9A5149 | 9 / 10000 | |
| wood (box2d) | FF613E00 | 9 / 3000 | physics wood |
| wood_loose / wood_player_b2 / wood_prop / wood_wall | FF613E01 / FF613E02 / FF966400 / FF644600 | — | box2d |
| metal / metal_prop / metal_rust / metal_hard | FF3D2D3C / FF968800 / FF4D2D3C / FF3DF03C | — / 5000 (metal_hard) | box2d |
| steel (box2d) / aluminium | FF3B5D4B / FF3B5D3C | — | box2d |
| glass / glass_box2d / ice_glass | FFAEDDEE / FFFD4DAB / FFAEDDE3 | — / 200 (glass) | |
| rock_box2d / rock_box2d_hard | FF2D2DAC / FF2D6DBC | — / 14 / 100000 | box2d rock |
| brick (Brick Wall, box2d) / templebrick_box2d | FFB80900 / FF644620 | — / 4000 (brick) | |
| tnt_static / fuse | FFC1FFEE / FFEAAAAD | — | box2d explosives |
| water / water_static | 902F554C / A02F554D | — | paint #2F554C / #2F554D |
| lava | FFFF6000 | — | |
| oil | FF3B3B3C | — | |
| acid | 4B00FF12 | — | paint #00FF12 |
| poison / radioactive_liquid / blood / slime | 44B43CFF / 4400FF33 / AA830000 / 88B8376D | — | |
| alcohol / swamp / cement | 90D0FFE8 / 802F2F0A / FF808081 | — | |
| sand / soil | FFEBCD00 / FF36311E | — | powders |
| gunpowder / gunpowder_explosive / gunpowder_tnt / gunpowder_unstable | FF232324 / FFF7BB43 / FFF7BF43 / FF232373 | — | |
| coal (powder) / bone | FF505052 / FFE6E6FF | — | |
| snow (powder) / ice | FFF4F4F3 / FFCFCFF0 | — | |
| gold (powder) / brass / silver / copper | FFEBCD01 / FF4E5267 / FF4E5262 / FF4E5265 | 12 / 8000 (gold) | metal powders |
| fire / smoke / steam / acid_gas (Flammable Gas) | 7FFF6060 / 7F848485 / 7FC5C5FF / AF4EB815 | — | gas and fire |

No `metal_static` or `brass_static` exists in the extracted list. For a static metal look use `steel_static` or `steelpipe_static`; `brass` is a metal powder (`[sand_metal]`). — [material_data.json](https://github.com/Lymm37/noita-telescope/blob/main/data/material_data.json)

Noita Arena's own durable wall materials, all `CellDataChild _parent="rock_static"`, `hp="200000"`, `durability="120000"`:
- `rock_static_arena` `ff061a25`
- `rock_static_mountain` `ffebeaba`
- `rock_static_mountain_drain` `ffec34ab`
— [evaisa.arena/files/materials.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/materials.xml)

### Inferences
- The engine evidently matches material-image pixels on **RGB only**; the alpha byte of `wang_color` plays no part in lookup. Vanilla scenes and Noita Arena both write liquids with alpha-FF RGB, and RGB is unique for all but one material pair. A generator should look up by RGB and output fully opaque pixels.
- Practical color semantics in a material PNG:
  - `000042` writes air, so it clears terrain.
  - `000000` (and very likely alpha-0 pixels) means "leave whatever is already there".
  - `FFFFFF` fills with the biome's own material.
  - Any registered spawn color calls the biome script's function at that pixel's world position.
  To *reset* an arena by re-stamping, paint air explicitly rather than black. Coalpit does this: 382,827 px of explicit `FF000042`.
- Box2d-tagged materials, which have solid cell type, are what become physics bodies when painted into a scene. Static terrain materials are a different cell class: the extraction lists `rock_static`'s type as "liquid", and EW's world codec carries a "static liquid" flag. Use `*_static`/rock materials for walls and box2d materials only for things that should fall or be pushed.
- `load_even_if_duplicate=true` is likely needed to re-stamp the same file at the same coordinates. The game records loaded scenes in `world_pixel_scenes.bin`, presumably keyed by filename and position. Not verified.
- 512-px splicing matches the game's chunk streaming. Noita Arena still ships unspliced 896×688 single PNGs without problems, so a small single-screen arena does not need splicing.

### Gaps
- No official documentation was found for several behaviours:
  - `clean_area_before` (presumably clears the scene's rectangle before stamping) and `DEBUG_RELOAD_ME`
  - what happens when `skip_biome_checks=false` and the corners fall in different biomes (silently skipped?)
  - how unregistered unknown colors and semi-transparent pixels are treated
- The `.plz` format and `-splice_pixel_scene` arguments are undocumented. Search results suggest Noita's FastLZ container (8-byte size header and FastLZ data) is used for other binary files, but I found no confirmation for `.plz`.
- I did not read the vanilla `_pixel_scenes.xml` directly. Its structure is inferred from Apotheosis's modified copy and Noita Arena.
- I found no documented size limit for a single pixel scene.
- Durability data conflict: the wiki Cargo data gives `steel_static_strong` durability 12, but the Materials page's durability table lists "Dense Steel" at 13. — [Materials (wiki)](https://noita.wiki.gg/wiki/Materials)

---

## 2. Biome maps (`BIOME_MAP`, PNG vs Lua), the Lua biome-map API, `_biomes_all.xml`, biome XML structure, world dimensions and parallel worlds, total conversions

### Takeaway
The world is a biome map: each pixel is a 512×512 chunk, and each pixel color selects a biome XML listed in `data/biome/_biomes_all.xml`. You set the map with the magic number `BIOME_MAP`, pointing at a PNG or at a Lua script that builds the map with `BiomeMapSetSize/SetPixel/LoadImage`. Since April 2024 the vanilla default itself loads through `data/scripts/biome_map.lua`. For an arena mod, the proven setup is:
- a tiny Lua map filled with one custom "empty" biome color
- an empty `_pixel_scenes.xml`
- a per-arena pixel-scene XML loaded with `BiomeMapLoad_KeepPlayer`

### Cited Findings
- Lua biome-map API, verbatim. Most functions are "available if BIOME_MAP in magic_numbers.xml points to a lua file, in the context of that file":
  - `BiomeMapSetSize( width:int, height:int )`
  - `BiomeMapGetSize() -> width:int,height:int`: "if BIOME_MAP … points to a lua file returns that context, if not will return the biome_map size"
  - `BiomeMapSetPixel( x:int, y:int, color_int:int )`
  - `BiomeMapGetPixel( x:int, y:int ) -> color:int`
  - `BiomeMapConvertPixelFromUintToInt( color:int ) -> int`: "Swaps red and blue channels of 'color'. … E.g. if( BiomeMapGetPixel( x, y ) == BiomeMapConvertPixelFromUintToInt( 0xFF36D517 ) ) then print('hills') end"
  - `BiomeMapLoadImage( x:int, y:int, image_filename:string )`
  - `BiomeMapLoadImageCropped( x:int, y:int, image_filename:string, image_x:int, image_y:int, image_w:int, image_h:int )`
  - `BiomeMapGetVerticalPositionInsideBiome( x, y )`
  - `BiomeMapGetName( x = camera_x, y = camera_y ) -> name`
  - `DebugBiomeMapGetFilename( x, y ) -> string`
  — [lua_api_documentation.txt l.224–232, 339](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- Editing biome configs at init:
  - `BiomeSetValue` ("See the nightmare mod for an usage example")
  - `BiomeGetValue`, `BiomeObjectSetValue`, `BiomeVegetationSetValue`
  - `BiomeMaterialSetValue/GetValue` ("… MaterialComponents during initialization")
  — [lua_api_documentation.txt l.90–95](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- Ways to set `BIOME_MAP` (older default `data/biome_impl/biome_map.png`):
  - overwrite the file
  - set the magic number statically via `ModMagicNumbersFileAdd`, e.g. `<MagicNumbers BIOME_MAP="mods/yourmod/yourmap.png"></MagicNumbers>`
  - point it at a `.lua` file for dynamic or conditional loading
  Pitfalls:
  - only the first mod that sets `BIOME_MAP` takes effect
  - the last mod that writes `_biomes_all.xml` and other data files overwrites the others
  - Nightmare mode and NG+ override the map
  — [CN wiki biome guide](https://noita.wiki.gg/zh/wiki/Mod:%E5%88%B6%E4%BD%9C%E4%B8%80%E4%B8%AA%E8%87%AA%E5%AE%9A%E4%B9%89%E7%94%9F%E7%89%A9%E7%BE%A4%E7%B3%BB); [Horscht gist](https://gist.github.com/TheHorscht/1befe590a5777d82cbcfab01dd397a4a)
- Epilogue 2 (Apr 8 2024) release-note lines:
  - "Default biome map loads via 'data/scripts/biome_map.lua' (makes biome map multi-mod editing less of a hassle)"
  - "Added support for static_tile biomes, that are like wang biomes without randomization"
  — [Release Notes](https://noita.wiki.gg/wiki/Release_Notes)
- `_biomes_all.xml`:
  - Each `<Biome>` has `biome_filename`, `height_index` and `color`.
  - The game parses every entry whether or not its color is on the map, and every referenced file must exist or the game crashes.
  - Each biome XML must point to an existing `wang_template_file` and `lua_script`.
  - The world origin is horizontally at the map center and vertically at `biome_offset_y`.
  - Worked example: camera (1098, 824) → chunk (2, 1) → pixel (37, 15) on a 70×35 map with offset 14 → color `ffd57917` = coal mine.
  — [Horscht gist](https://gist.github.com/TheHorscht/1befe590a5777d82cbcfab01dd397a4a); [CN wiki](https://noita.wiki.gg/zh/wiki/Mod:%E5%88%B6%E4%BD%9C%E4%B8%80%E4%B8%AA%E8%87%AA%E5%AE%9A%E4%B9%89%E7%94%9F%E7%89%A9%E7%BE%A4%E7%B3%BB)
- Concrete `_biomes_all.xml` from an arena mod: `<BiomesToLoad biome_image_map="mods/evaisa.arena/files/biome/biome_map.png" biome_offset_y="14" >` with three `<Biome biome_filename="mods/evaisa.arena/files/biome/empty.xml" height_index="1" color="ffebaaaa" >` entries (empty, holy mountain, spectator). — [evaisa.arena/data/biome/_biomes_all.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/data/biome/_biomes_all.xml)
- Adding biomes at runtime: Noita Arena's init parses `data/biome/_biomes_all.xml` with nxml, appends `<Biome biome_filename=… height_index=… color=…/>` for each arena's `custom_biomes`, and writes it back with `ModTextFileSetContent`. — [evaisa.arena/init.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua)
- Biome XML fields (`<Biome><Topology …>`), selected:
  - identity and scripts: `name`; `lua_script` (default `data/scripts/biomes/NAME.lua`); `type` (0 standard, 1 bitmap)
  - generation: `wang_template_file`; `wang_map_width/height` (int, 256, range 1–512); `static_tile` ("blits wang_template_file directly, without Wang randomization"); `static_tile_bg_mask`; `static_tile_bg_mask_threshold`
  - background: `background_image`, `background_edge_*`, `background_use_neighbor`, `background_image_height` (225); `limit_background_image` (default true, "limits the background image to start at cave height")
  - edges: `noise_biome_edges`, `big_noise_biome_edges`, `fat_biome_edges`; `skip_edge_textures`
  - weather and look: `has_rain`; `color_grading_r/g/b/grayscale`; `gradient_sky_alpha_target_mod`, `rain_target_mod`, `fog_target_mod`, `sunset_alpha_target`
  - fog and lighting: `fog_of_war_type`; `coarse_map_inject_light` ("sets sky light propagation to 1")
  - enemies: `game_enemy_hp_scale`
  - audio: `audio_music_*`
  - `modifiers`, set via `BiomeObjectSetValue()` in `OnBiomeConfigLoaded()`
  — [Documentation: Biome](https://noita.wiki.gg/wiki/Documentation:_Biome)
- A working arena biome (Noita Arena coalpit):
  - `<Topology name="_EMPTY_" lua_script="mods/evaisa.arena/content/arenas/coalpit/arena.lua" mBiomeMaterialsFile="data/materials/biome_forest.xml" background_image="data/weather_gfx/background_excavationsite.png" limit_background_image="0" fat_biome_edges="0" noise_biome_edges="0" has_rain="0" >`
  - plus `<Materials name="wall"><MaterialComponent … material_index="1" material_max="100" material_min="-100" material_name="rock_static_grey" …/></Materials>`
  - Kasuron uses `material_name="rock_hard_border"`.
  - The lobby "empty" biome has `<Materials name="empty"></Materials>`.
  — [coalpit/coalpit.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/coalpit/coalpit.xml); [kasuron/Biome.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/kasuron/Biome.xml); [files/biome/empty.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/biome/empty.xml)
- static_tile biome example (experimental test arena, commented out of the map list):
  - `type="BIOME_WANG_TILE" static_tile="1" static_tile_bg_mask=".../potion_mimics_bg.png" wang_template_file=".../potion_mimics_fg.png" wang_map_width="153" wang_map_height="154" bitmap_filename="junk value"`
  - with a `<BitmapCaves …>` block
  — [test_static_tile/biome_mimics.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/test_static_tile/biome_mimics.xml); [content/data.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/data.lua)
- Lua map scripts used by arenas:
  - coalpit: `BiomeMapSetSize( 100, 100 )` and a loop `BiomeMapSetPixel( x, y, 0xff35f34a )`, the color of its custom biome entry "ff35f34a" — [coalpit/map.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/coalpit/map.lua)
  - hills: `BiomeMapSetSize( 70, 70 ) BiomeMapLoadImage(0, 0, "mods/evaisa.arena/content/arenas/hills/biome_map.png")` — [hills/map.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/hills/map.lua)
  - lobby, map_arena.lua: 100×100 of `0xffebaaaa` — [map_arena.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/world/map_arena.lua)
- Vanilla dimensions and constants:
  - Vanilla `biome_map.png` is 70×48 px; `biome_map_newgame_plus.png` and `biome_map_nightmare.png` are 64×48 (analysis of telescope copies). — [telescope data/biome_maps](https://github.com/Lymm37/noita-telescope/tree/main/data/biome_maps)
  - Telescope's world constants are `CHUNK_SIZE = 512`, `WORLD_CHUNK_CENTER_X = 35`, `WORLD_CHUNK_CENTER_Y = 14`, `WORLD_CHUNK_CENTER_X_NGP = 32`. — [telescope js/constants.js](https://github.com/Lymm37/noita-telescope/blob/main/js/constants.js)
- Parallel worlds:
  - `GetParallelWorldPosition( world_pos_x, world_pos_y ) -> x, y` "[x = 0 normal world, -1 is first west world, +1 is first east world, if y < 0 it is sky, if y > 0 it is hell ]" — [lua_api_documentation.txt l.87](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
  - EW computes the parallel-world offset as `hm_x = my_pw * BiomeMapGetSize() * 512`. — [EW pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)
- Debug and design magic numbers:
  - `DESIGN_PLAYER_START_POS_X/_Y` (default 227 / −85)
  - `WORLD_SEED` (0)
  - `BIOME_MAP`
  - `DEBUG_WANG`, `DEBUG_WANG_PATH`, `DEBUG_FULL_WANG_MAPS`, `DEBUG_LUA_LOG_BIOME_SPAWN_SCRIPTS`
  - Shift-F7 in debug reloads Wang tiles
  — [World generation (wiki staging)](https://noita.wiki.gg/wiki/User:NoitaArena/Staging/World_generation)
- A total-conversion style override (Noita Arena magic.xml):
  - `BIOME_MAP = "mods/evaisa.arena/files/scripts/world/map_arena.lua"`
  - `DESIGN_PLAYER_START_POS_X = "0"`, `DESIGN_PLAYER_START_POS_Y = "0"`
  - `DEBUG_FREE_CAMERA_SPEED = "0"`
  - `STREAMING_AUTOSAVE_PERIOD_SECONDS="268435456"`, `DEBUG_ENABLE_AUTOSAVE="0"`
  - `APPARITION_MIN_BONES_REQUIRED="2000000000"`
  - `VIRTUAL_RESOLUTION_X="427" VIRTUAL_RESOLUTION_Y="242"`, offsets −1/−1
  - `WORLD_SEED="1"`
  It is loaded with `ModMagicNumbersFileAdd("mods/evaisa.arena/files/magic.xml")`. — [files/magic.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/magic.xml); [init.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua)
- Multi-mod compatibility advice:
  - keep shared files (`_biomes_all.xml`, biome XMLs, wang templates, map loader) in `data/shared/ModName`
  - wrap spawns in `if ModIsEnabled("MyCoolMod") then … end`
  - extend Nightmare's map with `ModLuaFileAppend("mods/nightmare/files/biome_map.lua", …)`
  — [Horscht gist](https://gist.github.com/TheHorscht/1befe590a5777d82cbcfab01dd397a4a)

### Inferences
- World extent of the vanilla map:
  - 70 × 512 = 35,840 px wide, so x runs from about −17,920 to +17,920 with chunk column 35 at x=0.
  - 48 × 512 = 24,576 px tall, so with offset 14, y runs from about −7,168 to +17,408.
  - Parallel worlds repeat every `BiomeMapGetSize() * 512` px horizontally.
- For a PvP arena mod, the simplest world is a small Lua map (Noita Arena uses 100×100) filled with one custom biome. That biome should have:
  - `noise_biome_edges="0"` and `fat_biome_edges="0"`
  - `has_rain="0"`
  - a `lua_script` that registers the arena's spawn colors
  - an empty or durable `Materials` fill
  With a single biome, biome checks and edge noise are irrelevant, and `skip_biome_checks` can stay 0.
- The `color` attribute belongs in `_biomes_all.xml`, not in the biome's Topology. The biome-map pixel must equal that ARGB value; Noita Arena passes the same `0xffRRGGBB` literal to `BiomeMapSetPixel`. `BiomeMapGetPixel` results have R and B swapped, so use `BiomeMapConvertPixelFromUintToInt` when comparing.
- Because the default map now loads via `data/scripts/biome_map.lua`, a mod that only wants to add an arena region to the vanilla world can `ModLuaFileAppend` that script instead of taking over `BIOME_MAP`. This is inferred from the release note and not tested.

### Gaps
- I did not inspect the current vanilla `data/scripts/biome_map.lua` or `_biomes_all.xml` text.
- The `mBiomeMaterialsFile` Topology attribute (used by Noita Arena) is not in the wiki's Biome documentation.
- The exact meaning of `height_index` and of the `Materials`/`MaterialComponent` fields (material_index, material_min/max) is undocumented in the sources found.
- What a Topology with no `wang_template_file` generates (empty air vs. filled with the Materials list) is not stated anywhere I found. The Horscht guide says both `wang_template_file` and `lua_script` must exist, yet Noita Arena's arena biomes omit `wang_template_file`.

---

## 3. `BiomeMapLoad_KeepPlayer` and techniques to load/reset arenas between rounds

### Takeaway
`BiomeMapLoad_KeepPlayer(filename, pixel_scenes = "data/biome/_pixel_scenes.xml")` regenerates the world from a new biome map (PNG or Lua) plus a pixel-scene XML while keeping the player. New Game+ uses it, and Noita Arena calls it at every lobby↔arena transition, so each round starts on freshly generated terrain. Community guides call it occasionally crash-prone. Lighter alternatives:
- re-stamping a pixel scene with `load_even_if_duplicate` and explicit air
- loading a fresh copy at new coordinates
- material conversion for limited cases

### Cited Findings
- Signatures:
  - `BiomeMapLoad_KeepPlayer( filename:string, pixel_scenes:string = "data/biome/_pixel_scenes.xml" )`
  - `BiomeMapLoad( filename:string )` "[Deprecated. Might trigger various bugs. Use BiomeMapLoad_KeepPlayer() instead.]"
  — [lua_api_documentation.txt l.88–89](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- New Game+ calls `BiomeMapLoad_KeepPlayer` from `data/scripts/newgame_plus.lua` (line 71). The Horscht guide says it "can reload the world with different pixel scenes" but found it "unreliable and sometimes crashy". — [Horscht gist](https://gist.github.com/TheHorscht/1befe590a5777d82cbcfab01dd397a4a); [CN wiki](https://noita.wiki.gg/zh/wiki/Mod:%E5%88%B6%E4%BD%9C%E4%B8%80%E4%B8%AA%E8%87%AA%E5%AE%9A%E4%B9%89%E7%94%9F%E7%89%A9%E7%BE%A4%E7%B3%BB)
- Noita Arena's round flow:
  - arena: `if(arena.pixel_scenes ~= nil)then BiomeMapLoad_KeepPlayer(arena.biome_map, arena.pixel_scenes) else BiomeMapLoad_KeepPlayer(arena.biome_map, "data/biome/_pixel_scenes.xml") end`, then `data.current_arena:load(lobby, data)`
  - lobby/shop: `BiomeMapLoad_KeepPlayer("mods/evaisa.arena/files/scripts/world/map_lobby.lua", "mods/evaisa.arena/files/biome/pixelscenes/temple.xml")`, or `temple_itemshop.xml`, or `map_lobby_spectator.lua` for spectators
  — [gameplay.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua)
  - on stop: `BiomeMapLoad_KeepPlayer("mods/evaisa.arena/files/scripts/world/map_arena.lua")` — [main.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/main.lua)
- Noita Arena's post-load streaming procedure:
  1. Create an entity with `StreamingKeepAliveComponent` and a `HitboxComponent` sized to ±`zone_size`.
  2. Wait 30 frames.
  3. Collect `spawn_point` entities.
  4. Check `DoesWorldExistAt(x - 100, y - 100, x + 100, y + 100)`.
  5. While the area is not loaded, move the camera with `GameSetCameraPos` (randomly within ±zone_size every 10th frame) to force streaming.
  6. Place the player.
  — [gameplay.lua ArenaUpdate](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua)
- Material conversion APIs:
  - `ConvertMaterialEverywhere( material_from_type, material_to_type )` "Converts 'material_from' to 'material_to' everwhere in the game world, replaces … in the material (CellData) global table … Every call will add a new entry to WorldStateComponent which serializes these changes, so please call sparingly. The material conversion will be spread over multiple frames."
  - `ConvertMaterialOnAreaInstantly( area_x, area_y, area_w, area_h, material_from_type, material_to_type, trim_box2d:bool, update_edge_graphics_dummy:bool )`
  — [lua_api_documentation.txt l.342–343](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
  - `WorldStateComponent.changed_materials`: "pairs of materials changed via ConvertMaterialEverywhere()" — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt)
- Chunk persistence and regeneration: chunk terrain is saved in `world_[x]_[y].png_petri`, and "The randomly generated terrain will be regenerated the next time you attempt to load the chunk" if the file is deleted. — [save guide](https://noita.wiki.gg/wiki/Steam_cloud)
- Cleanup helpers:
  - `PhysicsBodyIDQueryBodies( min_x, min_y, max_x, max_y, include_static_bodies = false, … )`
  - `PhysicsRemoveJoints(…)`
  - `RemovePixelSceneBackgroundSprites( x_min, y_min, x_max, y_max )`
  - `EntityGetInRadius(WithTag)`
  — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- Entangled Worlds' PvP does not reset terrain. Each "floor" it teleports every player to a random 512-px chunk inside a per-biome rectangle list (`chunks_by_floor`, 22 regions such as Mines, Coal Pits, Vault, The Work), using a seed derived from the peer id. Between floors it uses Holy Mountain y-coordinates (`hm_ys = 1336, 2872, 4920, 6456, 8504, 10552`). — [EW pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)

### Inferences
Reset options, ranked for a rounds-based PvP mod:
1. **BiomeMapLoad_KeepPlayer per round**, the Noita Arena method. It gives a fully fresh world, but it is heavy and needs the streaming/wait logic above. Its interaction with Entangled Worlds is unknown: EW tracks `world_num` and continuously syncs chunks, so a mid-session world reload is a risk until tested.
2. **Re-stamp the arena** with `LoadPixelScene(..., load_even_if_duplicate=true)` over the same rectangle:
   - The material PNG must paint every cell, using air `000042` wherever the arena should be empty, because black means "leave existing".
   - Before stamping, kill loose entities and props, remove physics bodies (`PhysicsBodyIDQueryBodies` → `EntityKill`) and clear backgrounds (`RemovePixelSceneBackgroundSprites`).
   - Liquids and powders left outside the painted rectangle stay behind.
3. **Fresh copy at new coordinates each round**, for example offset by several 512-px chunks, then teleport everyone. This sidesteps dedup and leftover debris. The world grows and old chunks get unloaded/saved, so disabling autosave as Noita Arena does reduces disk churn.
4. **Area conversion** (`ConvertMaterialOnAreaInstantly`) suits only special cases, such as turning spilled liquids to air. It cannot rebuild destroyed walls. Avoid `ConvertMaterialEverywhere` for resets because it is global, persistent and accumulates in WorldStateComponent.

### Gaps
- No official description of what `BiomeMapLoad_KeepPlayer` keeps or destroys: other entities, network-synced players, physics bodies, the pixel-scene registry.
- No information on its crash conditions.
- No test of it under Entangled Worlds.
- The exact dedup key for `load_even_if_duplicate` is undocumented.

---

## 4. Wang tiles (template format and color codes, `wang_gen.exe`), how biomes use them, and biome Lua spawn functions

### Takeaway
Procedural biome terrain comes from stb "herringbone" Wang-tile templates, referenced by `wang_template_file` in a biome's Topology. Template pixels are:
- material `wang_color`s
- biome-material grays/white
- spawn-function colors that call the biome's Lua functions

`wang_gen.exe` creates and inspects templates. For hand-made PvP arenas, Wang tiles are unnecessary: use pixel scenes, or `static_tile` biomes for fixed layouts.

### Cited Findings
- Generation pipeline:
  1. The biome map assigns chunks to biomes.
  2. Terrain is generated from Wang tiles, cropped to the biome and path-tested; if no path is found it regenerates "numerous times" before forcing an unsolvable level (only a warning).
  3. The finished map is stored and converted to materials when the player arrives.
  4. Pixel scenes are added to the rendered biome.
- The tiles are corner-based herringbone Wang tiles (stb_herringbone_wang_tile) with 4 corner types and 6 edge types, configurable color counts, and format data stored in the 3 top-right pixels.
- `wang_gen.exe` usage:
  - `wang_gen.exe {outfile} c {sidelen} {c0} {c1} {c2} {c3} [{vx} {vy}]` creates a template.
  - `wang_gen.exe data\wang_tiles\coalmine.png i` prints info: `is_corner: 1`, `short_side_len: 13`, `num_color[0–3]: 1, 2, 1, 2`, `num_vary_x/y: 3, 3`.
  - `wang_gen.exe data\wang_tiles\coalmine.png c 13 1 2 1 2 3 3` reproduces that template.
  — [World generation (wiki staging)](https://noita.wiki.gg/wiki/User:NoitaArena/Staging/World_generation)
- The tool is `tools_modding\wang_gen.exe` (2,909,770 bytes, dated 2025-10-09), shipped alongside the docs. I did not run it. — [local tools_modding folder](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/)
- stb template format (the library Noita uses):
  - "It stores a binary description of the tile sizes & constraints in a few pixels."
  - The loader reads 9 header bytes from the last 3 RGB pixels of the first row, XOR'd with `i*55`; `header[7] == 0xc0` means corner type.
  - Corner type: `num_color[0..3], num_vary_x, num_vary_y, short_side_len`; edge type: `num_color[0..5], num_vary_x, num_vary_y, short_side_len`.
  - Tiles are 2n×n rectangles ("rectangles is 2n x n, n = short_side_len"); legal color counts are 1..4 for corners and 1..8 for edges.
  — [stb_herringbone_wang_tile.h](https://github.com/nothings/stb/blob/master/stb_herringbone_wang_tile.h)
- Color meaning in templates:
  - grey shades are filled with the materials listed in the biome XML's `<Materials>`
  - other colors place their material directly via `wang_color`
  - colors listed in `data/scripts/wang_scripts.csv` (example row `ffffd171,spawn_orb,-1,-1,-1,-1`) or registered with `RegisterSpawnFunction(0xffabcdef, "my_function_name")` call that function
  - `RegisterSpawnFunction(0xffffeedd, "init")` needs no pixel and runs each time a biome chunk loads
  - `data/scripts/biome_scripts.lua` supplies defaults via `dofile_once`
  - a missing function errors in `noita_dev.exe` but does not crash
  — [CN wiki biome guide](https://noita.wiki.gg/zh/wiki/Mod:%E5%88%B6%E4%BD%9C%E4%B8%80%E4%B8%AA%E8%87%AA%E5%AE%9A%E4%B9%89%E7%94%9F%E7%89%A9%E7%BE%A4%E7%B3%BB); [Horscht gist](https://gist.github.com/TheHorscht/1befe590a5777d82cbcfab01dd397a4a)
- Random pixel scenes in Wang biomes:
  - Insert entries into `g_pixel_scene_01` (vertical) or `g_pixel_scene_02` (horizontal) with `prob` (0–1000), `material_file`, `visual_file`, `background_file`, `is_unique`.
  - Hook them in with `ModLuaFileAppend(biome_script, your_script)`.
  - Press **T** in dev mode to spawn a scene for testing.
  — [CN wiki biome guide](https://noita.wiki.gg/zh/wiki/Mod:%E5%88%B6%E4%BD%9C%E4%B8%80%E4%B8%AA%E8%87%AA%E5%AE%9A%E4%B9%89%E7%94%9F%E7%89%A9%E7%BE%A4%E7%B3%BB)
- Spawn colors from `wang_scripts.csv`, read from EW's patched copy. EW only prefixes some names with `ew_detour_`; the names below are de-prefixed:

  | color | function |
  |---|---|
  | `ffff0000` | spawn_small_enemies |
  | `ff800000` | spawn_big_enemies |
  | `ff00ff00` | spawn_items |
  | `ffc88d1a`, `ffc88000`, `ffc80040` | spawn_props, spawn_props2, spawn_props3 |
  | `ffffff00` | spawn_lamp |
  | `ffff0aff` | load_pixel_scene |
  | `ffff0080` | load_pixel_scene2 |
  | `ffff8000`, `ffc84040`, `ff804040` | spawn_unique_enemy(2/3) |
  | `ff96c850` | spawn_ghostlamp |
  | `ff60a064` | spawn_candles |
  | `ff50a000` | spawn_potion_altar |
  | `ffbca0f0` | spawn_potions |
  | `ff00ff5a` | spawn_apparition |
  | `ff78ffff` | spawn_heart |
  | `ff50a0f0` | spawn_wands (row values `-3,-3,-4,-4`) |
  | `ffbf26a6` | spawn_portal |
  | `ff04a977` | spawn_end_portal |
  | `ffffd171` | spawn_orb |
  | `ffffd181` | spawn_perk |
  | `ffffff81` | spawn_all_perks |
  | `ffc7eb28` | spawn_wand_trap |
  | `ff6b4f9b` | spawn_moon |
  | `ffd7b3e8` | spawn_collapse |

  — [EW wang_scripts.csv](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/wang_hooks/wang_scripts.csv)
- Spawn functions receive `(x, y, w, h, is_open_path)`; EW's generated detours forward exactly these five arguments. — [EW wang_hooks.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/wang_hooks/wang_hooks.lua)
- Biome Topology Wang fields:
  - `wang_template_file`; `wang_map_width/height` (256 default, range 1–512)
  - `static_tile` "blits `wang_template_file` directly, without Wang randomization"; `static_tile_bg_mask` is the "mask for the background visibility shader"
  — [Documentation: Biome](https://noita.wiki.gg/wiki/Documentation:_Biome)
- Scale: Noita Telescope models Wang output with `TILE_SIZE = 10`, `TILE_SCALE_RATIO = CHUNK_SIZE / TILE_SIZE`. — [telescope js/constants.js](https://github.com/Lymm37/noita-telescope/blob/main/js/constants.js)
- Tools:
  - Horscht's NoitaWangTiler, a web-based Wang tile previewer — [Modding: Useful Tools](https://noita.wiki.gg/wiki/Modding:_Useful_Tools); [NoitaWangTiler](https://thehorscht.github.io/NoitaWangTiler/)
  - Telescope ships a JS herringbone implementation (`js/stbhw.js`) and tile generator — [telescope js](https://github.com/Lymm37/noita-telescope/tree/main/js)

### Inferences
- One template pixel appears to be about 10×10 world pixels, judging by Telescope's `TILE_SIZE = 10` emulation. Wang templates are therefore far too coarse for hand-tuned PvP geometry; use pixel scenes, which are 1:1 with world pixels.
- A `static_tile="1"` biome lets you ship a fixed full-size layout as `wang_template_file`, with no randomization, plus a background mask. It is an alternative to pixel scenes, though Noita Arena's test of it is commented out.
- When writing your own templates, never touch the top-right 3 header pixels. Generate the blank template with `wang_gen.exe` (or stb's `stbhw_make_template`) and paint inside the tile cells only.

### Gaps
- The meaning of the four numeric columns in `wang_scripts.csv` (`-1,-1,-1,-1`; spawn_wands `-3,-3,-4,-4`) is not documented in the sources found.
- The exact gray-to-`material_index` mapping is not documented.
- `wang_gen.exe` usage comes only from the wiki staging page, not from the tool itself, which was not run.

---

## 5. Arena-specific concerns: indestructible boundaries, digging out, out-of-bounds/kill zones, lighting/fog/sky/background, camera and on-screen size, physics props, spawn points, hazards and performance

### Takeaway
No vanilla material is documented as truly indestructible. The highest durability tier is 14 (Brickwork, Hell Rock, Cursed Rock). Noita Arena therefore defines custom wall materials with `durability="120000"` and `hp="200000"`, and backs them up with out-of-zone damage around (0,0) and a damage floor. One screen shows about 427×242 world px (default virtual resolution). Lighting and fog of war can be shaped per entity (LightComponent, fog-of-war holes and removers) or disabled globally by patching `post_final.frag` constants.

### Cited Findings
- Durability and hardness rules:
  - "If a material's durability exceeds this value, the projectile or explosion will not damage or destroy it"
  - each pixel has an HP ("hardness") value
  - the durability table tops out at 12 (Extremely Dense Rock, Steel), 13 (Dense Steel) and 14 (Brickwork, Cursed Rock)
  - the spell column lists Nuke/Holy Bomb at 12 and Luminous Drill/Glowing Lance/Plasma Cutter at 14
  — [Materials (wiki)](https://noita.wiki.gg/wiki/Materials)
- Highest durabilities in the wiki Cargo data (CargoExport analysis):
  - gem_box2d_darksun/yellow_sun: 16
  - gem_box2d_red_float: 15
  - templebrick_static, templebrick_noedge_static, templebrick_thick_static, templerock_static, the_end, skullrock, rock_static_cursed, rock_box2d_hard: 14
  - rock_hard_border, rock_magic_gate, steel_static: 12
  — [Special:CargoTables/Materials](https://noita.wiki.gg/wiki/Special:CargoTables/Materials)
- Noita Arena's custom wall: `<CellDataChild _parent="rock_static" _inherit_reactions="0" tags="[static],[alchemy],[solid],[earth]" name="rock_static_arena" ui_name="$arena_material_wall" wang_color="ff061a25" hp="200000" durability="120000" …>`, with `<Graphics texture_file="data/materials_gfx/rock.png" color="ff313b36" …>` and rock edge sprites. Custom materials are registered with `ModMaterialsFileAdd("mods/evaisa.arena/files/materials.xml")`. — [files/materials.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/materials.xml); [init.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua)
- Cell eaters and related tags:
  - `CellEaterComponent` has `ignored_material` and `ignored_material_tag` ("if set, will not eat any materials with this tag"); `BlackHoleComponent` has only `radius`, `particle_attractor_force`, `damage_probability`, `damage_amount` (no durability field) — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt)
  - Vanilla materials carry tags `[matter_eater_ignore_list]` (rock_static_cursed, poop_box2d_hard) and `[sunbaby_ignore_list]` (rock_box2d_hard) — [material_data.json](https://github.com/Lymm37/noita-telescope/blob/main/data/material_data.json)
  - `LooseGroundComponent.max_durability`: "if material durability > max_durability, it is not loosened" — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt)
- Kill zones (Noita Arena):
  - Each arena declares `zone_size` ("size of damage zone, should be max distance from 0, 0 players can travel") and `zone_floor` ("damage floor, if player falls below this they die"). — [content/data.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/data.lua)
  - `DamageZoneCheck` applies `EntityInflictDamage(v, max_hp*(distance - max_distance)/distance_cap + 0.04, "DAMAGE_HEALING", "Out of bounds", …)` when distance from (0,0) exceeds the zone.
  - `DamageFloorCheck` does the same with `"DAMAGE_FALL"` when `y >= depth`.
  - Zone modes are "static", "shrinking_Linear", "shrinking_step" (`zone_time` default 120 s, `zone_steps` 6).
  — [gameplay.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua)
  - The README advertises "A death zone to keep people from flying off into space. (Can be made to move over time …)". — [README](https://github.com/EvaisaDev/noita-arena/blob/main/README.md)
- Lighting and fog of war:
  - `LightComponent`: radius ("in world pixels"), r/g/b, offset, blinking_freq
  - `SpriteComponent.fog_of_war_hole`: "if 1, the alpha channel of this texture punctures a hole in the fog of war"
  - `FogOfWarRadiusComponent.radius`: 256, "the default player has"
  - `FogOfWarRemoverComponent.radius`: 140
  - `WorldStateComponent.open_fog_of_war_everywhere` (LensValue<bool>): "same as the trailer mode, open fog of war everywhere"
  - WorldStateComponent `rain` (cloud cover), `fog`, `time`, `time_dt`
  — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt)
- Global shader switches: noita-mapcap patches `data/shaders/post_final.frag` constants via `ModTextFileSetContent`, including `ENABLE_LIGHTING = false`, `ENABLE_FOG_OF_WAR = false`, `ENABLE_REFRACTION`, `ENABLE_GLOW`, `ENABLE_GAMMA_CORRECTION`, and `FOG_FOREGROUND`/`FOG_BACKGROUND`(`_NIGHT`). It sets magic number `DRAW_PARALLAX_BACKGROUND="0"` to hide the sky/parallax background. — [noita-mapcap modification.lua](https://github.com/Dadido3/noita-mapcap/blob/HEAD/files/modification.lua); [magic-numbers/no-ui.xml](https://github.com/Dadido3/noita-mapcap/blob/HEAD/files/magic-numbers/no-ui.xml)
- How Noita Arena maps handle sky and light:
  - per-arena `update` sets `ComponentSetValue2(world_state_component, "time", 0)` and `"time_dt", 0` (freezes day/night)
  - biome XMLs set `has_rain="0"` and a `background_image`
  - "stadium" places `LightComponent` entities with an additive, emissive fog-hole sprite from spawn colors
  - custom skies use the Noita Parallax library (`parallax_textures`, `parallax_layers`; "going past 8 will cause the shaders to fail o[n] intel Xe graphics cards")
  — [content/data.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/data.lua); [stadium/entities/light_hole_small.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/stadium/entities/light_hole_small.xml); [stadium/arena.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/stadium/arena.lua); [noita-parallax](https://github.com/alex-3141/noita-parallax)
- Biome-level sky and fog knobs: `gradient_sky_alpha_target_mod`, `rain_target_mod`, `fog_target_mod`, `sunset_alpha_target`, `fog_of_war_type`, `coarse_map_inject_light`, `color_grading_*`. — [Documentation: Biome](https://noita.wiki.gg/wiki/Documentation:_Biome)
- Camera and on-screen size:
  - noita-mapcap's "reset to default" values are `VIRTUAL_RESOLUTION_X="427"`, `VIRTUAL_RESOLUTION_Y="242"`, `GRID_RENDER_BORDER="2"`, `VIRTUAL_RESOLUTION_OFFSET_X/Y="-1"`, with config `internal_size_w/h = 1280/720`. — [noita-mapcap modification.lua](https://github.com/Dadido3/noita-mapcap/blob/HEAD/files/modification.lua)
  - Noita Arena pins the same values, with the comment "Overwriting virtual resolution as changes to this can break stuff." — [files/magic.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/magic.xml)
  - Camera API: `GameSetCameraPos(x, y)`, `GameSetCameraFree(is_free)`, `GameGetCameraBounds() -> x,y,w,h` ("may not be 100% pixel perfect"). — [lua_api_documentation.txt l.116–119](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- Physics props:
  - Single body (kasuron wheel): `<Base file="data/entities/base_item_physics.xml"><PhysicsImageShapeComponent image_file=".../wheel.png" material="metal_prop"/><PhysicsBodyComponent angular_damping="0.01" gridworld_box2d="0" linear_damping="0.1" force_add_update_areas="1" …/></Base><PhysicsJointComponent nail_to_wall="1" … mMotorEnabled="1" mMotorSpeed="2" mMaxMotorTorque="50000"/>`
  - Multi-body (foundry minecart): `PhysicsBodyComponent uid="1..3"` plus `PhysicsImageShapeComponent body_id`, joined by `PhysicsJointComponent body1_id/body2_id`
  - Both include a `CameraBoundComponent` with a raised `distance`
  — [kasuron/entities/physics_wheel.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/kasuron/entities/physics_wheel.xml); [foundry/entities/physics_minecart.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/foundry/entities/physics_minecart.xml)
  - `CameraBoundComponent`: "If enabled, kills this component if it's outside the camera distance", `distance` 250 default, `max_count` 10.
  - `PhysicsBodyComponent`: `is_static`, `auto_clean` ("the simulation might destroy this body if it's hidden under sand"), `hax_wait_till_pixel_scenes_loaded`.
  — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt)
- Spawn points:
  - API: `SetPlayerSpawnLocation( x, y )`; `WorldStateComponent.player_spawn_location` (vec2) — [lua_api_documentation.txt l.158](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt); [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt)
  - Noita Arena's method:
    1. Gather `EntityGetWithTag("spawn_point")`.
    2. Sort by x, then y.
    3. Shuffle with seed `rounds * 62362`.
    4. Pick by player index.
    5. Fall back to the arena's `spawn_points` table (or function), then to (0,0).
  — [gameplay.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua)
- Hazards in shipped arenas:
  - foundry paints 19,437 px of lava `FFFF6000` and some oil (analysis)
  - lava_bowl registers colors that spawn "lava_annihilation_spell" entities (`lava_removal*`) at fixed points
  — [foundry/materials.png](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/foundry/materials.png); [lava_bowl/arena.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/lava_bowl/arena.lua)

### Inferences
- **Boundary recipe:**
  - Ring the arena with a custom `CellDataChild` of `rock_static` that has very high `durability` and `hp`, as Noita Arena does.
  - Also give it `[matter_eater_ignore_list]` and `[sunbaby_ignore_list]` tags, mirroring how vanilla marks special materials, and use `_inherit_reactions="0"` so acid and lava reactions don't eat it.
  - Make the biome's fill material the same hard material, or use an `_EMPTY_` biome so nothing surrounds the scene.
  - Add a Noita Arena-style radius and floor damage check as a backstop against teleports, black holes and polymorph tricks.
- **Single-screen sizing:** at 427×242 visible world px, a true one-screen arena is about 400×230 px of playable space. To keep it fully visible, lock the camera with `GameSetCameraFree(true)` plus `GameSetCameraPos(center)`. Noita Arena's 896×688 maps are about 2.1 × 2.8 screens, with a follow camera.
- **Lighting choices:** a well-lit PvP arena can disable fog of war and lighting globally via `post_final.frag` constants, as noita-mapcap does. A gentler option keeps the vanilla look and adds `LightComponent` entities or `fog_of_war_hole` sprites at spawn colors, as the stadium arena does.
- **Performance and sync cost:** static materials are cheap. Large liquid and powder bodies (lava pools, oil, gunpowder), fire, and many Box2D bodies cost simulation time and, under Entangled Worlds, bandwidth, because every changed 128-px area is re-sent. Keep hazards small, or use static variants such as `water_static` where flow isn't needed.
- **Props:** for physics props spawned by spawn colors, raise `CameraBoundComponent.distance`, or remove the component, so props are not frozen or despawned at the default 250 px from the camera.

### Gaps
- No source confirmed which spells can or cannot break durability-14 brickwork, or whether black holes and Matter Eater respect `durability` at all. BlackHoleComponent has no durability field.
- The value of `fog_of_war_type` enum options is undocumented here.
- No measurements of the performance cost of specific hazards were found.

---

## 6. Evaisa's Noita Arena map definitions (layout, metadata, third-party maps) and how Entangled Worlds' world sync interacts with pixel scenes and custom maps

### Takeaway
Noita Arena (EvaisaDev/noita-arena, built on the Noita Online framework) defines each map as a Lua table in a global `arena_list`. Each table points to:
- a Lua biome map
- a pixel-scene XML
- custom biome entries
- spawn points (pixels tagged `spawn_point`), `zone_size`/`zone_floor`, and optional parallax, materials and callbacks

Map packs can append to `arena_list`. All players need identical lists, because a content hash includes map ids.

Entangled Worlds (EW) syncs terrain as material runs in 128×128 areas around each player. It does not sync physics-body cells, pixel colors from visual files, or (currently) `LoadPixelScene` calls. Its PvP mode reuses vanilla biomes rather than custom arenas.

### Cited Findings
**Noita Arena**
- Workshop and dependency:
  - Workshop item 3035468502 "requires Noita Online to function" and lists "Custom map support".
  - At fetch time the page showed a notice that the item "has been removed from the community because it violates Steam Community & Content Guidelines".
  - Source is on GitHub.
  — [Steam Workshop: Noita Arena](https://steamcommunity.com/sharedfiles/filedetails/?id=3035468502); [GitHub EvaisaDev/noita-arena](https://github.com/EvaisaDev/noita-arena)
- Map definition fields, with the source comments:
  - identity: `id`, `name`, `description`, `credits`, `thumbnail`, `frame`
  - world: `biome_map` (Lua map), `pixel_scenes` (scene XML), `custom_biomes = {{ biome_filename=…, height_index="1", color="ff35f34a" }}`
  - spawns: `spawn_points = {{x = 0, y = 0}}` ("optional, can also use spawn pixels, 0,0 is there as a backup in case spawn pixels fail somehow"; may also be a function)
  - zones: `zone_size = 600`, `zone_floor = 400`
  - sky: `parallax_textures`, `parallax_layers`
  - callbacks: `init(self)` ("called when the gamemode is loaded"), `load(self, lobby, data)` ("called when the arena is loaded"), `unload(self, lobby, data)`, `update(self, lobby, data)` ("Ran every frame while in the arena")
  - optional `custom_materials`, built into a generated materials XML at init
  — [content/data.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/data.lua); [init.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua)
- Folder layout per map, `content/arenas/<id>/`: `map.lua`, `scenes.xml` (or `arena_scenes.xml`), `materials.png`, `overlay.png` (colors), `background.png`, a biome XML, `arena.lua` (biome script with `RegisterSpawnFunction`s), `thumbnail.png`, `entities/`, and sometimes `.psd` sources or `spliced/`. Shipped maps: biomes, bureon, coalpit, foundry, hills, kasuron, lava_bowl, mimic_temple, original, remnant, skylands, spoop, stadium, tower, tryon (plus city_test and test_static_tile assets). — [noita-arena content/arenas](https://github.com/EvaisaDev/noita-arena/tree/main/evaisa.arena/content/arenas)
- Third-party append pattern: `kasuron/data_append.lua` builds a `maps` table and runs `for k, v in ipairs(maps)do table.insert(arena_list, v) end`. — [kasuron/data_append.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/kasuron/data_append.lua)
- Loading of the map list:
  - init.lua loads the list with `dofile("mods/evaisa.arena/content/data.lua")` — [init.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua)
  - `ModLuaFileAppend` "basically calls dofile(from_filename) at the end of 'to_filename'" — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- The lobby content hash sums `string.bytes(map.id)` over all maps (main.lua l.419). Mismatches trigger the "content mismatch" flow. — [main.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/main.lua)
- Loading, spawns and zone logic: see sections 3 and 5 — [gameplay.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua)
- Evaisa's separate web "noita-map-maker" is a map designer "designed specifically for the pixelscene grid world of my Golf mod". It is HTML/JS, "very basic right now", and does not document its outputs. — [EvaisaDev/noita-map-maker](https://github.com/EvaisaDev/noita-map-maker)

**Entangled Worlds (local install, `mods/quant.ew`)**
- World sync encoding:
  - `CHUNK_SIZE = 128`
  - Each update the client encodes its current 128-px chunk, then rings of neighbours: ring 1 (8 chunks) on a fast cadence, ring 2 every 4×interval, ring 3 only at priority 0. The interval comes from `ModSettingGet("quant.ew.world_sync")`, default 4 frames.
  - It sends only if `DoesWorldExistAt(...)` is true for that chunk.
  — [world_sync.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/world_sync/world_sync.lua)
- The encoded format is runs of `{uint16 length; int16 material; uint8 flags}` with `LIQUID_FLAG_STATIC`.
- Decoding:
  - skips any cell whose type is `CELL_TYPE_SOLID` (Box2D body pixels)
  - skips material ids above the local `last_material_id`
  - otherwise `remove_cell` and then `construct_cell(grid_world, x, y, mat_ptr, nil)` for differing cells
  - comment: "This can happen when the material texture has a transparent pixel at the given coordinate"
  — [world.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/world_sync/world.lua)
- Consistency checks: peers compare game mode, `StatsGetValue("world_seed")` and `world_num`. On a `world_num` mismatch EW prints "world sync stops from this". — [player_sync.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/player_sync.lua)
- Wang hooks:
  - At late init EW parses `data/biome/_biomes_all.xml` and each biome's Topology `lua_script`, then rewrites `RegisterSpawnFunction(color, "name")` only for allow-listed vanilla names (spawn_crate, spawn_statue, spawn_wheel…). Each `(fn, x, y)` then runs once across peers via unique flags `"wspwn_" .. fn .. "_" .. x .. "_" .. y`.
  - Names not in the list, such as a custom `spawn_point`, are left unpatched.
  - A `LoadPixelScene` override that would broadcast calls (`CrossCall("ew_sync_pixel_scene", …)`) exists, but its `dofile_once(...synced_pixel_scenes.lua)` injection is commented out.
  — [wang_hooks.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/wang_hooks/wang_hooks.lua); [synced_pixel_scenes.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/wang_hooks/synced_pixel_scenes.lua)
- Other EW systems:
  - `gen_sync` makes shop-item generation host-authoritative (`generate_shop_item`/`generate_shop_wand`, flags `spwn_<fn>_<x>_<y>`) — [gen_sync.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/gen_sync/gen_sync.lua)
  - `files/system/map` only draws other players on the in-game spatial-awareness "map" perk; it is not a world-map system — [map.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/map/map.lua)
  - EW's own magic numbers only set logging flags and leave `BIOME_MAP` alone; its mod.xml requests `request_no_api_restrictions="1"` — [files/magic_numbers.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/magic_numbers.xml); [mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/mod.xml)
- EW PvP: the `pvp` system loads only when `ctx.proxy_opt.pvp` is set. It teleports players to random chunks of vanilla biomes and carves an arrival hole with `tp.png`; there are no custom arenas. — [init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua); [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)

### Inferences
- **Custom arenas on EW.** Every peer must run the identical mod set and material list, since ids are positional (`CellFactory` index) and ids above `last_material_id` are dropped. Every peer must load the same arena files at the same coordinates.
  - Destruction will replicate through world sync.
  - Visual-PNG recoloring will not: remote reconstructed cells get default material texture colors. Arenas whose look depends heavily on `colors_filename` will look different on remote peers after edits.
  - Physics-body pixels (`CELL_TYPE_SOLID`) are not synced as terrain. Box2D props need EW entity sync (or should be avoided) in a PvP arena.
- **Spawn functions under EW.** Custom-named spawn functions (`spawn_point`, lamps and so on) run locally on every peer. That suits markers, but physics props spawned that way are created once per peer and are not shared entities. Spawn shared props via a host-authoritative path.
- **Reset under EW.** The safest approach is a coordinated re-stamp on all peers, or on the host with EW sync propagating it. A `BiomeMapLoad_KeepPlayer` reload mid-session is untested with EW's chunk ownership and `world_num` checks.
  - **Superseded 2026-12-04** (traced in the proxy source below, and seen in the second multiplayer session, CR-041): a re-stamp on all peers does **not** stick. EW's stored copy of a chunk overwrites the stamp whenever a peer takes authority of the chunk or starts listening to it, and that happens chunk by chunk as players move, also mid-fight. Only the chunk's current authority can change EW's copy, and a mod can't see or request authority. Hence D71: a fresh spot every fight, where EW has no copy yet.
- **Map-pack API.** Noita Arena has no formal API. The workable pattern is `ModLuaFileAppend("mods/evaisa.arena/content/data.lua", "mods/<pack>/data_append.lua")` with a table shaped like the kasuron sample. This is inferred from the sample file and the `ModLuaFileAppend` semantics, not documented by Noita Arena.

### Gaps
- No official Noita Arena documentation of third-party map packs was found. docs.evaisa.dev was mentioned in search results but not read.
- ~~How EW's proxy (Rust side) arbitrates chunk authority by the transmitted priority bytes was not traced.~~ Traced
  2026-12-04 in the proxy's `master` source (`noita_proxy/src/net/world.rs`, `world/world_model.rs`, `net.rs`; the
  installed EW is 1.6.8, so details may differ):
  - **Authority per 128-px chunk, arbitrated by the host** (`authority_map`). A peer that loads a chunk sends
    `RequestAuthority { priority }`. Nobody holds it: granted. Otherwise it is taken over only by a lower (better)
    priority byte, or the peer becomes a **listener** of the holder. Distance plays no part beyond unloading.
  - **The host keeps a stored copy of every chunk** (`chunk_storage`, RLE). It is written to the save (`world_chunks`)
    when the host's EW app shuts down and loaded again at start. It is refreshed only when the authority gives the
    chunk up (`RelinquishAuthority`, `UpdateStorage` on transfer, `GetChunk`), not while it is held.
  - **Overwrites:** `GotAuthority` carries the stored copy, if there is one, and `apply_chunk_data` writes it over the
    new authority's game. A new listener gets the authority's full chunk (`ListenInitialResponse`), which overwrites its
    own. An unstored chunk is granted with `None`: the peer keeps what its game has and reports it (`UpdateStorage`).
  - **Only the authority's edits travel**, as per-chunk diffs to its listeners (`add_end`). A non-authority's local
    edit is sent nowhere and is lost at the next full snapshot.
  - **No region reset:** the `cut_through_world*` / `flush_exp` messages only edit the local proxy's storage. The only
    "forget" is the whole world: `reset_world` (one local proxy), `StartGame { init: false }`, or `end_run` (game over:
    reset plus `world_num + 1`). No message lets the game claim authority over a region or overwrite EW's copy of it.
- Whether EW 1.6.2 handles `BiomeMapLoad_KeepPlayer` or custom `BIOME_MAP` mods gracefully is unknown.

---

## 7. Tools: official and community editors, palettes, map viewers, data.wak extractors, in-game editors, conversion workflows and image pitfalls

### Takeaway
There is no dedicated, maintained WYSIWYG Noita pixel-scene or arena editor. The practical workflow:
1. Unpack data.wak with the official unpacker or WPAK.
2. Build a material palette from `materials.xml`.
3. Paint pixel-exact PNGs in a pixel-art editor (Noita Arena authors used Photoshop with `.psd` sources).
4. Verify in `noita_dev.exe`.

Useful community tools exist for previewing Wang tiles, simulating world generation (Noita Telescope), capturing and viewing maps (noita-mapcap, noitamap, NoitaMap), and in-game sandboxing (Conjurer Reborn).

### Cited Findings
- Official tools:
  - `data_wak_unpack.bat` contains `noita.exe -wizard_unpak`. — [data_wak_unpack.bat](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/data_wak_unpack.bat)
  - Setup per READ_ME_FIRST: "Copy all files from Noita\tools_modding into the Noita root directory … Run data_wak_unpack.bat"; example mods are under `Noita\mods\example`. — [READ_ME_FIRST.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/READ_ME_FIRST.txt)
  - `noita_dev.exe` "Starts with a development console … best way to directly find out any errors in your Lua / XML"; F1 lists keybinds and F5 enables most debugging features. — [Modding: Basics](https://noita.wiki.gg/wiki/Modding:_Basics)
  - Launch options include `-wizard_unpak`, `-magic_numbers` (load magic numbers from a file), `-splice_pixel_scene` (undocumented) and `-debug_lua` (dev build only). — [Launch Options](https://noita.wiki.gg/wiki/Launch_Options)
- Third-party data.wak tools:
  - WPAK (zatherz) packs/unpacks the WizardPak `.wak` format, built on LuaWAK (LuaJIT FFI) — [zatherz/wpak](https://github.com/zatherz/wpak); [zatherz/luawak](https://github.com/zatherz/luawak)
  - the format is documented on the noitadocs wiki — [Reversing data.wak](https://github.com/noita-player/noitadocs/wiki/Reversing-data.wak)
- Palette and data tooling:
  - ryyst/noita-utils (Python + Pillow) "generates a nice palette for editing the biome_map.png, any wang tiles or pixel scenes", run as `python3 generate_biome_cheatsheet.py data/_biomes_all.xml data/materials.xml`. Its TODO notes custom material files are not yet handled. The repo returned 404 to the GitHub API during this research, so it may be moved or removed. — [Modding: Useful Tools](https://noita.wiki.gg/wiki/Modding:_Useful_Tools); [ryyst/noita-utils](https://github.com/ryyst/noita-utils)
  - vexx32's PowerShell gist reads `./data/materials.xml` and exports `materials_info.csv` (Name, InternalName, Parent, InheritsReactions, Density, Durability, HP, Tags, Type), reactions and tags. It resolves `CellDataChild` → `_parent` inheritance but does not export `wang_color`. — [vexx32 gist](https://gist.github.com/vexx32/9c51583291b5cf176d97bd8bb2b85ae0)
- World-generation reference implementation: Lymm37's Noita Telescope (JS) "renders the Wang tile layout of biomes, as well as generated pixel scenes". Its `data/material_data.json` holds name/parent/tags/type/wang/color/texture for 467 materials, and it includes JS for herringbone generation, pixel scene placement and biome edge noise. — [Lymm37/noita-telescope](https://github.com/Lymm37/noita-telescope)
- Map capture and viewing:
  - noita-mapcap captures the world and stitches images — [Dadido3/noita-mapcap](https://github.com/Dadido3/noita-mapcap)
  - noitamap is an OpenSeadragon superzoom viewer (TypeScript) of captured maps — [acidflow-noita/noitamap](https://github.com/acidflow-noita/noitamap)
  - chairclr/NoitaMap is a C# viewer that renders chunk data, physics objects, entities and "world pixel scenes, including Orb Room and Holy Mountain backgrounds"; its README lists "Editing the world" — [chairclr/NoitaMap](https://github.com/chairclr/NoitaMap)
- In-game and dev mods:
  - Conjurer Reborn: unofficial Conjurer with sandbox mode and custom entity spawning — [Workshop 3390660504](https://steamcommunity.com/sharedfiles/filedetails/?id=3390660504)
  - Component Explorer: entity/component viewer with a Lua console — [wiki](https://noita.wiki.gg/wiki/Mod:Component_Explorer)
  - CheatGUI — [Workshop 1984977713](https://steamcommunity.com/sharedfiles/filedetails/?id=1984977713)
  - VS Code extensions for Noita API autocompletion and Noita file autocompletion/validation
  - LuaNXML for reading/writing XML from Lua
  - EvaisaDev/NoitaUVGenerator for sprite UV maps
  — [Modding: Useful Tools](https://noita.wiki.gg/wiki/Modding:_Useful_Tools); [EvaisaDev/NoitaUVGenerator](https://github.com/EvaisaDev/NoitaUVGenerator)
- What real map authors used: Noita Arena's map PNGs carry Photoshop XMP metadata ("Adobe Photoshop 23.5 (Windows)"), and the repo includes layered sources such as `lava_bowl/materials.psd`, `remnant/materials_new.psd` and `files/biome/pixelscenes/holymountain/temple.psd`. — [coalpit/materials.png](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/coalpit/materials.png); [noita-arena repo tree](https://github.com/EvaisaDev/noita-arena)
- General PNG color pitfalls (not Noita-specific sources):
  - embedded gamma and color-space chunks can make engines remap colors — [Phaser forum](https://phaser.discourse.group/t/phaser-slightly-changes-the-color-of-sprites/8908); [Godot forum](https://forum.godotengine.org/t/godot-alters-png-colors-how-to-preserve-exact-pixel-colors/103641)
  - semi-transparent pixels can be altered on export — [PixiEditor forum](https://forum.pixieditor.net/t/pngs-approximate-colors-with-alpha/596); [Blender #99186](https://projects.blender.org/blender/blender/issues/99186)

### Inferences
- **Recommended authoring setup.** Use any editor that can paint with anti-aliasing off and export exact sRGB values without color management: Aseprite, LibreSprite, GIMP, Paint.NET, or Photoshop with the pencil tool and "Nearest Neighbor" scaling. Load a palette generated from `materials.xml` plus your mod's materials, in `.gpl`/`.ase` format. Keep the material map opaque. Keep the visual map RGBA, with alpha 0 wherever the material's own texture should show. Strip gAMA/iCCP/sRGB chunks or verify with a script.
- **Pitfalls to guard against:**
  - brush anti-aliasing and soft edges
  - resampling or scaling with bilinear filters
  - indexed palettes that drop or merge near-identical colors (many wang colors differ by 1 in a single channel: `FF786C42` vs `FF786C44`, `FF613E00`/`01`/`02`)
  - color-profile conversion on export
  - premultiplied or semi-transparent alpha
  - "save for web" color reduction

  Noita Arena's PNGs show that interlaced PNGs and XMP metadata are tolerated.
- **Image-to-material conversion** (e.g. from concept art) should snap each pixel to the nearest palette color only for a curated subset of materials, and should never snap to spawn-function colors. Spawn markers are best kept on a separate layer and composited last.

### Gaps
- No Noita-specific, ready-made material palette file (`.gpl`/`.ase`) was found online, and no maintained pixel-scene editor that exports the XML.
- The current status of ryyst/noita-utils is unclear (404).
- I could not verify on the wiki pages read that the wiki explicitly recommends specific editors.
- How the game itself handles PNG gamma and ICC chunks is unverified.

---

## 8. Programmatic generation: existing scripts and libraries, and what a robust generator needs

### Takeaway
I found no turnkey Python/JS library that turns a text or JSON description into Noita arena files. All the pieces exist, though:
- a full palette (Telescope `material_data.json`, or `materials.xml` from your own unpack)
- reference implementations of Wang and pixel-scene logic (Telescope JS, stb)
- an in-game route to generate images at mod init (`ModImageMakeEditable`/`ModImageSetPixel`)
- XML formats proven by Noita Arena

A robust generator is mostly palette handling plus validation, plus writing the PNGs, the scene XML, the biome XML/Lua and the arena metadata.

### Cited Findings
- Palette source: `material_data.json` gives `name`, `parent`, `tags`, `type`, `wang`, `color`, `texture`, `texture_color` for 467 materials. For example air `wang: "FF000042"`, sand_static `wang: "FF524F2D"`, `texture: "earth.png"`. — [telescope data/material_data.json](https://github.com/Lymm37/noita-telescope/blob/main/data/material_data.json)
- Wiki cross-check: the wiki Cargo `Materials` table (466 rows) exposes `id, name, type, wang, tags, density, hardness, durability, …`, but only 94 rows carry a `wang` value. Those 94 all match Telescope's. Data can be pulled as JSON from `Special:CargoExport?tables=Materials&fields=…&format=json`. — [Special:CargoTables/Materials](https://noita.wiki.gg/wiki/Special:CargoTables/Materials)
- Materials XML authoring needs validation:
  - Noita Arena's shipped materials.xml contains `wang_color="ff564a25 "` (trailing space) and `wang_color="ffeb26an"` (non-hex) — [evaisa.arena/files/materials.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/materials.xml)
  - Its init builds extra materials from Lua tables into XML with nxml (`CellData` vs `CellDataChild` chosen by presence of `_parent`) and registers them with `ModMaterialsFileAdd` — [init.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua)
- In-game image generation API:
  - `ModImageMakeEditable( filename, width, height ) -> id,w,h`: "If an image file with the name wasn't found, an in-memory image of the given size will be created … and added to the virtual filesystem under 'filename'"; it is mod-init-only for new files, and "R and B channels are sometimes swapped".
  - `ModImageSetPixel( id, x, y, color:uint )` uses "ABGR format (0xABGR)".
  — [lua_api_documentation.txt l.372–377](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
  - These were added in Epilogue 2 (Apr 8 2024) — [Release Notes](https://noita.wiki.gg/wiki/Release_Notes)
  - The Noita Arena repo also bundles a pure-Lua `lib/pngencoder.lua` — [noita-arena lib](https://github.com/EvaisaDev/noita-arena/tree/main/evaisa.arena/lib)
- Text-file generation at init: `ModTextFileSetContent(filename, new_content)` ("Available only in init.lua"), `ModTextFileGetContent`, `ModMaterialsFileAdd`, `ModMagicNumbersFileAdd`, `ModLuaFileAppend`. — [lua_api_documentation.txt l.366–379](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt)
- Wang template generation: stb's `stbhw_make_template`/`stbhw_get_template_size` and config struct, or `wang_gen.exe … c sidelen c0 c1 c2 c3 [vx vy]`. — [stb_herringbone_wang_tile.h](https://github.com/nothings/stb/blob/master/stb_herringbone_wang_tile.h); [World generation (wiki staging)](https://noita.wiki.gg/wiki/User:NoitaArena/Staging/World_generation)
- Proven output formats to emit: scene XML (section 1), biome XML and Lua map (section 2), spawn script (section 1), arena metadata (section 6). — [noita-arena coalpit](https://github.com/EvaisaDev/noita-arena/tree/main/evaisa.arena/content/arenas/coalpit)

### Inferences
**What a robust generator needs (Python + Pillow):**
1. **Palette build.**
   - Parse `materials.xml` (`CellData` and `CellDataChild`, with child→`_parent` fallback for any missing fields) plus every mod materials file the arena uses.
   - Normalize `wang_color` to 8 hex digits, lowercase and trimmed, and reject non-hex values.
   - Index by RGB and error on RGB collisions; the vanilla set has exactly one, an hp-regeneration gas/liquid pair.
   - Keep a reserved set: air `000042`, keep-existing `000000`, biome fill `FFFFFF`, and every spawn color (vanilla `wang_scripts.csv` plus your own `RegisterSpawnFunction` colors).
   - Fail if a custom spawn color collides with any material RGB.
2. **Input schema.** JSON or text with:
   - size (W×H)
   - origin (center or top-left)
   - a legend mapping chars or ids to material names
   - rectangles, polygons or a char grid
   - spawn points per team
   - props (spawn colors → entity file)
   - hazards
   - border thickness and material
3. **Rasterize** to an opaque RGB PNG:
   - nearest-neighbour only
   - paint air explicitly everywhere inside the arena, so re-stamping resets terrain
   - draw a solid ring of the durable custom border material
   - single-pixel spawn markers placed 1–2 px above the floor (the spawn function receives that pixel's world x,y)
4. **Optional layers.** A visual RGBA (alpha 0 = default texture) and a background RGBA of the same size.
5. **Emit the files:**
   - scene XML: `<PixelScenes><mBufferedPixelScenes><PixelScene material_filename colors_filename background_filename pos_x pos_y skip_biome_checks="1" clean_area_before="1" …/>`, with pos_x/pos_y as the top-left (e.g. −W/2, −H/2)
   - a biome XML with `_EMPTY_` Topology, `lua_script`, `noise_biome_edges="0" fat_biome_edges="0" has_rain="0"` and durable Materials
   - a Lua map (`BiomeMapSetSize` + `BiomeMapSetPixel` fill)
   - a biome Lua script containing the `RegisterSpawnFunction` lines and functions
   - an arena metadata table: spawn list, `zone_size` ≈ half-diagonal + margin, `zone_floor` ≈ bottom + margin
   - the materials XML for custom walls
6. **Validation pass.** Re-open the PNG and assert:
   - every pixel's RGB is in palette ∪ reserved set
   - no alpha other than 255
   - spawn points sit inside air, with solid ground below
   - the border ring is closed (flood-fill from the outside must not reach the interior)
   - liquids sit inside basins
   - the image is not wider or taller than the intended screen budget (≈427×242 for one screen)
   Write PNGs without gAMA/iCCP chunks.
7. **In-engine variant.** The same generator can be ported to Lua and run at mod init via `ModImageMakeEditable` + `ModImageSetPixel`, minding ABGR order. That gives procedurally generated arenas each match without shipping PNGs. New virtual images can only be created during init, so pre-allocate a few named canvases.

### Gaps
- No existing open-source Python/JS arena or pixel-scene generator for Noita was found.
- I did not verify that virtual images made by `ModImageMakeEditable` are accepted by `LoadPixelScene` as material maps. The API says they are added to the virtual filesystem; untested.
- How the game handles 16-bit or palette-indexed PNGs as material maps was not verified. Stick to 8-bit RGB/RGBA.
