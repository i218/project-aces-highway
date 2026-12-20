# AceProject - Highway

Aircraft transport for Project Zomboid B42.22–42.23 and Project Aces Core 0.0.227
or newer. Enable the add-on on the server and clients in
multiplayer. Loading, unloading and trailer keys work in Lua through the
normal game APIs. Zombie Buddy is optional for cargo model rendering.

The Mod ID is now `AceProjectHighway`. For existing saves, enable AceProject - Highway again in the save's mod list. On a dedicated server, replace `AcesW900` with `AceProjectHighway` in `Mods=`. The Workshop item ID stays `3847494870`.

Use the debug vehicle spawn menu on clear, flat ground to create
`Base.AcesW900AircraftTrailer` or `Base.AcesW900AircraftTrailerExtended`.
Use the [W900 Semi-Truck](https://steamcommunity.com/sharedfiles/filedetails/?id=3409472393) fifth-wheel interaction to couple
the semitrailer. Stop the truck and trailer, park an empty aircraft nearby, shut
it down and exit. Open **V** outside the trailer or right-click its deck.
Use **Level trailer** in the deck context menu to right a stopped and
uncoupled trailer. It can shift the trailer onto nearby clear ground on
the same level if the current position is obstructed.
Viewpoint uses the same load and unload actions in its vehicle interaction menu.
Both decks support walking and running with the Aces Core Java Bridge and
Viewpoint Source Movement.

With Petyarbuilt enabled, align the tractor's fifth wheel below the front of
either Highway semitrailer. Use **Couple to [tractor]** in the semitrailer
context menu. It uses the game's standard walking and hitch action.

The [Western Star 4900 [MXMS]](https://steamcommunity.com/sharedfiles/filedetails/?id=3844028330)
uses the MXMS trailer menu to couple to Highway's fifth-wheel pin.

Unload left, right or behind the trailer on a clear solid surface at the
same level. The server calculates the location and checks the full aircraft
footprint. Cargo uses the trailer's persistent vehicle ID and the current
world ModData. Back up the world save together with the AcesW900CargoPlacements journal from the Lua cache folder. Each trailer holds one aircraft. Compatible
vehicles include the F-16, Rafale B, Cessna 172, PA-18 Super Cub, Midwest Hornet, MiG-29,
UH-1B Huey, MH-92 Nightfang and AH-1 SuperCobra when their vehicle scripts are active. If a
cargo aircraft's mod is disabled, its manifest remains in the trailer until
the mod is enabled again.
To carry cargo forward from Highway 0.0.22 or earlier, unload it with the old
version before updating.
The disassembled variant carries the F-16 with the wings stowed under the
nose and the fin and stabilizers under the tail.
Both trailers show aircraft secured with cables. Airframes use their original
models directly from the enabled aircraft mods. The Cessna keeps its wings fitted.
The Huey and SuperCobra carry their stowed blades on rubber rollers. The Nightfang
carries its main blades in two stacks and its tail rotor flat on rubber blocks.
The stowed parts are visual and the vehicle's saved equipment stays intact.
Aircraft which overhang the platform keep their original scale.
The Cirrus Vision Jet 2.0.0 uses Xainner's Hangar (checked with 2.0.7).
Lower the gear before loading. The trailer references the jet's own model
with both wings attached. Allow clearance for the full 11.69-unit span.
The Rafale B uses its covered transport airframe on both trailers. Its wings,
canards and fin are secured separately on the extended trailer.
Both semitrailers include their own dual-wheel model. Install any supported
tractor you want to use for towing.
The right toolbox holds 75 units. The left holds 25 units and sits ahead of
the spare wheel cradle. If the game has not already provided a trailer key,
check the left toolbox. Its lock is released when the key is placed.

With F-16 and Car Wreck Congestion enabled, one loaded convoy appears on the Muldraugh
approach to the Dixie pileup. This uses the original Knox wreck zone and runs
on the world authority. The tractor key is on one of two nearby soldiers. The
aircraft's access card is in the ignition. A black Petyarbuilt Sleeper can
appear when that mod is installed.

## Verification

The installed game parser accepted the new vehicle, deck dimensions and
fifth-wheel attachment. Zombie Buddy recognized the Java component. The
isolated Lua test covers command routing, rejection of the stock car trailer,
invalid unload requests and a refused destination. Vehicle movement, save
recovery in a live world and the multiplayer visual still need an in-game run.

## Build

`tools/Build-Java.ps1` takes the game directory and optionally a JDK directory.
`tools/build_aircraft_tiedowns.py` generates the transport hardware and stowed rotors.
Open `artwork/Rafale-Transport/Rafale-Transport.blend` in background Blender and
run `tools/build_rafale_cargo.py`, passing Highway's `42/media` after `--`, to
generate the two Rafale transport configurations.
`tools/build_deck.py` uses NumPy and Pillow to bake the deck finish into the vehicle atlas.
`tools/build_dual_wheel.py` uses Pillow to generate the packaged wheel mesh and texture.
Run `tools/build_cargo_visual.py` in background Blender, passing Railroaded's
`42/media`, `artwork/F16-Transport/F16-Transport.blend` and this add-on's
`42/media` after `--`. For `tools/render_preview.py`, pass
this add-on's `42/media`, the optional W900 `common/media` path and the output directory.
Use `unused` in place of the W900 path for previews without the tractor.
For the archived crate preview, run `tools/build_deck.py --crated` and then
pass `--crates --tractor` to `tools/render_preview.py`.
For the extended trailer, run `tools/build_deck.py --extended`, then open
`artwork/F16-Transport/F16-Transport.blend` in background Blender with
`tools/build_packed_cargo.py`. Pass Highway's `42/media` after `--`.
Add `--extended` to the preview command to render that variant.
Add `--tractor` to render the coupled black W900 sleeper.
Pass the resulting `12-rig-cover-scene.png` and `--icon-scene 13-rig-icon-scene.png`
to `tools/build_artwork.py` with Bahnschrift and an output directory.
The add-on install folder is
`Contents/mods/AcesW900`. File provenance and permissions are in
`Contents/mods/AcesW900/common/info.license`.
