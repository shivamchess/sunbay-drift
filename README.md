# Sunbay Drift

Open-world native **Godot 4.8** 3D driving & action sandbox for **Android** (`arm64-v8a`, OpenGL ES 3 / `GL Compatibility`).

> **Download Android APK (`v1.0.0`, ~33 MB, `arm64-v8a`):** [**Direct Download `sunbay_drift.apk`**](https://github.com/shivamchess/sunbay-drift/raw/releases/sunbay_drift.apk)  
> *(Debug-signed build — allow installing from unknown sources if Android prompts.)*

---

## Features
- **First-Person Cockpit Driving (+ 3P Toggle):** Drive with a real 3D dashboard & rotating steering wheel; tap **`CAM: 1P / 3P`** anytime.
- **Cars, Bikes, Trucks & Open House Garages:** Walk right into open modern villa garages to take **Apex Race Car**, **Turbo Coupe**, **Luxury SUV**, **GT Sedan**, **Sport Bikes**, **Heavy Cargo Truck**, **Delivery Van**, **City Taxi**, or **Police Cruisers**.
- **Real Vehicle & Crash Physics:** Godot `VehicleBody3D` + 4 `VehicleWheel3D` suspension, rear-wheel **DRIFT** handbrake, engine RPM pitch audio, hard crash **camera shake**, **spark bursts**, **hood smoke**, vehicle hull damage bar, and **flying CC0 crash debris** (`bumper`, `door`, `tire`, `spoiler`).
- **On-Foot Action & 3 Real 3D Guns:** Switch between **Pistol**, **SMG**, and **Shotgun** with recoil, muzzle flash, bullet tracers, reload, and physics impulses on cones/crates.
- **Police Chase & Wanted System (1–3 ★):** Animated civilians flee gunfire; shoot or smash police to trigger flashing red/blue police cruisers, wailing sirens, and chasing **SWAT officers**.
- **Coastal Bay Water & Real Sun Shadows:** Custom GLSL ocean shader with animated multi-octave ripples, sky Fresnel reflections, sun glitter, and shoreline foam + crisp directional sunlight shadows.
- **Big Thumb-Friendly Mobile Controls & Live 2D Minimap:** Large steering arrows, Gas/Brake/Drift pedals, big Fire/Jump/Enter buttons, live overhead minimap with flashing police blips, and persisted Settings (`PERF` / `BALANCED` / `HIGH`).

## Open-Source CC0 Assets Used
- **Kenney (CC0):** Car Kit (vehicles, wheels, crash debris, cones, crates), City Kit Suburban (houses, trees), City Kit Commercial (skyscrapers, shops)
- **Quaternius (CC0):** Ultimate Modular Men Pack (24-animation rigged civilians & SWAT), Ultimate Guns Pack (`Pistol`, `SMG`, `Shotgun`), Ultimate Stylized Nature Pack (`Palm Trees`)
- **Custom Blender 4.0 Models:** `sport_bike.glb`, `open_garage.glb`, `car_cockpit.glb`, `steering_wheel.glb`, `coastal_lamp.glb`
- **Fonts:** Barlow Condensed, Inter, JetBrains Mono (Google Fonts)

---

## In-Engine 3D Screenshots

| Live Coastal Skyline Menu | On-Foot Garage & Pistol |
| :---: | :---: |
| ![Main Menu](screenshots/01_main_menu.png) | ![Garage & Pistol](screenshots/02_garage_and_bike.png) |

| First-Person Cockpit Driving | Downtown 3P Chase Cam |
| :---: | :---: |
| ![FP Cockpit](screenshots/03_fp_cockpit_driving.png) | ![TP Downtown](screenshots/04_tp_driving_downtown.png) |

| Bay Water Reflections & Bike | Houses, Civilians & Shotgun |
| :---: | :---: |
| ![Water & Bike](screenshots/05_water_and_police.png) | ![Houses & Shotgun](screenshots/06_truck_and_shotgun.png) |
