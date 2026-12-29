# Sunbay Drift v3.2.0

Open-world 3D coastal driving & action sandbox built with **Godot 4.8-stable** targeting **Android (`arm64-v8a`, Mobile Vulkan renderer)** with **GL Compatibility** desktop fallback.

## Download Android APK
- **Latest Release (`v3.2.0`):** https://github.com/shivamchess/sunbay-drift/releases/tag/v3.2.0

## What's New in v3.2.0
- **Driver Head-Clip Fix (13/13 `DRIVER [PASS]`):** Stopped the standing `Idle` animation inside closed cars, posed Mixamo bones (`Hips`, `Spine`, `UpLeg`, `Leg`, `Arm`, `ForeArm`) into a true seated posture on the left-hand seat (`+0.34`), clamped `HeadTop_End`/`Head` safely below every vehicle's roof line, moved `CarConcept` 1st-person camera to match, and hid the driver mesh in first-person (`fp_cam`). Also relocated `CARGO TRUCK` spawn onto the flat lane (`Z = 39.2`).
- **Anti-Plastic PBR Overhaul (`building_pbr_detail.gdshader`):** GLB audit revealed zero baked AO maps (`occlusionTexture=false`) and smooth `0.54–0.75` roughness causing flat plastic shading. Applied a triplanar procedural PBR detail shader across buildings & architectural props adding:
  - **Procedural Noise & Normal Maps:** Multi-octave fBM grit breakup and procedural micro-normal relief layered onto original GLB normals.
  - **Roughness & Ambient Occlusion:** True matte stone/stucco/concrete roughness (`0.78–0.96`), ground-height AO darkening, luminance crevice AO, and soft building-base contact AO pads.
  - **Reflective Curtain-Wall Glass:** Dark-tinted aluminum mullion glass override on `glass-office-building` & `modern-office-skyscraper` reflecting sunset clouds & sky.
  - **Wet Streaks & Lit Night Windows:** Vertical rain-streak dampness plus HDR warm/cool glowing interior office windows at sunset/night.
- **Suspension Physics (`vehicle.gd`):** Tuned `VehicleWheel3D` travel (`rest_len = 0.24`), class-specific stiffness/damping/roll influence, dynamic spring-damper chassis physics (**acceleration squat**, **brake dive**, **cornering body roll**, **bump heave**), and live vertical wheel suspension travel on `CarConcept`.
- **ACES Tone Mapping, HDRI Sky & Soft Shadows:** Switched to `TONE_MAPPER_ACES` with tuned dynamic day/sunset/night exposure (`0.74–0.84`), `Sky.RADIANCE_SIZE_512` HDRI sky, `4096` shadow atlas with `SHADOW_PARALLEL_2_SPLITS` + `shadow_blur = 2.6` + `blend_splits`, and tuned `SOFTLIGHT` HDR bloom (`glow_hdr_threshold = 1.25`).
- **Wet Road Puddle Planar Reflections (`road_pbr_wet.gdshader`, `planar_reflection.gd`):** Shared the single ocean `PlanarReflection` `SubViewport` pass with wet street puddles (zero extra render pass), adding animated rain-drop ripple rings, darker porous damp halos, and clearcoat wet sheen.
- **Neon Bloom, Particles, Volumetric Fog & Smoke (`fx_atmosphere.gd`):**
  - Flush street-level HDR neon signage on kiosks, auto repair bay, gas station canopy, police HQ, and cafes with colored wet-road bounce lights, plus cyan/orange underbody neon kits on hero cars (`concept`, `race`).
  - Follow-camera coastal rain drizzle, sunset golden dust motes (hidden at night), shoreline sea-spray mist, billowing street manhole steam vents, construction dust plumes, and vehicle exhaust puffs.
  - Cross-platform soft additive volumetric light cones under street lamps & vehicle headlights at night.
- **Speed Motion Blur (`motion_blur.gdshader`, `hud.gd`):** Dedicated screen-space radial directional blur `CanvasLayer` below HUD text/buttons, activating smoothly above `55 km/h` while keeping the car & UI razor-sharp.
- **Clearcoat (`car_paint.gdshader`, `vehicle.gd`):** Sharper metallic flake flip, orange-peel micro variation, lower-panel dust AO, `CLEARCOAT = 1.0` (`0.032` roughness) on `CarConcept`, and `0.92` clearcoat (`0.045` roughness) across other passenger cars.
- **Ray-Tracing Note (`city_builder.gd`):** Real-time hardware ray tracing (`VK_KHR_ray_tracing_pipeline`) is not available in Godot 4.8 on Android mobile GPUs (`mobile` Vulkan) or software OpenGL. On desktop `forward_plus` Vulkan, `ssao_enabled`, `ssil_enabled`, `ssr_enabled`, `volumetric_fog_enabled`, and `sdfgi_enabled` (High quality) activate automatically; Android `mobile` uses planar water/puddle reflections + box-projected `ReflectionProbe`s + volumetric light cones + AO shaders.

## Automated Verification (`tools/verify_v32.gd`)
- **`DRIVER [PASS]` (13 / 13 vehicles)** — e.g. `APEX CONCEPT head_y=0.82m roof_y=1.37m`, `GT3 RACE head_y=0.75m roof_y=1.29m`, `SOLARIS GT head_y=0.73m roof_y=1.27m`, `INTERCEPTOR head_y=1.0m roof_y=1.63m`, `SWAT SUV head_y=1.36m roof_y=2.38m`
- **`JUMP [PASS]`** `height=1.69m`
- **`COLLIDE [PASS]` (4 / 4 regression)** — Glass Skyscraper, Street Lamp Pole, Palm Trunk, Gas Station Open Driveway (`hit=false`)
- **0 script, shader, or runtime errors** on Godot 4.8-stable (`llvmpipe` OpenGL Compatibility); `DRAW CALLS: 1472`

## Screenshots (v3.2.0 & Core Sandbox)
| | |
|---|---|
| ![Menu Sunset ACES v3.2](screenshots/01_v32_menu_sunset_aces.png) | ![Driver Inside CarConcept](screenshots/02_v32_driver_inside_carconcept.png) |
| ![High-Speed Motion Blur](screenshots/03_v32_highspeed_motion_blur_susp.png) | ![Night Neon & Lit Windows](screenshots/04_v32_night_neon_volumetrics.png) |
| ![Bay & Glass Skyscraper Reflections](screenshots/05_v32_bay_glass_reflections.png) | ![Aerial Overview v3.2](screenshots/06_v32_aerial_overview_v32.png) |
| ![On-Foot Mobile Vector HUD](screenshots/02_v31_mobile_hud_onfoot.png) | ![CarConcept Hinged Door](screenshots/03_car_door_open.png) |
| ![Elevated Metro Station & Train](screenshots/05_metro_station_train.png) | ![Central Park 3D Grass](screenshots/06_central_park_3d_grass.png) |

## Assets & Credits (CC0 1.0 / MIT)
- **Vehicles, Buildings, Metro Station, Train & Props (71 optimized GLBs):** Khronos `CarConcept` (CC0), Mint 3D Realistic Catalog (CC0)
- **Animated Characters & Gear:** Three.js / Mixamo `Soldier.glb` (MIT) with 7 generated realistic uniform textures + attached CC0 props (`yellow-hard-hat`, `leather-briefcase`, `wooden-straw-broom`, guns)
- **PBR Textures & HDRIs:** AmbientCG (CC0), Poly Haven pure-sky HDRIs (CC0)
- **Audio:** OpenGameArt (CC0) WAV SFX & engine loops
- **Engine & CI:** Godot 4.8-stable, automated Android APK build via `.github/workflows/build-android.yml`
