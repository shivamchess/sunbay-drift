# Sunbay Drift v3.0.0

Open-world 3D coastal driving & action sandbox built with **Godot 4.8-stable** targeting **Android (`arm64-v8a`, Mobile Vulkan renderer)** with **GL Compatibility** desktop fallback.

## Download Android APK
- **Latest Release (`v3.0.0`):** https://github.com/shivamchess/sunbay-drift/releases/tag/v3.0.0

## What's New in v3.0.0
- **Expanded Coastal City (20 Blocks):** 6×5 avenue grid (~840×620 m outer terrain & ocean bay) with distinct districts: **Downtown Glass Skyline**, **Oceanfront Beach & Twin Piers**, **Central Park with Stone Fountains**, **Construction Site District**, **Modern Police Station HQ**, **Modern Gas Station**, **Corner Cafes**, **Auto Repair Garage**, and **Palm Drive Villas**.
- **Elevated Metro Transit System:** Pale concrete portal viaduct straddling avenues, dual steel rails + `MultiMeshInstance3D` sleepers, **3 twin-platform glass-arch stations** with walkable ramps & LED arrival boards, and an **animated 3-car modern train** (lead/tail railcars + passenger coach) with recessed sliding doors that slows/stops at stations and lets the player **board and ride** across the city.
- **Vehicle Hinged Doors, Crush Physics & Enter/Exit:**
  - Real separated left/right doors & hood on `CarConcept` swing cleanly open/shut on Blender-measured hinges during enter/exit and crash unlatching.
  - Contact-based vertex-level **body crush deformation**, popped hood & engine smoke, detached painted debris shards, contact AO decals, dual-layer metallic-flake clearcoat paint shader, and persistent tire skid marks.
  - Visible seated driver/rider mesh (no instant player disappearance!) with walk-to-door entry sequence.
- **Tumbling Ragdoll Physics & Contact-Only Collisions:** Removed the broken 3 m proximity instant-kill aura — vehicles now trigger real impact damage & impulse only on actual physics contact (`_on_body_entered`), launching NPCs via a safe `RigidBody3D` tumbling capsule ragdoll (capped at 6 active simultaneously for Android performance).
- **Physical Ballistic Guns:** Pooled projectiles with travel velocity, gravity drop, air drag, headshot/leg-hit zones (leg hits cause limping!), ricochet sparks, bullet-hole decals, progressive recoil/spread bloom, and ejected spinning brass shell casings.
- **Wind-Animated 3D Grass & Shaders:** Batched `MultiMeshInstance3D` curved grass tufts across parks, lawns, and medians with distance culling, AgX filmic tonemapping, subtle bloom/glow, world-space grainy wet asphalt tarmac shader with subtle damp puddles, and local `ReflectionProbe`s on Android Vulkan.
- **Smart Traffic, Diverse Workers & Police Dispatch:**
  - Graph-based autonomous traffic turning at intersections with blinking turn signals and red-light/obstacle braking (including a city transit bus, unmarked/marked police cars, police motorcycle, paramedic SUV, ambulance, taxi, and coupes).
  - Cohesive realistic uniform variants with attached 3D gear: **construction workers** (yellow hardhats), **street cleaners** (brooms), **commuters** (briefcases), **paramedics**, **beachgoers**, and **police/SWAT**.
  - **No random foot-cop spawns:** wanted stars dispatch police cruisers from off-screen roads that brake, swing doors open, and physically deploy 2 uniformed officers.
- **Full Obstacle Collision:** Solid colliders on palm trunks, street lamps, benches, planters, kiosks, vending machines, billboards, construction barriers, metro pillars, and breakable hydrants/stop signs/trash bins/cones.
- **Modern Mobile HUD:** Safe-area aware frosted glassmorphic pills, circular **radial arc speedometer** (speed/RPM/gear/hull), expanded GPS minimap with **live Metro loop & train dot**, segmented HP + armor bars, floating touch joystick, and contextual `ENTER` / `BOARD METRO` pills.

## Screenshots (v3.0.0)
| | |
|---|---|
| ![Menu Sunset](screenshots/01_menu_sunset.png) | ![On-Foot Plaza](screenshots/02_onfoot_3p_grass_plaza.png) |
| ![CarConcept Hinged Door](screenshots/03_car_door_open.png) | ![Driving Radial HUD](screenshots/04_driving_radial_hud.png) |
| ![Elevated Metro Station & Train](screenshots/05_metro_station_train.png) | ![Central Park 3D Grass](screenshots/06_central_park_3d_grass.png) |
| ![Construction Site](screenshots/07_construction_site.png) | ![Night Police Dispatch](screenshots/08_night_police_dispatch.png) |
| ![Crash Crush Physics](screenshots/09_crash_crush_ragdoll.png) | ![Aerial City Overview](screenshots/10_aerial_expanded_city.png) |

## Assets & Credits (CC0 1.0 / MIT)
- **Vehicles, Buildings, Metro Station, Train & Props (71 optimized GLBs):** Khronos `CarConcept` (CC0), Mint 3D Realistic Catalog (CC0)
- **Animated Characters & Gear:** Three.js / Mixamo `Soldier.glb` (MIT) with 7 generated realistic uniform textures + attached CC0 props (`yellow-hard-hat`, `leather-briefcase`, `wooden-straw-broom`, guns)
- **PBR Textures & HDRIs:** AmbientCG (CC0), Poly Haven pure-sky HDRIs (CC0)
- **Audio:** OpenGameArt (CC0) WAV SFX & engine loops
- **Engine & CI:** Godot 4.8-stable, automated Android APK build via `.github/workflows/build-android.yml`
