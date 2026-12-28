# Sunbay Drift (`v2.0.0`)

Open-world native **Godot 4.8** 3D coastal driving & action sandbox for **Android** (`arm64-v8a`, OpenGL ES 3 / `GL Compatibility`).

---

## What's New in `v2.0.0` (Full Realism Overhaul & Bug Fix Pass)
- **Real HD CC0 3D Assets (Zero Cartoon Toy Blocks or Code-Drawn Models):** Replaced all blocky Kenney vehicles/buildings and primitive Blender boxes with **37 optimized HD CC0 3D models** from **Khronos** (`CarConcept.glb` with real interior, red leather seats, wipers, steering wheel & spinning/steering wheels) and **Mint** (GT3 race car, Solaris GT sports car, V8 muscle car, Grand Tourer, black SUV, executive sedan, black-and-white Police Interceptor, SWAT SUV, yellow taxi, ambulance, delivery van, box truck, **red & blue sport motorcycles**, **racing steering wheel**, glass office & Art Deco skyscrapers, hotels, stucco & Art Deco apartments, modern coastal villas, beachfront stilt houses, auto-repair garage, coconut palms, lifeguard tower, luxury bay yachts, street lamps, traffic signal heads, bus stops, park benches, fire hydrants, and stop signs).
- **Real Photographed PBR Textures & Pure-Sky HDRIs:** Upgraded roads, crosswalks, smooth expansion-joint sidewalks, beach sand, coastal grass, and wooden boardwalk piers to **AmbientCG CC0 PBR** (`Color`, `NormalGL`, `Roughness`, `AO`). Replaced procedural sky with **Poly Haven CC0 HDRIs** (`kloofendal_48d_partly_cloudy_puresky`, `belfast_sunset_puresky`, `qwantani_night_puresky`) with **ACES tonemapping**, 2048px split PCF shadows, MSAA 2x, and real-time HDRI-synced ocean Fresnel reflections.
- **Real Looping Walking Animations & Animated 3P/1P Player:** Fixed a critical bug where every GLB skeletal animation had `LOOP_NONE` (causing NPCs to play `Walk` once for 1.3s and freeze into sliding statues), grounded character feet flush at `y = 0.0` at full adult height (`1.80m` instead of floating `0.65m` tall hobbits), scaled animation `speed_scale` to match movement speed, added `HitRecieve` recovery & clean `Death` transitions, added an **animated `Soldier.glb` player rig** with **GTA-style over-the-shoulder 3P camera** + **`CAM: 3P / 1P` toggle**, `BoneAttachment3D` weapons, head-bob, muzzle light, reload dip, and surface-aware footstep SFX (`stone`, `wood`, `sand`).
- **Real Recorded CC0 Audio:** Replaced synthetic sine-wave audio with real recorded **OpenGameArt CC0** engine loops (car, bike, truck), gunshots (pistol, shotgun), siren, ocean waves, and footsteps.
- **Major Gameplay, Physics & UI Fixes:**
  - Removed fake floating `BoxMesh` hood/mirrors/A-pillars in 1P driving view; `CarConcept` uses its real sculpted interior + steering wheel, and Mint cars mount the real CC0 `racing-steering-wheel.glb`.
  - Fixed initial spawn crash trigger (`_spawn_grace = 1.4s`), wheel grounding/radius sizing from `asset_bounds.json`, speed-sensitive steering, 5-speed RPM gear-shift audio pitch, and ground-raycasted `exit_vehicle()` with yaw sync.
  - Added **police raycast line-of-sight** (no shooting through buildings!), enemy muzzle flashes & bullet tracers, whisker obstacle-avoidance steering for both police cruisers and pedestrians, and `OmniLight3D` flashing red/blue police strobes reflecting on night asphalt.
  - Fixed `sunbay_drift` **pause menu** to actually pause the simulation tree (`PROCESS_MODE_ALWAYS` on HUD), responsive screen anchors across aspect ratios, touch-vs-button isolation, `RELOAD` button, toast deduplication, and building footprints + pier/repair bay markers on the **2D Minimap**.
  - Fixed hardcoded export path in `export_presets.cfg` (`build/sunbay_drift.apk`, `versionCode 3`, `versionName "2.0.0"`).

## Controls
- **On Foot:** Left joystick to walk/sprint (`WASD` + `Shift`), swipe right side to aim, **FIRE** (`Left-Click`), **RELOAD** (`R`), weapon cycle **PISTOL / SMG / SHOTGUN** (`Q`), **JUMP** (`Space`), **CAM: 3P / 1P** (`V`), **ENTER** near any vehicle (`E`).
- **Driving:** Left/Right steering arrows (`A`/`D`), **GAS** (`W`), **BRAKE / REV** (`S`), **DRIFT** (`Space`), **CAM: 3P / 1P**, **EXIT**.

## In-Engine 3D Screenshots (`v2.0.0`)

| Sunset Skyline & Hero Supercars Menu | On-Foot 3P Animated Walk & Supercar Plaza |
| :---: | :---: |
| ![Sunset Menu](screenshots/01_menu_sunset.png) | ![On-Foot 3P Walk](screenshots/02_onfoot_3p_walk.png) |

| On-Foot 1P Downtown Art Deco Skyline | CarConcept 3P Drift & Tire Smoke |
| :---: | :---: |
| ![On-Foot 1P Downtown](screenshots/03_onfoot_1p_downtown.png) | ![CarConcept 3P Drift](screenshots/04_concept_3p_drift.png) |

| CarConcept Real 1P Interior Cockpit | Midnight Police Strobes & Pure Night HDRI |
| :---: | :---: |
| ![CarConcept 1P Cockpit](screenshots/05_concept_1p_cockpit.png) | ![Night Police Lights](screenshots/06_night_police_lights.png) |

| Daylight Bay, Yacht, Pier & Sport Bike | Aerial Downtown Skyline & Crosswalks |
| :---: | :---: |
| ![Day Beach Pier Bike](screenshots/07_day_beach_pier_bike.png) | ![Aerial City Overview](screenshots/08_aerial_city_overview.png) |

## Open-Source Asset Credits
- **Khronos glTF Sample Assets (CC0):** `CarConcept.glb` (public domain automotive concept by Unity Fan / Khronos)
- **Mint Free 3D Models (CC0 1.0):** HD realistic cars, police cruisers, taxis, vans, trucks, sport motorcycles, racing steering wheel, skyscrapers, apartments, villas, repair shop, lifeguard tower, luxury yachts, palms, street lamps, traffic lights, and street furniture
- **AmbientCG (CC0 1.0):** PBR `Color`, `NormalGL`, `Roughness`, `AO` textures (`Asphalt033`, `Concrete049`, `Grass004`, `Ground054`, `Planks040`, `PavingStones153`)
- **Poly Haven (CC0 1.0):** Panoramic HDRIs (`kloofendal_48d_partly_cloudy_puresky`, `belfast_sunset_puresky`, `qwantani_night_puresky`)
- **Quaternius (CC0 1.0):** Rigged civilian characters (`casual`, `hoodie`, `business`, `swat`) & weapons (`pistol`, `smg`, `shotgun`)
- **Three.js Examples (MIT / Mixamo):** `Soldier.glb` animated tactical character rig
- **Kenney (CC0 1.0):** Traffic cone prop (`cone.glb`)
- **OpenGameArt (CC0 1.0):** Real recorded engine loops, gunshots, siren, ocean waves, and footstep foley
- **Fonts:** Barlow Condensed, Inter, JetBrains Mono (Google Fonts)

## Building the Android APK
1. Open the project in **Godot 4.8** (with Android export templates installed and Android SDK configured).
2. Export preset **Android** outputs `build/sunbay_drift.apk` (`arm64-v8a`, `versionCode 3`, `versionName "2.0.0"`).
