#!/usr/bin/env python3
"""
Blender 4.0 asset pipeline for Sunbay Drift v3.0.0:
1. Optimizes newly downloaded CC0 Mint v3 assets (buildings, metro station, train, bus,
   barriers, bushes, construction vehicles, worker gear props) into assets/models/hd/
   and updates assets/models/hd/asset_bounds.json with exact Godot-space dimensions.
2. Preserves full building/station geometry for crisp architectural details (no destructive
   collapse decimation on buildings/train/station), downscales embedded PBR textures to
   512-768px JPEG to keep APK size compact.
3. Also inspects & logs separable submeshes / door-slicing metadata for hero vehicles.
"""
import json
import os
import sys
import bpy
from mathutils import Vector

SRC_DIR = "/tmp/hd_src/mint_v3"
OUT_DIR = "/home/antigravity/shivamchess/sunbay-drift/assets/models/hd"
BOUNDS_PATH = os.path.join(OUT_DIR, "asset_bounds.json")

# Real-world target sizes in meters: (mode, value)
# mode: "height", "length", "width"
SPECS = {
    # Transit & Metro
    "elevated-metro-station":       ("length", 34.0, 640, 0.0, False),
    "modern-passenger-train-coach": ("length", 17.5, 640, 0.0, False),
    "diesel-passenger-railcar":     ("length", 18.0, 640, 0.0, False),
    "ticket-vending-machine":       ("height", 2.05, 384, 0.0, False),
    "city-transit-bus":             ("length", 10.6, 512, 0.0, False),

    # New Buildings
    "modern-police-station":        ("height", 13.5, 640, 0.0, False),
    "modern-gas-station":           ("length", 18.0, 640, 0.0, False),
    "corner-cafe-building":         ("height", 11.0, 512, 0.0, False),
    "street-food-kiosk":            ("height", 3.4,  384, 0.0, False),
    "glass-office-building":        ("height", 34.0, 640, 0.0, False),
    "mid-rise-office-building":     ("height", 22.0, 640, 0.0, False),
    "building-under-construction":  ("height", 20.0, 512, 0.0, False),

    # Street Dressing, Barriers & Construction Props
    "concrete-jersey-barrier":      ("length", 2.6,  384, 0.0, True),
    "plastic-water-filled-barrier": ("length", 2.0,  384, 0.0, True),
    "road-barricade":               ("length", 2.2,  384, 0.0, True),
    "steel-scaffolding-section":    ("height", 4.6,  384, 0.0, True),
    "concrete-cube-planter":        ("height", 0.92, 384, 0.0, True),
    "boxwood-hedge-section":        ("length", 3.2,  384, 0.0, True),
    "round-green-bush":             ("height", 1.35, 384, 0.0, True),
    "fern-bush":                    ("height", 0.95, 384, 0.0, True),
    "public-recycling-bin-station": ("height", 1.25, 384, 0.0, True),
    "wheeled-trash-bin":            ("height", 1.12, 384, 0.0, True),
    "outdoor-vending-machine":      ("height", 1.98, 384, 0.0, True),
    "blank-roadside-billboard":     ("height", 9.2,  512, 0.0, False),
    "patio-umbrella":               ("height", 2.85, 384, 0.0, True),
    "stone-garden-fountain":        ("height", 3.2,  512, 0.0, False),

    # Specialty Vehicles
    "forklift":                     ("length", 3.3,  512, 0.0, False),
    "yellow-excavator":             ("length", 6.2,  512, 0.0, False),
    "police-motorcycle":            ("length", 2.25, 512, 0.0, False),
    "paramedic-response-suv":       ("length", 4.95, 512, 0.0, False),
    "unmarked-police-sedan":        ("length", 4.82, 512, 0.0, False),

    # Worker gear props (attached to Mixamo bones!)
    "yellow-hard-hat":              ("width",  0.26, 256, 0.0, True),
    "leather-briefcase":            ("width",  0.44, 256, 0.0, True),
    "wooden-straw-broom":           ("height", 1.35, 256, 0.0, True),
}

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def world_bbox():
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or not obj.data.vertices:
            continue
        for c in obj.bound_box:
            wc = obj.matrix_world @ Vector(c)
            mn.x = min(mn.x, wc.x); mn.y = min(mn.y, wc.y); mn.z = min(mn.z, wc.z)
            mx.x = max(mx.x, wc.x); mx.y = max(mx.y, wc.y); mx.z = max(mx.z, wc.z)
    return mn, mx

def resize_images(max_px):
    for img in bpy.data.images:
        if img.size[0] == 0 or img.size[1] == 0:
            continue
        w, h = img.size[0], img.size[1]
        if max(w, h) > max_px:
            scale = max_px / float(max(w, h))
            nw = max(64, int(round(w * scale)))
            nh = max(64, int(round(h * scale)))
            img.scale(nw, nh)
        img.file_format = 'JPEG'
        try:
            img.pack()
        except Exception:
            pass

def optimize_one(slug, spec):
    src = os.path.join(SRC_DIR, f"{slug}.glb")
    if not os.path.exists(src):
        print(f"SKIP missing: {slug}")
        return None
    dst = os.path.join(OUT_DIR, f"{slug}.glb")
    mode, target_m, max_tex, yaw_deg, decimate_small = spec

    clear_scene()
    bpy.ops.import_scene.gltf(filepath=src)

    bpy.ops.object.select_all(action='SELECT')
    if yaw_deg != 0.0:
        import math
        bpy.ops.transform.rotate(value=math.radians(yaw_deg), orient_axis='Z')
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    mn, mx = world_bbox()
    sz = mx - mn
    if mode == "height":
        cur = max(sz.z, 1e-4)
    elif mode == "length":
        cur = max(sz.y, sz.x, 1e-4)
    else:
        cur = max(min(sz.x, sz.y), 1e-4)
    sc = target_m / cur

    # Scale uniformly, center XY, seat bottom flush at Blender Z=0 (Godot Y=0)
    for obj in bpy.context.scene.objects:
        if obj.parent is None:
            obj.scale = obj.scale * sc
    bpy.context.view_layer.update()
    mn, mx = world_bbox()
    cx = (mn.x + mx.x) * 0.5
    cy = (mn.y + mx.y) * 0.5
    cz = mn.z
    for obj in bpy.context.scene.objects:
        if obj.parent is None:
            obj.location.x -= cx
            obj.location.y -= cy
            obj.location.z -= cz
    bpy.context.view_layer.update()

    # Optional gentle decimation ONLY on tiny repeating props (never buildings/stations/vehicles)
    if decimate_small:
        for obj in bpy.context.scene.objects:
            if obj.type == "MESH" and len(obj.data.polygons) > 6500:
                mod = obj.modifiers.new("Dec", 'DECIMATE')
                mod.ratio = 4500.0 / float(len(obj.data.polygons))
                bpy.context.view_layer.objects.active = obj
                bpy.ops.object.modifier_apply(modifier=mod.name)

    resize_images(max_tex)
    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format='GLB',
        export_apply=True,
        export_image_format='JPEG',
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials='EXPORT',
    )

    mn2, mx2 = world_bbox()
    sz2 = mx2 - mn2
    # In Godot (Y-up): Blender X -> X (width), Blender Z -> Y (height), Blender -Y -> Z (length)
    info = {
        "width": round(float(sz2.x), 3),
        "height": round(float(sz2.z), 3),
        "length": round(float(sz2.y), 3),
        "file_kb": int(os.path.getsize(dst) / 1024),
    }
    print(f"EXPORTED {slug}: {info}")
    return info

def main():
    bounds = {}
    if os.path.exists(BOUNDS_PATH):
        with open(BOUNDS_PATH) as f:
            bounds = json.load(f)
    only = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else None
    for slug, spec in SPECS.items():
        if only and slug not in only:
            continue
        res = optimize_one(slug, spec)
        if res:
            bounds[slug] = res
    with open(BOUNDS_PATH, "w") as f:
        json.dump(bounds, f, indent=2, sort_keys=True)
    print(f"Updated {BOUNDS_PATH} ({len(bounds)} entries)")

if __name__ == "__main__":
    main()
