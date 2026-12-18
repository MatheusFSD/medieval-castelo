"""Modela uma espada medieval simples e um escudo redondo, exporta para GLB.

Uso:
  blender -b --factory-startup --python tools/build_espada_escudo.py             (os dois)
  blender -b --factory-startup --python tools/build_espada_escudo.py -- espada   (só um deles)

Convenções (escala em metros, 1 unidade = 1 m):
- Espada: punho com origem em (0,0,0); lâmina aponta para +Y. Comprimento total ~0.95 m.
- Escudo: centro da face em (0,0,0); face voltada para -Z (a pegada fica atrás, em +Z).
"""
import math
import os
import sys
import bmesh
import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_DIR = os.path.join(ROOT, "assets", "weapons")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(name, rgba, metallic=0.0, roughness=0.6):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


def assign(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return obj


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    return obj


def build_blade(y_base, y_ombro, y_ponta, meia_largura=0.0235, meia_espessura=0.0075):
    """Fio em +X e -X, vinco no meio das duas faces; reta da guarda ao ombro e dali em bico até a ponta."""
    secao = [(meia_largura, 0), (0, meia_espessura), (-meia_largura, 0), (0, -meia_espessura)]
    verts = [(x, y, z) for y in (y_base, y_ombro) for x, z in secao] + [(0, y_ponta, 0)]
    faces = [(i, i + 4, (i + 1) % 4 + 4, (i + 1) % 4) for i in range(4)]
    faces += [(i + 4, 8, (i + 1) % 4 + 4) for i in range(4)]
    faces.append((0, 1, 2, 3))
    malha = bpy.data.meshes.new("Lamina")
    malha.from_pydata(verts, [], faces)
    bm = bmesh.new()
    bm.from_mesh(malha)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(malha)
    bm.free()
    obj = bpy.data.objects.new("Lamina", malha)
    bpy.context.collection.objects.link(obj)
    return obj


def build_sword():
    steel = make_material("Aco", (0.78, 0.8, 0.84, 1.0), metallic=0.35, roughness=0.3)
    iron = make_material("Ferro_Escuro", (0.3, 0.3, 0.32, 1.0), metallic=0.3, roughness=0.5)
    leather = make_material("Couro", (0.33, 0.18, 0.09, 1.0), roughness=0.85)
    brass = make_material("Latao", (0.7, 0.52, 0.22, 1.0), metallic=0.35, roughness=0.4)
    parts = []

    # Lâmina: prisma de seção losangular que afina até a ponta, numa malha só.
    parts.append(assign(build_blade(0.13, 0.79, 0.95), steel))

    # Guarda reta com pontas arredondadas.
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0.13, 0))
    guard = bpy.context.active_object
    guard.scale = (0.26, 0.032, 0.035)
    parts.append(assign(guard, brass))

    # Punho envolto em couro.
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.02, depth=0.2, location=(0, 0.02, 0))
    grip = bpy.context.active_object
    grip.rotation_euler[0] = math.radians(90)      # o cilindro nasce em pé (Z); o cabo corre em Y
    parts.append(assign(grip, leather))
    for i in range(3):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.0215, minor_radius=0.0045,
                                         major_segments=12, minor_segments=6,
                                         location=(0, -0.03 + i * 0.05, 0))
        wrap = bpy.context.active_object
        wrap.rotation_euler[0] = math.radians(90 + 10)     # leve inclinação, como tira enrolada
        parts.append(assign(wrap, iron))

    # Pomo.
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.032,
                                         location=(0, -0.088, 0))
    pommel = bpy.context.active_object
    parts.append(assign(pommel, brass))

    obj = join(parts, "Espada")
    return obj


def build_shield():
    wood = make_material("Madeira", (0.42, 0.26, 0.13, 1.0), roughness=0.8)
    iron = make_material("Ferro_Escuro", (0.3, 0.3, 0.32, 1.0), metallic=0.3, roughness=0.45)
    paint = make_material("Tinta_Vermelha", (0.45, 0.07, 0.06, 1.0), roughness=0.7)
    parts = []

    # Tábua circular: cilindro achatado.
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=0.42, depth=0.04,
                                        location=(0, 0, 0))
    board = bpy.context.active_object
    board.rotation_euler[0] = math.radians(90)
    parts.append(assign(board, wood))

    # Pintura em disco ligeiramente à frente da tábua.
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=0.33, depth=0.012,
                                        location=(0, -0.02, 0))
    paint_disc = bpy.context.active_object
    paint_disc.rotation_euler[0] = math.radians(90)
    parts.append(assign(paint_disc, paint))

    # Aro de ferro na borda.
    bpy.ops.mesh.primitive_torus_add(major_radius=0.42, minor_radius=0.02,
                                     major_segments=40, minor_segments=8, location=(0, 0, 0))
    rim = bpy.context.active_object
    rim.rotation_euler[0] = math.radians(90)
    parts.append(assign(rim, iron))

    # Umbo central.
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.1,
                                         location=(0, -0.04, 0))
    boss = bpy.context.active_object
    boss.scale = (1.0, 0.5, 1.0)
    parts.append(assign(boss, iron))

    # Pegada na face de trás (+Y local depois da rotação ~ +Z do mundo).
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0.05, 0))
    grip = bpy.context.active_object
    grip.scale = (0.2, 0.03, 0.03)
    parts.append(assign(grip, iron))

    return join(parts, "Escudo")


def export(objs, filename):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(OUT_DIR, filename)
    os.makedirs(OUT_DIR, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    print("EXPORTED", path)


def main():
    pedidos = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["espada", "escudo"]
    for nome, construir in (("espada", build_sword), ("escudo", build_shield)):
        if nome in pedidos:
            clear_scene()
            export([construir()], nome + ".glb")


if __name__ == "__main__":
    main()
