# Sunbay Drift v3.1.0

Open-world 3D coastal driving & action sandbox built with **Godot 4.8-stable** targeting **Android (`arm64-v8a`, Mobile Vulkan renderer)** with **GL Compatibility** desktop fallback.

## Download Android APK
- **Latest Release (`v3.1.0`):** https://github.com/shivamchess/sunbay-drift/releases/tag/v3.1.0

## What's New in v3.1.0
- **Jump Physics Fix:** Fixed `player_foot.gd` clearing `velocity.y` when `is_on_floor()` was true before `move_and_slide()`. Added jump buffering (`0.16s`), coyote time (`0.16s`), `floor_snap_length` release during ascent, air control, landing SFX, and in-air animation state (`JUMP [PASS] height=1.79m`).
- **Full Obstacle Collider Audit (10/10 Ray Tests Pass):**
  - Computed real ground-level pole centroids (`_find_base_pole_offset`) so L-shaped street lamps, curved palm trunks, umbrellas, and billboards place solid cylinder colliders dead-center on their actual poles (and oriented all 6 street-lamp rows to overhang the asphalt lanes).
  - Replaced solid gas-station cube wall with an open drive-through canopy roof + 4 column colliders.
  - Matched box collider rotations to visual mesh yaw, enabled `fern-bush` colliders, added Metro station support-pylon & vending-machine colliders, and added yacht & plaza-bollard colliders.
  - Fixed terrain slab north edge (`Z = -96`) so the ocean bay, golden sand beach, stilt houses, lifeguard tower, and twin wooden piers sit completely uncovered.
- **Modern Vector-Icon Mobile Touch Controls:** Replaced tiny legacy text buttons in `hud.gd` with large, thumb-sized custom `_draw()` anti-aliased vector icon buttons with press scale-bounce tweens and glow rims (`FIRE` crimson reticle, `JUMP` double chevrons, `RELOAD` curved arc, `CAM` lens, `WEAPON` pistol silhouette, `JOYSTICK` sprint ring, textured `GAS` / `BRAKE` pedals, `DRIFT` pill, `LEFT`/`RIGHT` chevrons, `EXIT` door icon, `PAUSE` bars).
- **12 Rendering, Optimization & Procedural Systems:**
  1. **Procedural Instancing:** Seeded `MultiMeshInstance3D` road markings, bollards, grass fields, outer palm/bush groves, and distant skyline towers (`procedural_city_gen.gd`, `grass_field.gd`, `imposter_system.gd`).
  2. **PBR Textures:** AmbientCG albedo, normal, roughness, and AO maps across grass, sand, concrete, wood piers, asphalt, and sidewalks.
  3. **Planar Reflections:** Real-time mirrored `SubViewport` (`512×288`) planar reflection camera (`planar_reflection.gd`) with upright mirror basis, wave-normal UV distortion, and Fresnel blending across the ocean bay (toggleable via quality setting).
  4. **Emissive Bloom:** HDR emissive street-lamp bulbs, vehicle headlights/brake bars/turn signals, and Metro LED arrival boards with tuned AgX glow (`glow_intensity = 0.48`, `glow_bloom = 0.16`, `glow_hdr_threshold = 0.90`).
  5. **Color Grading:** Dynamic 64×1 1D LUTs (`_lut_day`, `_lut_sunset`, `_lut_night`) hooked into `Environment.adjustment_color_correction`.
  6. **Surface Imperfections:** Upgraded `road_pbr_wet.gdshader` (tar cracks, oil stains, tire-wear tracks, macro aging, rain puddles) and added `concrete_imperfect.gdshader` (expansion-joint grime, weathering blotches, damp spots).
  7. **Frustum Culling:** Automatic Godot camera frustum culling combined with tuned `visibility_range_end` fade margins on props, foliage, and batches.
  8. **Occlusion Culling:** Enabled `occlusion_culling/use_occlusion_culling=true` in `project.godot` and placed `BoxOccluder3D` (`OccluderInstance3D`) volumes inside solid buildings.
  9. **Draw Call Batching:** Batched dashed yellow lane markings and white crosswalk bars into 2 `MultiMeshInstance3D` draw calls (removing ~260 individual meshes) alongside batched bollards, sleepers, grass, skyline, and imposters.
  10. **Billboard Imposters:** Procedural RGBA palm-tree and coastal-bush imposter `ImageTexture`s (`imposter_system.gd`) rendered with `BILLBOARD_FIXED_Y` + `ALPHA_SCISSOR` seamlessly taking over from 3D palms beyond `92–108 m`.
  11. **Object Pooling:** Pre-allocated `PoolManager` (`pool_manager.gd`) pooling 28 `RigidBody3D` crash debris shards alongside pooled ballistic projectiles and FX.
  12. **Procedural Generation:** Seeded two-tier vertex-tinted coastal hills wrapping down to the bay edges, 28 distant skyline towers with `window_parallax.gdshader` synced to day/night, plaza bollards, and outer coastal imposter groves.

## Automated Verification (`tools/verify_v31.gd`)
- `JUMP [PASS]` `start_y=0.14`, `peak_y=1.93`, `height=1.79m`
- `COLLIDE [PASS]` **10 / 10**: Glass Skyscraper, Street Lamp Pole, Palm Trunk, Fern Bush, Round Bush, Park Bench, Jersey Barrier, Metro Station Pylon, Gas Station Open Driveway (`hit=false`), Plaza Bollard
- **0 script, shader, or runtime errors** on Godot 4.8-stable (`llvmpipe` OpenGL Compatibility); `DRAW CALLS: 1231` (includes 2nd `PlanarReflection` scene pass + 2 shadow splits)

## Screenshots (v3.1.0 & Core Sandbox)
| | |
|---|---|
| ![Menu Sunset v3.1](screenshots/01_v31_menu_sunset.png) | ![Mobile Vector HUD On-Foot](screenshots/02_v31_mobile_hud_onfoot.png) |
| ![Driving Mobile Pedals](screenshots/04_v31_driving_pedals.png) | ![Ocean Bay Planar Reflections](screenshots/05_v31_bay_planar_reflection.png) |
| ![Aerial Coastal Hills & Skyline](screenshots/06_v31_aerial_hills_skyline.png) | ![CarConcept Hinged Door](screenshots/03_car_door_open.png) |
| ![Elevated Metro Station & Train](screenshots/05_metro_station_train.png) | ![Central Park 3D Grass](screenshots/06_central_park_3d_grass.png) |
| ![Night Police Dispatch](screenshots/08_night_police_dispatch.png) | ![Crash Crush Physics](screenshots/09_crash_crush_ragdoll.png) |

## Assets & Credits (CC0 1.0 / MIT)
- **Vehicles, Buildings, Metro Station, Train & Props (71 optimized GLBs):** Khronos `CarConcept` (CC0), Mint 3D Realistic Catalog (CC0)
- **Animated Characters & Gear:** Three.js / Mixamo `Soldier.glb` (MIT) with 7 generated realistic uniform textures + attached CC0 props (`yellow-hard-hat`, `leather-briefcase`, `wooden-straw-broom`, guns)
- **PBR Textures & HDRIs:** AmbientCG (CC0), Poly Haven pure-sky HDRIs (CC0)
- **Audio:** OpenGameArt (CC0) WAV SFX & engine loops
- **Engine & CI:** Godot 4.8-stable, automated Android APK build via `.github/workflows/build-android.yml`
