"""Headless Blender 4.0 builder for custom Sunbay Drift GLB models:
sport_bike, open_garage, car_cockpit, steering_wheel, coastal_lamp, seaside_pier.
"""
import math
import os
import bpy
import bmesh

OUT_DIR = "/home/antigravity/sunbay_city/assets/models/custom"
os.makedirs(OUT_DIR, exist_ok=True)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, color, metallic=0.0, roughness=0.5, emission=None, emission_strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None and emission_strength > 0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m


def box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), m=None, bevel=0.015):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        b = o.modifiers.new("Bevel", "BEVEL")
        b.width = min(bevel, min(size) * 0.25)
        b.segments = 2
        bpy.ops.object.modifier_apply(modifier="Bevel")
    if m:
        o.data.materials.append(m)
    return o


def cyl(name, r, depth, loc=(0, 0, 0), rot=(0, 0, 0), verts=20, m=None, r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    if m:
        o.data.materials.append(m)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def export(filename):
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_materials="EXPORT")
    print(f"Exported {filename} ({os.path.getsize(path)//1024} KB)")


def build_sport_bike():
    clear()
    # Blender forward = -Y (becomes Godot +Z)
    paint = mat("BikePaint", (0.86, 0.14, 0.12), metallic=0.72, roughness=0.20)
    dark = mat("BikeDark", (0.09, 0.10, 0.12), metallic=0.55, roughness=0.38)
    rubber = mat("BikeTire", (0.05, 0.05, 0.055), roughness=0.86)
    chrome = mat("BikeChrome", (0.80, 0.82, 0.86), metallic=0.95, roughness=0.18)
    seat_m = mat("BikeSeat", (0.10, 0.10, 0.11), roughness=0.72)
    glass = mat("BikeGlass", (0.12, 0.18, 0.24), roughness=0.08)
    head = mat("BikeHead", (1.0, 0.94, 0.80), emission=(1.0, 0.90, 0.72), emission_strength=6.0)
    tail = mat("BikeTail", (0.95, 0.10, 0.08), emission=(1.0, 0.08, 0.06), emission_strength=4.5)

    # Front & Rear tires
    for name, wy, wthick in (("RearWheel", 0.74, 0.19), ("FrontWheel", -0.76, 0.14)):
        cyl(name, 0.34, wthick, (0, wy, 0.34), rot=(0, math.pi / 2, 0), verts=24, m=rubber)
        cyl(name + "_Rim", 0.22, wthick + 0.015, (0, wy, 0.34), rot=(0, math.pi / 2, 0), verts=18, m=chrome)
        cyl(name + "_Disc", 0.16, wthick + 0.03, (0, wy, 0.34), rot=(0, math.pi / 2, 0), verts=16, m=dark)

    # Swingarm, engine block & chassis
    box("Swingarm", (0.28, 0.72, 0.10), (0, 0.38, 0.36), m=dark, bevel=0.02)
    box("Engine", (0.36, 0.56, 0.38), (0, 0.02, 0.50), m=dark, bevel=0.04)
    # Sculpted connected tank, fairing, seat & tail cowl
    box("Tank", (0.38, 0.72, 0.28), (0, -0.12, 0.82), rot=(0.08, 0, 0), m=paint, bevel=0.08)
    box("Fairing", (0.44, 0.54, 0.42), (0, -0.56, 0.74), rot=(0.30, 0, 0), m=paint, bevel=0.08)
    box("Windscreen", (0.32, 0.30, 0.22), (0, -0.60, 0.99), rot=(0.66, 0, 0), m=glass, bevel=0.03)
    # Continuous seat & rear tail cowl
    box("Seat", (0.29, 0.56, 0.12), (0, 0.36, 0.77), m=seat_m, bevel=0.03)
    box("Subframe", (0.24, 0.68, 0.14), (0, 0.46, 0.68), rot=(-0.12, 0, 0), m=dark, bevel=0.02)
    box("TailCowl", (0.29, 0.48, 0.16), (0, 0.74, 0.80), rot=(-0.14, 0, 0), m=paint, bevel=0.04)
    # Exhaust pipe
    cyl("Exhaust", 0.052, 0.78, (0.23, 0.54, 0.46), rot=(math.pi / 2 - 0.26, 0, 0), verts=14, m=chrome)
    # Inverted forks
    for sx in (-0.11, 0.11):
        cyl(f"Fork_{sx}", 0.026, 0.78, (sx, -0.64, 0.68), rot=(-0.38, 0, 0), verts=12, m=chrome)
    # Handlebars
    cyl("Bar", 0.022, 0.74, (0, -0.46, 1.00), rot=(0, math.pi / 2, 0), verts=12, m=dark)
    # Headlight & Taillight
    box("Headlight", (0.24, 0.08, 0.12), (0, -0.84, 0.82), rot=(0.2, 0, 0), m=head, bevel=0.02)
    box("Taillight", (0.20, 0.06, 0.08), (0, 1.00, 0.96), m=tail, bevel=0.02)
    export("sport_bike.glb")


def build_open_garage():
    clear()
    stucco = mat("GarageStucco", (0.86, 0.83, 0.78), roughness=0.82)
    trim = mat("GarageTrim", (0.18, 0.20, 0.23), metallic=0.35, roughness=0.42)
    floor_m = mat("GarageFloor", (0.34, 0.35, 0.37), roughness=0.78)
    wood = mat("GarageWood", (0.48, 0.33, 0.20), roughness=0.68)
    light_m = mat("GarageLight", (1.0, 0.95, 0.84), emission=(1.0, 0.94, 0.82), emission_strength=3.5)

    W, D, H = 6.2, 7.2, 3.2
    # Slab
    box("Floor", (W, D, 0.18), (0, 0, 0.09), m=floor_m, bevel=0.02)
    # Back & side walls (front -Y completely open so shiny sports cars sit clearly visible inside!)
    box("BackWall", (W, 0.32, H), (0, D / 2 - 0.16, H / 2), m=stucco, bevel=0.02)
    box("BackWoodAccent", (W - 0.8, 0.08, H - 0.6), (0, D / 2 - 0.34, H / 2), m=wood, bevel=0.01)
    box("WallL", (0.32, D, H), (-W / 2 + 0.16, 0, H / 2), m=stucco, bevel=0.02)
    box("WallR", (0.32, D, H), (W / 2 - 0.16, 0, H / 2), m=stucco, bevel=0.02)
    # Front lintel arch & fascia trim
    box("Roof", (W + 0.6, D + 0.8, 0.34), (0, -0.2, H + 0.17), m=stucco, bevel=0.03)
    box("Fascia", (W + 0.68, D + 0.88, 0.12), (0, -0.2, H + 0.34), m=trim, bevel=0.02)
    # Interior fluorescent LED bar strip on ceiling
    box("LightBar", (2.6, 0.18, 0.06), (0, -0.4, H - 0.03), m=light_m, bevel=0.01)
    # Front low corner wheel stops
    box("WheelStop", (3.6, 0.22, 0.12), (0, 2.2, 0.22), m=trim, bevel=0.02)
    export("open_garage.glb")


def build_car_cockpit():
    clear()
    dash = mat("DashMatte", (0.08, 0.09, 0.11), roughness=0.72)
    trim = mat("DashTrim", (0.20, 0.22, 0.26), metallic=0.65, roughness=0.32)
    screen = mat("DashScreen", (0.08, 0.24, 0.34), emission=(0.24, 0.68, 0.92), emission_strength=2.2)
    red_acc = mat("DashRed", (0.85, 0.16, 0.14), roughness=0.35)

    # Wide dashboard cowl sitting cleanly at bottom edge of FP windshield camera
    box("DashMain", (1.68, 0.44, 0.28), (0, -0.58, -0.34), m=dash, bevel=0.04)
    box("DashTopHood", (0.58, 0.34, 0.12), (-0.36, -0.58, -0.18), m=dash, bevel=0.03)
    box("SpeedoScreen", (0.42, 0.02, 0.10), (-0.36, -0.42, -0.19), m=screen, bevel=0.005)
    box("CenterInfotainment", (0.30, 0.03, 0.16), (0.08, -0.40, -0.22), m=screen, bevel=0.008)
    box("TrimStrip", (1.58, 0.03, 0.024), (0, -0.37, -0.28), m=trim, bevel=0.005)
    box("AccentStripe", (0.36, 0.025, 0.015), (-0.36, -0.365, -0.26), m=red_acc, bevel=0.003)
    # Left & Right A-pillars framing windshield view
    box("PillarL", (0.08, 0.10, 0.78), (-0.80, -0.52, 0.14), rot=(-0.22, -0.16, 0), m=dash, bevel=0.02)
    box("PillarR", (0.08, 0.10, 0.78), (0.80, -0.52, 0.14), rot=(-0.22, 0.16, 0), m=dash, bevel=0.02)
    box("RoofHeader", (1.64, 0.14, 0.07), (0, -0.44, 0.50), m=dash, bevel=0.02)
    # Subtle rear-view mirror
    box("MirrorStem", (0.025, 0.08, 0.07), (0, -0.46, 0.43), m=trim, bevel=0.004)
    box("MirrorBody", (0.24, 0.04, 0.07), (0, -0.44, 0.37), m=dash, bevel=0.01)
    export("car_cockpit.glb")


def build_steering_wheel():
    clear()
    leather = mat("WheelLeather", (0.07, 0.075, 0.085), roughness=0.58)
    metal = mat("WheelMetal", (0.68, 0.72, 0.76), metallic=0.88, roughness=0.28)
    red_top = mat("WheelRed", (0.90, 0.16, 0.12), roughness=0.35)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.175, minor_radius=0.021, location=(0, 0, 0), rotation=(math.pi / 2, 0, 0))
    rim = bpy.context.active_object
    rim.name = "Rim"
    rim.data.materials.append(leather)
    cyl("Hub", 0.068, 0.05, (0, 0.01, 0), rot=(math.pi / 2, 0, 0), verts=18, m=leather)
    box("SpokeL", (0.14, 0.025, 0.036), (-0.09, 0.005, -0.01), m=metal, bevel=0.006)
    box("SpokeR", (0.14, 0.025, 0.036), (0.09, 0.005, -0.01), m=metal, bevel=0.006)
    box("SpokeB", (0.036, 0.025, 0.14), (0, 0.005, -0.09), m=metal, bevel=0.006)
    box("TopMarker", (0.032, 0.046, 0.046), (0, 0, 0.175), m=red_top, bevel=0.005)
    export("steering_wheel.glb")


def build_coastal_lamp():
    clear()
    pole = mat("LampSteel", (0.20, 0.23, 0.27), metallic=0.80, roughness=0.38)
    bulb = mat("LampLED", (1.0, 0.94, 0.80), emission=(1.0, 0.92, 0.72), emission_strength=4.5)
    cyl("Base", 0.20, 0.45, (0, 0, 0.225), verts=10, m=pole, r2=0.13)
    cyl("Pole", 0.08, 6.2, (0, 0, 3.3), verts=12, m=pole, r2=0.055)
    box("Arm", (0.09, 1.45, 0.09), (0, -0.68, 6.35), m=pole, bevel=0.015)
    box("Head", (0.32, 0.60, 0.10), (0, -1.28, 6.30), m=pole, bevel=0.02)
    box("Lens", (0.24, 0.46, 0.04), (0, -1.28, 6.24), m=bulb, bevel=0.005)
    export("coastal_lamp.glb")


if __name__ == "__main__":
    build_sport_bike()
    build_open_garage()
    build_car_cockpit()
    build_steering_wheel()
    build_coastal_lamp()
    print("All custom Sunbay Drift GLBs built!")
