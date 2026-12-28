# Sunbay Drift

Open-world native **Godot 4.8** 3D driving & action sandbox for **Android** (`arm64-v8a`, OpenGL ES 3 / `GL Compatibility`).

> **Download Android APK (`v1.1.0`, `versionCode 2`, `arm64-v8a`):** [**Direct Download `sunbay_drift.apk`**](https://github.com/shivamchess/sunbay-drift/raw/releases/sunbay_drift.apk)  
> *(Debug-signed build — installs cleanly over `v1.0.0`. Allow installing from unknown sources if Android prompts.)*

---

## What's New in `v1.1.0`
- **Fixed First-Person Car Body & Steering Wheel:** Exterior car body, painted hood, A-pillars, and side mirrors now stay visible inside First-Person cockpit view (positioned cleanly above each GLB model's measured roof height with matching paint tint and hidden interior headlight bulbs). Fixed reversed steering wheel rotation so pressing Left turns the wheel counter-clockwise (Left).
- **Fixed Collisions, Shoreline & Visual Glitches:** Wall-checked raycast vehicle exits (prevents spawning inside garages/buildings), spring-arm 3P camera wall pull-in, clean garage/house separation, properly sloped beach sand & wooden pier guardrails (no ocean z-fighting), north-south road clipping on both the beach & 2D minimap, palm rows cleared from piers, sport-bike tires seated flush on asphalt, and dark backing behind the ammo HUD badge.
- **Day-Night Cycle, Volumetric Sunset Clouds & Lighting:** Custom procedural `sky` shader with atmospheric Mie scattering, drifting FBM clouds, pinpoint twinkling night stars (3D cell hash, zero stretching), dynamic sun/moon fill, auto-toggling streetlights, car headlights (`SpotLight3D`), brake bars, and a `TIME: AUTO / DAY / SUNSET / NIGHT` pause toggle.
- **Traffic AI, Live Signals & Radial Drift Smoke:** 5 autonomous stealable traffic vehicles cruise city lanes, stop at live glowing Red/Yellow/Green intersection traffic signals, and avoid forward collisions. Rear tires emit soft radial billowing smoke puffs while drifting.
- **Missions, Auto-Repair Bay, Spatial Audio & Save System:** 3 rotating checkpoint missions with vertical cyan beacons, cash rewards & area unlocks (`COASTAL SPRINT`, `GARAGE DELIVERY`, `BAYSIDE RUN`), drive-through Auto-Repair bay, tumbling ragdoll knockback + pooled FX bursts + 95m NPC LOD, 3D spatial police sirens, and persistent `user://sunbay_save.cfg` saving cash, crashes, missions, time, unlocked areas, and position.

## Features
- **First-Person Cockpit Driving (+ 3P Toggle):** Drive with a real 3D dashboard, rotating steering wheel, visible painted hood, A-pillars, and side mirrors; tap **`CAM: 1P / 3P`** anytime.
- **Cars, Bikes, Trucks & Open House Garages:** Walk right into open modern villa garages to take **Apex Race Car**, **Turbo Coupe**, **Luxury SUV**, **GT Sedan**, **Sport Bikes**, **Heavy Cargo Truck**, **Delivery Van**, **City Taxi**, **Ambulance**, or **Police Cruisers**.
- **Real Vehicle & Crash Physics:** Godot `VehicleBody3D` + 4 `VehicleWheel3D` suspension, rear-wheel **DRIFT** handbrake with soft radial tire smoke, engine RPM pitch audio, hard crash **camera shake**, **spark bursts**, **hood smoke**, hull damage bar, and **flying CC0 crash debris**.
- **On-Foot Action & 3 Real 3D Guns:** Switch between **Pistol**, **SMG**, and **Shotgun** with recoil, muzzle flash, bullet tracers, reload, and physics impulses on cones/crates.
- **Police Chase & Wanted System (1–3 ★):** Animated civilians flee gunfire; shoot or smash police to trigger flashing red/blue police cruisers, 3D spatial sirens, and chasing **SWAT officers**.
- **Coastal Bay Water & Real Sun Shadows:** Custom GLSL ocean shader with animated multi-octave ripples, sky Fresnel reflections, sun glitter, and shoreline foam + dynamic directional sunlight shadows.
- **Big Thumb-Friendly Mobile Controls & Live 2D Minimap:** Large steering arrows, Gas/Brake/Drift pedals, big Fire/Jump/Enter buttons, live overhead minimap with shoreline-clipped roads, gold mission beacon, silver traffic dots, flashing police blips, and persisted Settings (`PERF` / `BALANCED` / `HIGH`).

## Open-Source CC0 Assets Used
- **Kenney (CC0):** Car Kit (vehicles, wheels, crash debris, cones, crates), City Kit Suburban (houses, trees), City Kit Commercial (skyscrapers, shops)
- **Quaternius (CC0):** Ultimate Modular Men Pack (24-animation rigged civilians & SWAT), Ultimate Guns Pack (`Pistol`, `SMG`, `Shotgun`), Ultimate Stylized Nature Pack (`Palm Trees`)
- **Custom Blender 4.0 Models:** `sport_bike.glb`, `open_garage.glb`, `car_cockpit.glb`, `steering_wheel.glb`, `coastal_lamp.glb`
- **Fonts:** Barlow Condensed, Inter, JetBrains Mono (Google Fonts)

---

## In-Engine 3D Screenshots (`v1.1.0`)

| Sunset Clouds & Coastal Menu | On-Foot Mission Beacon & HUD |
| :---: | :---: |
| ![Sunset Menu](screenshots/01_sunset_menu.png) | ![On-Foot Mission](screenshots/02_onfoot_mission_sunset.png) |

| First-Person Left Turn (Hood, Mirrors & Wheel) | Third-Person Sunset Drift & Radial Tire Smoke |
| :---: | :---: |
| ![FP Left Turn](screenshots/03_fp_left_turn_hood.png) | ![TP Drift Smoke](screenshots/04_tp_sunset_drift_signal.png) |

| Night Headlights, Signals & Pinpoint Stars | Daylight Bay, Coast Bike & Pier |
| :---: | :---: |
| ![Night Mode](screenshots/05_night_headlights_signals.png) | ![Day Water & Pier](screenshots/06_day_water_pier.png) |
