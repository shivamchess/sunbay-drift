import bpy
import bmesh
import json
import math
import os
import sys
import mathutils
from io import BytesIO
from PIL import Image

OUT_DIR = "/home/antigravity/shivamchess/sunbay-drift/assets/models/hd"
os.makedirs(OUT_DIR, exist_ok=True)

# (slug, target_len_or_height, measure_axis: 'len' (Y) or 'h' (Z) or 'w' (X), rot_z_deg, target_tris, tex_max, split_wheels)
MINT_SPECS = [
    # Vehicles (front faces -Y in Blender = +Z in Godot)
    ("gt-race-car", 4.55, "len", 0, 8500, 768, True),
    ("red-sports-car", 4.48, "len", 0, 8500, 768, True),
    ("modern-muscle-car", 4.78, "len", 0, 8500, 768, True),
    ("grand-tourer-coupe", 4.68, "len", 0, 8500, 768, True),
    ("black-suv", 4.92, "len", 0, 8500, 768, True),
    ("black-sedan-car", 4.76, "len", 0, 8000, 768, True),
    ("black-and-white-police-car", 4.95, "len", 0, 8500, 768, True),
    ("police-suv", 4.98, "len", 0, 8500, 768, True),
    ("yellow-taxi-cab", 4.72, "len", 0, 8000, 768, True),
    ("white-ambulance", 5.65, "len", 0, 8500, 768, True),
    ("white-delivery-van", 5.55, "len", 0, 8000, 768, True),
    ("white-box-truck", 6.80, "len", 180, 8500, 768, True),  # Reversed in source!
    ("red-sport-bike-motorcycle", 2.15, "len", 0, 7500, 768, False),
    ("blue-sport-bike-motorcycle", 2.15, "len", 0, 7500, 768, False),
    # Real cockpit wheel
    ("racing-steering-wheel", 0.34, "w", 0, 4500, 512, False),
    # Buildings (scaled to realistic architectural meters)
    ("modern-office-skyscraper", 54.0, "h", 0, 6000, 768, False),
    ("art-deco-skyscraper", 62.0, "h", 0, 6500, 768, False),
    ("apartment-tower-block", 36.0, "h", 0, 6000, 768, False),
    ("hotel-building", 28.0, "h", 0, 6000, 768, False),
    ("art-deco-apartment-building", 24.0, "h", 0, 5500, 768, False),
    ("stucco-apartment-building", 17.5, "h", 0, 5500, 768, False),
    ("modern-house-exterior", 18.5, "w", 0, 6000, 768, False),
    ("beach-house-on-stilts", 11.5, "h", 0, 5500, 768, False),
    ("auto-repair-garage", 14.0, "w", 0, 5500, 768, False),
    ("three-car-garage", 12.0, "w", 0, 5000, 512, False),
    ("small-retail-shop-building", 13.0, "w", 0, 5000, 512, False),
    # Waterfront & Street Props
    ("coconut-palm-tree", 11.5, "h", 0, 5000, 512, False),
    ("lifeguard-tower", 5.8, "h", 0, 4500, 512, False),
    ("luxury-motor-yacht", 19.0, "len", 0, 6000, 512, False),
    ("modern-led-street-light", 7.4, "h", 0, 2800, 512, False),
    ("double-arm-street-lamp", 7.8, "h", 0, 3200, 512, False),
    ("three-lamp-traffic-light", 1.15, "h", 0, 2500, 512, False),
    ("bus-stop-shelter", 2.9, "h", 0, 3500, 512, False),
    ("wooden-park-bench", 1.9, "w", 0, 2500, 512, False),
    ("red-fire-hydrant", 0.88, "h", 0, 2000, 512, False),
    ("red-octagonal-stop-sign", 2.75, "h", 0, 1800, 512, False),
]


def downscale_images(max_sz):
    for img in list(bpy.data.images):
        if img.size[0] <= 0 or img.size[1] <= 0:
            continue
        w, h = img.size[0], img.size[1]
        if max(w, h) > max_sz:
            scale = max_sz / float(max(w, h))
            nw = max(64, int(w * scale))
            nh = max(64, int(h * scale))
            img.scale(nw, nh)
            img.pack()


def bbox_world(objs):
    mn = mathutils.Vector((1e9, 1e9, 1e9))
    mx = mathutils.Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for c in o.bound_box:
            v = o.matrix_world @ mathutils.Vector(c)
            mn.x = min(mn.x, v.x); mn.y = min(mn.y, v.y); mn.z = min(mn.z, v.z)
            mx.x = max(mx.x, v.x); mx.y = max(mx.y, v.y); mx.z = max(mx.z, v.z)
    return mn, mx


def estimate_wheels_and_split(obj, mn, mx):
    """Estimate the 4 wheel centers on a normalized vehicle mesh (Blender Z-up, nose -Y)."""
    w = mx.x - mn.x
    l = mx.y - mn.y
    h = mx.z - mn.z
    verts_world = [obj.matrix_world @ v.co for v in obj.data.vertices]
    # Low lateral vertices belong to tires/rims
    low_z = mn.z + h * 0.34
    side_x = w * 0.24
    front_pts = [v for v in verts_world if v.z < low_z and v.y < 0 and abs(v.x) > side_x]
    back_pts = [v for v in verts_world if v.z < low_z and v.y > 0 and abs(v.x) > side_x]
    if len(front_pts) < 40 or len(back_pts) < 40:
        return None
    # Use bounding box of wheel clusters for robust center & radius
    def wheel_stats(pts):
        # Filter outliers by taking inner band along Y
        ys = sorted(v.y for v in pts)
        y_med = ys[len(ys) // 2]
        band = [v for v in pts if abs(v.y - y_med) < l * 0.14]
        if len(band) < 20:
            band = pts
        # Left (+X in Blender? check later: Godot X = Blender X)
        zs = [v.z for v in band]
        ys_b = [v.y for v in band]
        xs_abs = [abs(v.x) for v in band]
        r = max(0.24, min(0.56, (max(ys_b) - min(ys_b)) * 0.48))
        return (sum(xs_abs) / len(xs_abs), (min(ys_b) + max(ys_b)) * 0.5, r)

    fx, fy, fr = wheel_stats(front_pts)
    bx, by, br = wheel_stats(back_pts)
    w_rad = round((fr + br) * 0.5, 3)
    wx = round(max(fx, bx), 3)
    # In Godot: X = Blender X, Y = Blender Z, Z = -Blender Y
    return {
        "radius": w_rad,
        "track_half": wx,
        "front_z": round(-fy, 3),
        "back_z": round(-by, 3),
        "center_y": round(w_rad, 3),
    }


def optimize_mint(spec):
    slug, target, axis, rot_z_deg, target_tris, tex_max, do_wheels = spec
    src = f"/tmp/hd_src/mint/{slug}.glb"
    if not os.path.exists(src):
        print("MISSING SRC:", slug)
        return None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not objs:
        return None
    # Rotate if needed
    if rot_z_deg != 0:
        for o in objs:
            o.rotation_euler.z += math.radians(rot_z_deg)
        bpy.context.view_layer.update()
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    mn, mx = bbox_world(objs)
    sz = mx - mn
    cur = sz.y if axis == "len" else (sz.z if axis == "h" else sz.x)
    sc = target / max(cur, 1e-4)
    for o in objs:
        o.scale = (o.scale.x * sc, o.scale.y * sc, o.scale.z * sc)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    mn, mx = bbox_world(objs)
    cx = (mn.x + mx.x) * 0.5
    cy = (mn.y + mx.y) * 0.5
    off = mathutils.Vector((-cx, -cy, -mn.z))
    for o in objs:
        o.location += off
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)

    # Decimate cleanly while preserving UVs/silhouette
    cur_tris = sum(sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) for o in objs)
    if cur_tris > target_tris:
        ratio = max(0.18, float(target_tris) / float(cur_tris))
        for o in objs:
            m = o.modifiers.new("Dec", "DECIMATE")
            m.ratio = ratio
            m.use_collapse_triangulate = True
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier="Dec")

    # Smooth shading gives sleek curved car paint reflections instead of faceted polygons!
    for o in objs:
        if any(k in slug for k in ["car", "coupe", "suv", "taxi", "ambulance", "van", "truck", "bike", "motorcycle", "yacht", "wheel", "hydrant"]):
            for p in o.data.polygons:
                p.use_smooth = True

    downscale_images(tex_max)
    mn, mx = bbox_world(objs)
    wheel_info = estimate_wheels_and_split(objs[0], mn, mx) if do_wheels else None

    out = os.path.join(OUT_DIR, f"{slug}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out,
        export_format="GLB",
        export_apply=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
    )
    final_tris = sum(sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) for o in objs)
    kb = os.path.getsize(out) // 1024
    print(f"EXPORTED {slug}: {cur_tris}->{final_tris} tris, {kb}KB, size_godot=({mx.x-mn.x:.2f}, {mx.z-mn.z:.2f}, {mx.y-mn.y:.2f})")
    return {
        "width": round(mx.x - mn.x, 3),
        "height": round(mx.z - mn.z, 3),
        "length": round(mx.y - mn.y, 3),
        "wheels": wheel_info,
        "kb": kb,
        "tris": final_tris,
    }


def optimize_car_concept():
    src = "/tmp/hd_src/CarConcept.glb"
    if not os.path.exists(src):
        return None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    mn, mx = bbox_world(objs)
    # Scale to 4.55m length
    cur_len = mx.y - mn.y
    sc = 4.55 / max(cur_len, 1e-4)
    # Parent empty or transform root objects
    roots = [o for o in bpy.context.scene.objects if o.parent is None]
    for r in roots:
        r.scale = (r.scale.x * sc, r.scale.y * sc, r.scale.z * sc)
    bpy.context.view_layer.update()
    mn, mx = bbox_world(objs)
    cx = (mn.x + mx.x) * 0.5
    cy = (mn.y + mx.y) * 0.5
    off = mathutils.Vector((-cx, -cy, -mn.z))
    for r in roots:
        r.location += off
    bpy.context.view_layer.update()

    # Decimate heavy parts aggressively to keep mobile 60 FPS while preserving crisp silhouette
    cur_tris = sum(sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) for o in objs)
    ratio = 28000.0 / max(cur_tris, 1.0)
    for o in objs:
        otris = sum(max(0, len(p.vertices) - 2) for p in o.data.polygons)
        if otris > 600:
            m = o.modifiers.new("Dec", "DECIMATE")
            # Keep glass, steering wheel, and outer body slightly higher detail
            nm = o.name.lower()
            r_loc = min(0.65, ratio * (1.8 if ("body" in nm or "steering" in nm or "wheel" in nm) else 0.75))
            m.ratio = max(0.08, r_loc)
            bpy.context.view_layer.objects.active = o
            try:
                bpy.ops.object.modifier_apply(modifier="Dec")
            except Exception:
                pass

    downscale_images(512)
    mn, mx = bbox_world(objs)
    out = os.path.join(OUT_DIR, "car_concept.glb")
    bpy.ops.export_scene.gltf(
        filepath=out,
        export_format="GLB",
        export_apply=False,
        export_materials="EXPORT",
        export_image_format="JPEG",
    )
    final_tris = sum(sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) for o in objs)
    kb = os.path.getsize(out) // 1024
    print(f"EXPORTED car_concept: {cur_tris}->{final_tris} tris, {kb}KB, size_godot=({mx.x-mn.x:.2f}, {mx.z-mn.z:.2f}, {mx.y-mn.y:.2f})")
    return {
        "width": round(mx.x - mn.x, 3),
        "height": round(mx.z - mn.z, 3),
        "length": round(mx.y - mn.y, 3),
        "kb": kb,
        "tris": final_tris,
    }


def main():
    meta = {}
    for spec in MINT_SPECS:
        try:
            res = optimize_mint(spec)
            if res:
                meta[spec[0]] = res
        except Exception as e:
            print("ERR", spec[0], e)
    try:
        cc = optimize_car_concept()
        if cc:
            meta["car_concept"] = cc
    except Exception as e:
        print("ERR car_concept", e)

    with open(os.path.join(OUT_DIR, "asset_bounds.json"), "w") as f:
        json.dump(meta, f, indent=2)
    print(f"DONE! Optimized {len(meta)} HD assets.")


if __name__ == "__main__":
    main()
