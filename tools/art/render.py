"""Models and renders every picture in the game with Blender. All geometry is
built by this script, so the art is original and can be regenerated:

    blender -b --python tools/art/render.py -- <target> [--samples N]

targets: bg1 bg2 bg3 sentry1 sentry2 sentry3 player

The camera matches the game's three-lane perspective exactly, so shapes can be
described in the game's 1280x720 screen pixels at a chosen depth.
"""

import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
TARGET = ARGS[0]
SAMPLES = int(ARGS[ARGS.index("--samples") + 1]) if "--samples" in ARGS else 48
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art")

# Must match src/view/look.gd.
FOCAL = 1000.0          # pixels at 1280x720
EYE = 6.0               # camera height
HORIZON = 31.6          # screen row of the horizon
LANE_WIDTH = 2.0 * 252.0 / (318.0 - HORIZON) * EYE / 3.0
SCALE = 1.5             # art is rendered at 1920x1080 for crisp scaling
MARGIN = 40.0           # overscan so screen shake never shows an edge


def world(sx, sy, depth):
    """World point that appears at screen pixel (sx, sy) at this depth."""
    return Vector(((sx - 640.0) * depth / FOCAL, depth, EYE - (sy - HORIZON) * depth / FOCAL))


def screen(point):
    return (640.0 + FOCAL * point.x / point.y, HORIZON + FOCAL * (EYE - point.z) / point.y)


def linear(hex_color):
    def channel(c):
        c /= 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return tuple(channel(int(hex_color[i:i + 2], 16)) for i in (0, 2, 4)) + (1.0,)


# --- materials ---------------------------------------------------------------

FOG = {"color": linear("0b1020"), "start": 1e9, "end": 2e9}
_materials = {}


def _fog_wrap(tree, shader_socket):
    """Fade far surfaces into the fog colour (only used by backgrounds)."""
    nodes, links = tree.nodes, tree.links
    out = nodes.new("ShaderNodeOutputMaterial")
    if FOG["start"] > 1e8:
        links.new(shader_socket, out.inputs["Surface"])
        return
    cam = nodes.new("ShaderNodeCameraData")
    ramp = nodes.new("ShaderNodeMapRange")
    ramp.inputs["From Min"].default_value = FOG["start"]
    ramp.inputs["From Max"].default_value = FOG["end"]
    ramp.inputs["To Max"].default_value = 0.82
    links.new(cam.outputs["View Distance"], ramp.inputs["Value"])
    haze = nodes.new("ShaderNodeEmission")
    haze.inputs["Color"].default_value = FOG["color"]
    mix = nodes.new("ShaderNodeMixShader")
    links.new(ramp.outputs["Result"], mix.inputs["Fac"])
    links.new(shader_socket, mix.inputs[1])
    links.new(haze.outputs["Emission"], mix.inputs[2])
    links.new(mix.outputs["Shader"], out.inputs["Surface"])


def metal(color, rough=0.42, metallic=0.85, wear=1.0):
    """Painted or bare metal with mottled colour, scratches and fine dents."""
    key = ("m", color, rough, metallic, wear)
    if key in _materials:
        return _materials[key]
    mat = bpy.data.materials.new("metal_" + color)
    mat.use_nodes = True
    tree = mat.node_tree
    nodes, links = tree.nodes, tree.links
    nodes.clear()
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    coord = nodes.new("ShaderNodeNewGeometry")

    big = nodes.new("ShaderNodeTexNoise")
    big.inputs["Scale"].default_value = 1.3
    big.inputs["Detail"].default_value = 9.0
    big.inputs["Roughness"].default_value = 0.68
    links.new(coord.outputs["Position"], big.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    base = linear(color)
    dark = tuple(c * (1.0 - 0.55 * wear) for c in base[:3]) + (1.0,)
    light = tuple(min(c * (1.0 + 0.35 * wear), 1.0) for c in base[:3]) + (1.0,)
    ramp.color_ramp.elements[0].position = 0.36
    ramp.color_ramp.elements[0].color = dark
    ramp.color_ramp.elements[1].position = 0.66
    ramp.color_ramp.elements[1].color = light
    mid = ramp.color_ramp.elements.new(0.5)
    mid.color = base
    links.new(big.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    fine = nodes.new("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value = 7.0
    fine.inputs["Detail"].default_value = 6.0
    links.new(coord.outputs["Position"], fine.inputs["Vector"])
    rough_map = nodes.new("ShaderNodeMapRange")
    rough_map.inputs["From Min"].default_value = 0.3
    rough_map.inputs["From Max"].default_value = 0.7
    rough_map.inputs["To Min"].default_value = max(rough - 0.18 * wear, 0.05)
    rough_map.inputs["To Max"].default_value = min(rough + 0.22 * wear, 1.0)
    links.new(fine.outputs["Fac"], rough_map.inputs["Value"])
    links.new(rough_map.outputs["Result"], bsdf.inputs["Roughness"])
    bsdf.inputs["Metallic"].default_value = metallic

    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.22 * wear
    bump.inputs["Distance"].default_value = 0.08
    links.new(fine.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    _fog_wrap(tree, bsdf.outputs["BSDF"])
    _materials[key] = mat
    return mat


def glow(color, strength=6.0):
    key = ("e", color, strength)
    if key in _materials:
        return _materials[key]
    mat = bpy.data.materials.new("glow_" + color)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    emit = tree.nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = linear(color)
    emit.inputs["Strength"].default_value = strength
    _fog_wrap(tree, emit.outputs["Emission"])
    _materials[key] = mat
    return mat


def liquid(color, strength):
    """Glowing coolant: cloudy, brighter in some places than others."""
    key = ("l", color, strength)
    if key in _materials:
        return _materials[key]
    mat = bpy.data.materials.new("liquid_" + color)
    mat.use_nodes = True
    tree = mat.node_tree
    nodes, links = tree.nodes, tree.links
    nodes.clear()
    coord = nodes.new("ShaderNodeNewGeometry")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 1.6
    noise.inputs["Detail"].default_value = 6.0
    links.new(coord.outputs["Position"], noise.inputs["Vector"])
    level = nodes.new("ShaderNodeMapRange")
    level.inputs["From Min"].default_value = 0.34
    level.inputs["From Max"].default_value = 0.68
    level.inputs["To Min"].default_value = strength * 0.08
    level.inputs["To Max"].default_value = strength * 1.5
    links.new(noise.outputs["Fac"], level.inputs["Value"])
    emit = nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = linear(color)
    links.new(level.outputs["Result"], emit.inputs["Strength"])
    _fog_wrap(tree, emit.outputs["Emission"])
    _materials[key] = mat
    return mat


# --- geometry ----------------------------------------------------------------

PARTS = {}              # part name -> objects
_part = "body"


def part(name):
    global _part
    _part = name
    PARTS.setdefault(name, [])


def _finish(name, bm, mat, bevel=0.0, smooth=False, segments=2):
    mesh = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
    if bevel > 0.0:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(35)
    PARTS.setdefault(_part, []).append(obj)
    return obj


def prism(points, depth, thickness, mat, bevel=0.06):
    """Extrude a screen-space outline: its front face lands exactly on `points`."""
    bm = bmesh.new()
    front = [bm.verts.new(world(x, y, depth)) for x, y in points]
    back = [bm.verts.new(world(x, y, depth) + Vector((0, thickness, 0))) for x, y in points]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    count = len(points)
    for i in range(count):
        bm.faces.new((front[i], back[i], back[(i + 1) % count], front[(i + 1) % count]))
    return _finish("prism", bm, mat, bevel)


def box(center, size, mat, bevel=0.04, rotation=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    matrix = Matrix.Translation(center)
    if rotation is not None:
        matrix = matrix @ rotation
    matrix = matrix @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bm.transform(matrix)
    return _finish("box", bm, mat, bevel)


def tube(start, end, radius, mat, sides=24, radius_end=None, bevel=0.02):
    start, end = Vector(start), Vector(end)
    axis = end - start
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=radius,
                          radius2=radius if radius_end is None else radius_end, depth=axis.length)
    rotation = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix().to_4x4()
    bm.transform(Matrix.Translation((start + end) * 0.5) @ rotation)
    obj = _finish("tube", bm, mat, bevel)
    for poly in obj.data.polygons:
        poly.use_smooth = len(poly.vertices) == 4
    return obj


def ball(center, radius, mat, squash=(1.0, 1.0, 1.0)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=16, radius=radius)
    bm.transform(Matrix.Translation(center) @ Matrix.Diagonal((squash[0], squash[1], squash[2], 1.0)))
    return _finish("ball", bm, mat, 0.0, smooth=True)


def ring(center, radius, thickness, mat, sides=64, arc=(0.0, math.tau)):
    """A torus segment facing the camera."""
    bm = bmesh.new()
    cross = 10
    steps = max(int(sides * (arc[1] - arc[0]) / math.tau), 3)
    full = arc[1] - arc[0] >= math.tau - 1e-3
    rows = []
    for i in range(steps if full else steps + 1):
        angle = arc[0] + (arc[1] - arc[0]) * i / steps
        out = Vector((math.cos(angle), 0, math.sin(angle)))
        row = []
        for j in range(cross):
            a = math.tau * j / cross
            row.append(bm.verts.new(Vector(center) + out * (radius + math.cos(a) * thickness)
                                    + Vector((0, math.sin(a) * thickness, 0))))
        rows.append(row)
    for i in range(len(rows) if full else len(rows) - 1):
        a, b = rows[i], rows[(i + 1) % len(rows)]
        for j in range(cross):
            bm.faces.new((a[j], b[j], b[(j + 1) % cross], a[(j + 1) % cross]))
    return _finish("ring", bm, mat, 0.0, smooth=True)


def rivets(points, depth, radius, mat):
    for x, y in points:
        ball(world(x, y, depth), radius, mat, (1.0, 0.6, 1.0))


def inset(points, amount):
    """Shrink an outline toward its middle by `amount` pixels."""
    cx = sum(p[0] for p in points) / len(points)
    cy = sum(p[1] for p in points) / len(points)
    result = []
    for x, y in points:
        d = math.hypot(x - cx, y - cy) or 1.0
        k = max(d - amount, 0.0) / d
        result.append((cx + (x - cx) * k, cy + (y - cy) * k))
    return result


def armour(points, depth, thickness, plate, trim, rim=7.0, bevel=0.09, bolts=True):
    """A layered armour panel: dark seam, raised face and corner bolts."""
    prism(points, depth, thickness, trim, bevel)
    face = inset(points, rim)
    prism(face, depth - 0.14, 0.2, plate, bevel * 0.8)
    if bolts:
        rivets(inset(points, rim + 6.0), depth - 0.17, 0.05, trim)


def mirrored(points):
    return [(1280.0 - x, y) for x, y in reversed(points)]


# --- scene -------------------------------------------------------------------

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.02
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"

    width = int((1280 + 2 * MARGIN) * SCALE)
    height = int((720 + 2 * MARGIN) * SCALE)
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    camera = bpy.data.cameras.new("camera")
    camera.sensor_fit = "HORIZONTAL"
    camera.sensor_width = 36.0
    camera.lens = FOCAL * SCALE * 36.0 / width
    camera.shift_y = -(height * 0.5 - (HORIZON + MARGIN) * SCALE) / width
    cam = bpy.data.objects.new("camera", camera)
    cam.location = (0, 0, EYE)
    cam.rotation_euler = (math.radians(90), 0, 0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene


def sky(color, strength):
    scene = bpy.context.scene
    env = bpy.data.worlds.new("world")
    env.use_nodes = True
    background = env.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = linear(color)
    background.inputs["Strength"].default_value = strength
    scene.world = env


def area(location, target, color, power, size):
    light = bpy.data.lights.new("area", "AREA")
    light.color = linear(color)[:3]
    light.energy = power
    light.size = size
    obj = bpy.data.objects.new("area", light)
    obj.location = location
    obj.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    obj.visible_camera = False
    bpy.context.scene.collection.objects.link(obj)


def render_to(path, border=None):
    scene = bpy.context.scene
    render = scene.render
    render.use_border = border is not None
    render.use_crop_to_border = border is not None
    if border is not None:
        x0, y0, x1, y1 = border  # canvas pixels, origin top left
        render.border_min_x = x0 / render.resolution_x
        render.border_max_x = x1 / render.resolution_x
        render.border_min_y = 1.0 - y1 / render.resolution_y
        render.border_max_y = 1.0 - y0 / render.resolution_y
    render.filepath = path
    bpy.ops.render.render(write_still=True)


def part_border(objects, pad=6):
    """Canvas rectangle covering these objects."""
    xs, ys = [], []
    deps = bpy.context.evaluated_depsgraph_get()
    for obj in objects:
        mesh = obj.evaluated_get(deps).to_mesh()
        for vertex in mesh.vertices:
            sx, sy = screen(obj.matrix_world @ vertex.co)
            xs.append((sx + MARGIN) * SCALE)
            ys.append((sy + MARGIN) * SCALE)
    render = bpy.context.scene.render
    return (max(int(min(xs)) - pad, 0), max(int(min(ys)) - pad, 0),
            min(int(max(xs)) + pad, render.resolution_x), min(int(max(ys)) + pad, render.resolution_y))


def render_parts(folder, names, hide_with=None):
    """One transparent sprite per part, plus where each one belongs on screen."""
    os.makedirs(folder, exist_ok=True)
    bpy.context.scene.render.film_transparent = True
    manifest = {}
    everything = [o for objects in PARTS.values() for o in objects]
    bpy.context.view_layer.update()
    for name in names:
        hidden = set((hide_with or {}).get(name, []))
        for other, objects in PARTS.items():
            for obj in objects:
                obj.hide_render = other in hidden
                obj.visible_camera = other == name
        border = part_border(PARTS[name])
        render_to(os.path.join(folder, name + ".png"), border)
        manifest[name] = {"x": border[0] / SCALE - MARGIN, "y": border[1] / SCALE - MARGIN}
    for obj in everything:
        obj.hide_render = False
        obj.visible_camera = True
    with open(os.path.join(folder, "layout.json"), "w") as handle:
        json.dump({"scale": SCALE, "parts": manifest}, handle, indent=1, sort_keys=True)


# --- the reactor hall --------------------------------------------------------

THEMES = {
    "bg1": {"accent": "ffa22e", "cool": "3fb6e8", "fog": "0c1526", "plate": "333e50", "wall": "222b3b",
            "key": "cfe2ff"},
    "bg2": {"accent": "ff6a3d", "cool": "35d9a6", "fog": "0d1c1c", "plate": "33403f", "wall": "1f2e2f",
            "key": "d6fff0"},
    "bg3": {"accent": "ff2f4a", "cool": "a45cff", "fog": "1a0b18", "plate": "3a2e3b", "wall": "2a1c2a",
            "key": "ffd9e2"},
}


def build_hall(theme):
    random.seed(11)
    part("hall")
    FOG.update(color=linear(theme["fog"]), start=13.0, end=40.0)
    plate = metal(theme["plate"], rough=0.34, metallic=0.9)
    plate_mid = metal(theme["plate"], rough=0.5, metallic=0.7, wear=1.4)
    wall = metal(theme["wall"], rough=0.55, metallic=0.75)
    dark = metal("10141c", rough=0.6, metallic=0.6)
    pipe = metal("5b6577", rough=0.3, metallic=1.0)
    hazard = metal("d89a14", rough=0.45, metallic=0.2, wear=1.5)
    black = metal("0a0c10", rough=0.5, metallic=0.3)
    accent = glow(theme["accent"], 9.0)
    accent_soft = glow(theme["accent"], 3.0)
    cool = glow(theme["cool"], 5.0)
    half = LANE_WIDTH * 1.5
    far = EYE * FOCAL / (318.0 - HORIZON)

    # Under-floor, visible in the seams.
    box((0, 15, -0.9), (60, 30, 0.2), black, 0)
    for y in (10.2, 13.4, 17.0, 20.0):
        tube((-half, y, -0.5), (half, y, -0.5), 0.14, pipe)
        box((0, y + 0.5, -0.62), (half * 2, 0.05, 0.05), accent_soft, 0)

    # The three lanes: bevelled deck plates with inner panels and bolts.
    for lane in (-1, 0, 1):
        x = lane * LANE_WIDTH
        y = 7.6
        index = 0
        while y < far - 0.3:
            length = min(1.9, far - y)
            mat = plate_mid if (index + lane) % 3 == 0 else plate
            box((x, y + length / 2, -0.11), (LANE_WIDTH - 0.16, length - 0.09, 0.22), mat, 0.05)
            box((x, y + length / 2, 0.012), (LANE_WIDTH - 0.85, length - 0.55, 0.02), plate_mid, 0.008)
            for dx in (-1, 1):
                for dy in (0.17, length - 0.17):
                    ball((x + dx * (LANE_WIDTH / 2 - 0.27), y + dy, 0.0), 0.055, pipe, (1, 1, 0.5))
            if index % 2 == 0:
                for k in range(5):
                    box((x - 0.5 + k * 0.25, y + length * 0.5, 0.024), (0.1, length * 0.3, 0.012), black, 0.004)
            y += length
            index += 1
    for edge in (-1.5, -0.5, 0.5, 1.5):
        x = edge * LANE_WIDTH
        box((x, (7.6 + far) / 2, 0.0), (0.16, far - 7.6, 0.06), dark, 0.02)
        y = 7.8
        while y < far - 0.6:
            box((x, y + 0.35, 0.036), (0.045, 0.62, 0.02), cool, 0)
            y += 0.95

    # Hazard lip at the far end, where the sentry stands.
    for i in range(28):
        x = -half + (i + 0.5) * half * 2 / 28
        box((x, far + 0.22, 0.03), (half * 2 / 28, 0.42, 0.1), hazard if i % 2 == 0 else black, 0.015)
    box((0, far + 0.65, -0.1), (half * 2 + 0.6, 0.5, 0.35), dark, 0.08)

    # Side trenches: kerb, pipework and lamps beside the deck.
    for side in (-1, 1):
        x = side * (half + 0.28)
        box((x, 14.5, 0.08), (0.34, 15, 0.34), wall, 0.07)
        for i in range(12):
            y = 8.0 + i * 1.15
            box((x - side * 0.19, y, 0.12), (0.03, 0.4, 0.07), accent_soft, 0)
        for k, (offset, z, radius) in enumerate(((1.0, -0.35, 0.34), (1.8, -0.1, 0.22), (2.45, 0.25, 0.3))):
            tube((side * (half + offset), 7, z), (side * (half + offset), 26, z), radius, pipe if k != 1 else wall)
            y = 8.0 + k
            while y < 25:
                tube((side * (half + offset), y, z), (side * (half + offset), y + 0.22, z), radius * 1.3, dark)
                y += 2.6
        box((side * 11.0, 16, -0.6), (5.0, 22, 0.4), dark, 0.05)

    # Walls: ribbed pillars, recessed panels, conduits and lamps.
    for side in (-1, 1):
        box((side * 14.6, 20, 5), (0.6, 30, 14), dark, 0.05)
        for i, y in enumerate((11.0, 15.0, 19.0, 23.0, 27.0)):
            x = side * 11.6
            box((x, y, 3.4), (1.1, 0.9, 9.0), wall, 0.16)
            box((x - side * 0.6, y, 3.4), (0.18, 0.45, 8.2), dark, 0.05)
            box((x - side * 0.72, y - 0.12, 2.2 + (i % 2) * 0.5), (0.06, 0.12, 1.5), accent, 0)
            box((x, y, 0.2), (1.7, 1.3, 0.8), dark, 0.2)
            box((x, y, 6.6), (1.6, 1.2, 0.5), dark, 0.12)
            for k in range(4):
                box((side * 13.4, y + 2.0, 0.9 + k * 1.35), (0.5, 2.6, 1.05), wall if k % 2 else plate_mid, 0.1)
                box((side * 13.1, y + 2.0 + random.uniform(-0.8, 0.8), 0.9 + k * 1.35),
                    (0.05, 0.3, 0.07), cool if random.random() < 0.3 else accent_soft, 0)
        for z, radius in ((5.4, 0.28), (4.7, 0.16), (0.9, 0.2)):
            tube((side * 11.2, 8, z), (side * 11.2, 28, z), radius, pipe)
        # Coolant tanks glowing beside the far end.
        for k, (x, y, height) in enumerate(((7.9, 22.5, 3.6), (9.6, 19.0, 2.7))):
            x *= side
            tube((x, y, 0.0), (x, y, height), 0.62, liquid(theme["cool"] if k else theme["accent"], 1.7))
            for z in (0.0, height * 0.5, height):
                tube((x, y, z - 0.14), (x, y, z + 0.14), 0.76, dark)
            for a in range(6):
                angle = math.tau * a / 6
                tube((x + math.cos(angle) * 0.68, y + math.sin(angle) * 0.68, 0),
                     (x + math.cos(angle) * 0.68, y + math.sin(angle) * 0.68, height), 0.05, pipe, 8)

    # Far wall, with the reactor aperture the sentry is built into.
    wall_y = 27.5
    for i in range(-7, 8):
        for k in range(-1, 6):
            x, z = i * 2.3, k * 1.7 + 0.4
            if (x * x + (z - 2.6) ** 2) < 27:
                continue
            box((x, wall_y + random.uniform(-0.18, 0.12), z), (2.2, 0.5, 1.6), wall if (i + k) % 3 else plate_mid, 0.12)
            if random.random() < 0.12:
                box((x, wall_y - 0.45, z), (0.9, 0.06, 0.09), accent_soft, 0)
    box((0, wall_y + 1.6, 3), (34, 0.4, 16), dark, 0)
    centre = Vector((0, wall_y - 0.2, 2.6))
    ring(centre, 5.2, 0.34, pipe)
    ring(centre, 4.55, 0.16, dark)
    ring(centre, 3.9, 0.1, accent_soft)
    for i in range(24):
        angle = math.tau * i / 24
        out = Vector((math.cos(angle), 0, math.sin(angle)))
        middle = centre + out * 4.55
        box(middle, (0.95, 0.35, 0.34), wall, 0.08, Matrix.Rotation(-angle, 4, "Y"))
        if i % 3 == 0:
            ball(centre + out * 5.2 + Vector((0, -0.35, 0)), 0.14, accent)
    for i in range(12):
        angle = math.tau * (i + 0.5) / 12
        out = Vector((math.cos(angle), 0, math.sin(angle)))
        tube(centre + out * 1.5 + Vector((0, 0.9, 0)), centre + out * 4.3 + Vector((0, 0.2, 0)), 0.14, dark, 10)

    # The lift behind the sentry.
    lift_y = 26.6
    for x0, x1 in ((546, 566), (714, 734)):
        prism([(x0, 80), (x1, 80), (x1, 320), (x0, 320)], lift_y, 0.5, plate_mid, 0.1)
    prism([(546, 70), (734, 70), (714, 92), (566, 92)], lift_y - 0.1, 0.5, plate, 0.1)
    prism([(566, 92), (714, 92), (714, 318), (566, 318)], lift_y + 0.8, 0.1, liquid("9fd8ff", 0.35), 0)
    for k in range(9):
        y = 100 + k * 25
        prism([(566, y), (714, y), (714, y + 9), (566, y + 9)], lift_y + 0.5, 0.2, dark, 0.03)
    for x in (598, 638, 678):
        prism([(x, 92), (x + 5, 92), (x + 5, 318), (x, 318)], lift_y + 0.3, 0.15, pipe, 0.02)

    # Cables hanging from above.
    for i in range(16):
        x = random.choice((-1, 1)) * random.uniform(5.5, 10.5)
        y = random.uniform(14, 26)
        low = random.uniform(5.0, 6.6)
        tube((x, y, 12), (x + random.uniform(-0.6, 0.6), y, low), random.uniform(0.04, 0.11), black, 8)

    sky("1c2740", 1.0)
    area((-7, 4, 11), (1, 17, 0), theme["key"], 1300, 5)
    area((8, 9, 9), (-2, 18, 0), theme["cool"], 600, 4)
    for side in (-1, 1):
        area((side * 5, 19, 8), (side * 11, 25, 2), theme["cool"], 320, 3)
    area((0, 23.5, 6.5), (0, 16, 0), theme["accent"], 650, 3)
    for side in (-1, 1):
        area((side * 9.5, 24, 3.0), (side * 5, 27, 2), theme["accent"], 160, 1.5)
        area((side * 8.5, 13, 3.0), (side * 3, 15, 0), theme["cool"], 120, 2)
    area((0, 9, 7), (0, 13, 0), "ffffff", 130, 6)


def render_hall(name):
    reset()
    build_hall(THEMES[name])
    os.makedirs(OUT, exist_ok=True)
    scene = bpy.context.scene
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.quality = 90
    render_to(os.path.join(OUT, name + ".jpg"))


# --- the sentries ------------------------------------------------------------

SENTRIES = {
    "sentry1": {"plate": "5d7088", "second": "8a9bb4", "trim": "1b222e", "paint": "e0961c", "eye": "ffb02e"},
    "sentry2": {"plate": "8c3b2c", "second": "b8603a", "trim": "22161a", "paint": "d9d2c0", "eye": "35d9a6"},
    "sentry3": {"plate": "2b2733", "second": "4a4356", "trim": "0e0c12", "paint": "c8a03c", "eye": "ff2f4a"},
}

DEPTH = 22.0


def build_sentry(name, colors):
    plate = metal(colors["plate"], rough=0.36)
    second = metal(colors["second"], rough=0.32)
    trim = metal(colors["trim"], rough=0.5, metallic=0.7)
    paint = metal(colors["paint"], rough=0.45, metallic=0.35, wear=1.3)
    steel = metal("9aa6ba", rough=0.24, metallic=1.0)
    black = metal("07090c", rough=0.4, metallic=0.5)
    eye = glow(colors["eye"], 10.0)
    ember = glow(colors["eye"], 3.0)
    tier = {"sentry1": 1, "sentry2": 2, "sentry3": 3}[name]

    # --- body: legs, struts, torso, core socket, head
    part("body")
    for side in (-1, 1):
        flip = (lambda p: p) if side < 0 else mirrored
        # Anchor legs that grip the deck.
        armour(flip([(470, 186), (512, 168), (424, 118), (392, 134)]), DEPTH + 1.6, 0.7, trim, black, 5, bolts=False)
        armour(flip([(392, 118), (432, 108), (408, 250), (368, 256)]), DEPTH + 1.3, 0.8, plate, trim, 7)
        armour(flip([(366, 236), (412, 232), (400, 306), (346, 306)]), DEPTH + 1.0, 1.0, second, trim, 8)
        prism(flip([(338, 300), (408, 300), (416, 318), (330, 318)]), DEPTH + 0.9, 1.2, trim, 0.1)
        for k in range(3):
            tube(world(640 + side * (228 - k * 10), 130 + k * 34, DEPTH + 1.0),
                 world(640 + side * (150 - k * 8), 176 + k * 30, DEPTH + 1.4), 0.13, steel)
        ball(world(640 + side * 238, 118, DEPTH + 1.2), 0.42, steel)
        ball(world(640 + side * 252, 244, DEPTH + 0.9), 0.36, trim)

    torso = [(556, 118), (724, 118), (778, 158), (762, 240), (700, 280), (580, 280), (518, 240), (502, 158)]
    armour(torso, DEPTH + 0.5, 1.8, plate, trim, 10, 0.18)
    for side in (-1, 1):
        flip = (lambda p: p) if side < 0 else mirrored
        armour(flip([(514, 160), (560, 130), (586, 150), (576, 236), (528, 232)]), DEPTH + 0.15, 0.5, second, trim, 6)
        for k in range(5):
            prism(flip([(532, 176 + k * 10), (566, 180 + k * 10), (565, 184 + k * 10), (531, 180 + k * 10)]),
                  DEPTH - 0.05, 0.1, black, 0.01)
        prism(flip([(522, 228), (574, 232), (592, 262), (584, 268)]), DEPTH - 0.02, 0.2, paint, 0.03)
    armour([(588, 252), (692, 252), (676, 286), (604, 286)], DEPTH + 0.05, 0.6, second, trim, 5)
    for k in range(4):
        box(world(614 + k * 17, 268, DEPTH - 0.2), (0.14, 0.08, 0.3), ember, 0.02)

    # Core socket.
    core = world(640, 188, DEPTH + 0.25)
    tube(core + Vector((0, 0.5, 0)), core + Vector((0, 0.05, 0)), 1.12, black, 40)
    ring(core, 1.14, 0.12, steel)
    ring(core + Vector((0, 0.08, 0)), 0.82, 0.07, trim)
    for i in range(12):
        angle = math.tau * i / 12
        out = Vector((math.cos(angle), 0, math.sin(angle)))
        box(core + out * 0.98 + Vector((0, -0.04, 0)), (0.22, 0.16, 0.12), steel, 0.02,
            Matrix.Rotation(-angle, 4, "Y"))

    # Head with a visor.
    head = [(588, 122), (600, 94), (622, 84), (658, 84), (680, 94), (692, 122), (674, 138), (606, 138)]
    armour(head, DEPTH - 0.15, 1.0, second, trim, 6, 0.14, False)
    prism([(603, 108), (677, 108), (671, 123), (609, 123)], DEPTH - 0.42, 0.2, black, 0.03)
    prism([(560, 100), (598, 100), (592, 108), (566, 110)], DEPTH - 0.1, 0.4, trim, 0.03)
    prism(mirrored([(560, 100), (598, 100), (592, 108), (566, 110)]), DEPTH - 0.1, 0.4, trim, 0.03)
    for side in (-1, 1):
        tube(world(640 + side * 34, 90, DEPTH + 0.2), world(640 + side * 52, 62 - tier * 3, DEPTH + 0.5), 0.05, steel, 8)
        ball(world(640 + side * 52, 62 - tier * 3, DEPTH + 0.5), 0.09, eye)

    if tier >= 2:
        # The Warden carries a mortar rack on its back.
        for side in (-1, 1):
            for k in range(3):
                x = 640 + side * (74 + k * 24)
                tube(world(x, 128, DEPTH + 1.5), world(x + side * 12, 74 + k * 7, DEPTH + 1.1), 0.22, trim)
                tube(world(x + side * 10, 82 + k * 7, DEPTH + 1.12), world(x + side * 12, 72 + k * 7, DEPTH + 1.1),
                     0.26, paint)
                ball(world(x + side * 12.5, 71 + k * 7, DEPTH + 1.05), 0.12, ember)
    if tier >= 3:
        # The Overlord wears a crown of blades.
        for side in (-1, 1):
            for k, (tip_x, tip_y) in enumerate(((150, 36), (196, 62), (232, 96))):
                base = 640 + side * (38 + k * 30)
                prism([(base - 12, 104), (base + 12, 104), (640 + side * tip_x, tip_y)],
                      DEPTH + 1.8 + k * 0.1, 0.3, paint, 0.05)
        prism([(626, 84), (640, 46), (654, 84)], DEPTH + 0.1, 0.3, paint, 0.05)
        ball(world(640, 70, DEPTH - 0.1), 0.13, eye)

    # --- the visor light is separate so it can pulse
    part("visor")
    prism([(611, 112), (669, 112), (665, 119), (615, 119)], DEPTH - 0.47, 0.05, eye, 0.01)

    # --- sliding armour over the core
    for side, label in ((-1, "plate_left"), (1, "plate_right")):
        part(label)
        flip = (lambda p: p) if side < 0 else mirrored
        shape = flip([(640, 134), (606, 140), (580, 166), (574, 194), (586, 224), (612, 240), (640, 244)])
        armour(shape, DEPTH - 0.45, 0.35, second, trim, 7, 0.12)
        prism(flip([(628, 154), (612, 160), (596, 188), (612, 220), (628, 226), (612, 190)]),
              DEPTH - 0.66, 0.12, paint, 0.03)
        for k in range(3):
            box(world(640 - side * -1 * (30 + k * 7), 206 + k * 8, DEPTH - 0.62), (0.3, 0.05, 0.06), black, 0.01)

    # --- shoulder pods
    for side, label in ((-1, "pod_left"), (1, "pod_right")):
        part(label)
        flip = (lambda p: p) if side < 0 else mirrored
        pod = flip([(448, 136), (536, 128), (562, 168), (550, 228), (452, 234), (428, 180)])
        armour(pod, DEPTH - 0.3, 1.5, plate, trim, 9, 0.2)
        armour(flip([(458, 138), (530, 132), (542, 166), (444, 176)]), DEPTH - 0.62, 0.45, second, trim, 5)
        for k in range(3):
            prism(flip([(462 + k * 24, 190), (476 + k * 24, 190), (468 + k * 24, 216), (454 + k * 24, 216)]),
                  DEPTH - 0.55, 0.12, paint, 0.02)
        ball(world(640 + side * 190, 182, DEPTH - 0.6), 0.2, steel)
        for k in range(4):
            box(world(640 + side * (170 - k * 14), 226, DEPTH - 0.55), (0.16, 0.06, 0.09), ember, 0.01)

    # --- the three rail cannons, one per lane
    for lane, label in ((-1, "cannon_left"), (0, "cannon_centre"), (1, "cannon_right")):
        part(label)
        mx, my = (640, 290) if lane == 0 else (640 + lane * 152, 270)
        top = my - 62
        front = DEPTH - 0.95
        prism([(mx - 30, top - 6), (mx + 30, top - 6), (mx + 36, top + 16), (mx - 36, top + 16)],
              front, 0.9, trim, 0.14)
        tube(world(mx, top + 8, front + 0.35), world(mx, my - 4, front + 0.1), 0.44, plate, 32)
        for k in range(4):
            y = top + 20 + k * 10
            tube(world(mx, y, front + 0.3 - k * 0.05), world(mx, y + 5, front + 0.28 - k * 0.05), 0.55, steel, 32)
        for side in (-1, 1):
            prism([(mx + side * 20, top + 10), (mx + side * 29, top + 14), (mx + side * 17, my + 6),
                   (mx + side * 10, my + 2)], front - 0.45, 0.35, second, 0.05)
        muzzle = world(mx, my, front - 0.05)
        tube(muzzle + Vector((0, 0.3, 0.05)), muzzle + Vector((0, -0.08, -0.02)), 0.34, black, 32)
        ring(muzzle + Vector((0, -0.1, -0.02)), 0.34, 0.07, steel, 32)


def light_sentry(colors):
    sky("1a2338", 0.9)
    area((-9, 12, 11), (0, 22, 2), "dbe8ff", 1500, 4)
    area((11, 16, 5), (0, 22, 2), "6fc8ff", 700, 3)
    area((-10, 24.5, 6), (0, 22, 2), colors["eye"], 800, 2)
    area((9, 25, 7), (0, 22, 3), colors["eye"], 700, 2)
    area((2, 13, 0.5), (0, 22, 1), "ffb46a", 180, 3)
    area((0, 15, 8), (0, 22, 3), "ffffff", 260, 6)


def render_sentry(name):
    reset()
    build_sentry(name, SENTRIES[name])
    light_sentry(SENTRIES[name])
    names = ["body", "visor", "plate_left", "plate_right", "pod_left", "pod_right",
             "cannon_left", "cannon_centre", "cannon_right"]
    moving = ["plate_left", "plate_right", "cannon_left", "cannon_centre", "cannon_right", "visor"]
    render_parts(os.path.join(OUT, name), names,
                 {"body": moving + ["pod_left", "pod_right"],
                  "pod_left": moving, "pod_right": moving,
                  "plate_left": ["plate_right", "cannon_centre"], "plate_right": ["plate_left", "cannon_centre"]})


# --- the player --------------------------------------------------------------

def build_runner(pose):
    """An exo-suit seen from behind, feet at screen (640, 622)."""
    white = metal("e4edf8", rough=0.36, metallic=0.12, wear=0.55)
    suit = metal("46597c", rough=0.42, metallic=0.55)
    joint = metal("0d121b", rough=0.5, metallic=0.6)
    stripe = metal("ff8a2a", rough=0.4, metallic=0.3, wear=0.8)
    steel = metal("8d99ad", rough=0.25, metallic=1.0)
    light = glow("5ce7ff", 9.0)
    soft = glow("5ce7ff", 3.0)
    d = 10.25
    part(pose)

    spread = {"idle": 0, "fire": 6, "left": 10, "right": 10, "down": 14}[pose]
    crouch = {"idle": 0, "fire": 4, "left": 8, "right": 8, "down": 34}[pose]

    def body(points):
        return [(x, y + crouch) for x, y in points]

    for side in (-1, 1):
        cx = 640 + side * (20 + spread * 0.6)
        foot = 640 + side * (28 + spread)
        armour(body([(cx - 13, 560), (cx + 13, 560), (cx + 11, 588), (cx - 11, 588)]), d, 0.2, suit, joint, 3, 0.03, False)
        ball(world(cx, 590 + crouch * 0.6, d - 0.05), 0.11, joint)
        armour([(cx - 11, 592 + crouch * 0.6), (cx + 11, 592 + crouch * 0.6), (foot + 12, 614), (foot - 12, 614)],
               d - 0.06, 0.24, white, joint, 3, 0.04, False)
        prism([(foot - 15, 610), (foot + 15, 610), (foot + 17, 624), (foot - 17, 624)], d - 0.12, 0.4, suit, 0.04)
        box(world(cx, 601 + crouch * 0.6, d - 0.22), (0.04, 0.03, 0.12), soft, 0.008)

    armour(body([(612, 546), (668, 546), (660, 568), (620, 568)]), d - 0.02, 0.3, suit, joint, 3, 0.04, False)
    armour(body([(598, 498), (682, 498), (670, 550), (610, 550)]), d, 0.34, white, joint, 5, 0.07)
    # Backpack reactor and thrusters.
    armour(body([(620, 502), (660, 502), (662, 538), (618, 538)]), d - 0.26, 0.24, suit, joint, 4, 0.05, False)
    prism(body([(636, 506), (644, 506), (644, 534), (636, 534)]), d - 0.44, 0.04, light, 0.006)
    for side in (-1, 1):
        top = world(640 + side * 20, 512 + crouch, d - 0.4)
        bottom = world(640 + side * 25, 546 + crouch, d - 0.42)
        tube(top, bottom, 0.085, steel, 20, 0.105)
        tube(bottom, bottom + Vector((side * 0.006, 0, -0.05)), 0.08, light, 20)
        prism(body([(640 + side * 28, 498), (640 + side * 44, 488), (640 + side * 40, 524)]), d - 0.2, 0.08, stripe, 0.015)
        # Pauldrons and arms.
        armour(body([(640 + side * 38, 496), (640 + side * 62, 492), (640 + side * 68, 518), (640 + side * 46, 524)]),
               d - 0.08, 0.36, white, joint, 4, 0.08, False)
        prism(body([(640 + side * 46, 500), (640 + side * 60, 498), (640 + side * 61, 505), (640 + side * 47, 507)]),
              d - 0.28, 0.03, stripe, 0.006)
        ball(world(640 + side * 55, 530 + crouch, d), 0.085, joint)
        tube(world(640 + side * 55, 530 + crouch, d), world(640 + side * 60, 556 + crouch, d - 0.1), 0.08, suit, 14)
        ball(world(640 + side * 60, 558 + crouch, d - 0.1), 0.075, white)

    # Helmet.
    ball(world(640, 478 + crouch, d), 0.23, white, (1.0, 0.95, 0.95))
    ball(world(640, 484 + crouch, d - 0.04), 0.235, suit, (0.82, 0.82, 0.62))
    prism(body([(632, 476), (648, 476), (646, 479), (634, 479)]), d - 0.25, 0.03, soft, 0.006)
    prism(body([(637, 452), (643, 452), (644, 468), (636, 468)]), d - 0.14, 0.1, stripe, 0.01)
    tube(world(662, 470 + crouch, d), world(668, 448 + crouch, d + 0.05), 0.012, steel, 8)

    # Pulse rifle carried on the right.
    kick = 8 if pose == "fire" else 0
    prism([(694, 486 + crouch + kick), (710, 486 + crouch + kick), (712, 560 + crouch + kick),
           (696, 564 + crouch + kick)], d - 0.2, 0.2, suit, 0.03)
    tube(world(702, 490 + crouch + kick, d - 0.15), world(700, 446 + crouch + kick, d - 0.1), 0.045, steel, 14)
    tube(world(700, 452 + crouch + kick, d - 0.1), world(699.6, 444 + crouch + kick, d - 0.1), 0.062, joint, 14)
    box(world(703, 520 + crouch + kick, d - 0.34), (0.035, 0.03, 0.3), light, 0.006)
    ball(world(700, 558 + crouch + kick, d - 0.3), 0.08, joint)


def render_player():
    reset()
    poses = ["idle", "fire", "left", "right", "down"]
    for pose in poses:
        build_runner(pose)
    # Dashes lean into the direction of travel; the fallen suit lies over.
    pivot = world(640, 624, 10.25)
    for pose, degrees in (("left", -16.0), ("right", 16.0), ("down", 66.0)):
        turn = Matrix.Translation(pivot) @ Matrix.Rotation(math.radians(degrees), 4, "Y") @ Matrix.Translation(-pivot)
        for obj in PARTS[pose]:
            obj.data.transform(turn)
    sky("5a6c94", 1.0)
    area((-3, 7, 8.5), (0, 10.3, 1), "f2f8ff", 330, 1.5)
    area((3.5, 12, 4), (0, 10.3, 1), "ff9b45", 130, 1)
    area((-3.5, 12.5, 3), (0, 10.3, 1), "4fc8ff", 130, 1)
    area((0, 6, 5), (0, 10.3, 1), "ffffff", 45, 2)
    render_parts(os.path.join(OUT, "player"), poses,
                 {pose: [other for other in poses if other != pose] for pose in poses})


if TARGET in THEMES:
    render_hall(TARGET)
elif TARGET in SENTRIES:
    render_sentry(TARGET)
elif TARGET == "player":
    render_player()
else:
    raise SystemExit("unknown target " + TARGET)
print("rendered", TARGET)
