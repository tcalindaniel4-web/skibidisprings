# Triple T Motel v4 - stylized desert roadside motel (bold flat colours, soft rounded shapes).
# The realistic v3 is kept in motel_v3_realist.py.
# Run:  blender --background --python motel.py
# Output (next to this file): motel.blend, motel.fbx, motel_*.png previews (Cycles).
#
# Layout (studs, 1 stud = 0.28 m, front of the building = -Y):
#   * central office / reception block, 72 x 62 studs, double height, gable roof with exposed trusses,
#     glass storefront and a porte-cochere (drive-up canopy) in front;
#     inside: reception desk, lounge, and 4 shop bays along the back wall (ZonaShop_1..4, FirmaShop_1..4);
#   * two room wings (west and east), 6 rooms per floor each = 24 rooms (101-112, 201-212),
#     open walkway on the ground floor, balcony upstairs, stairs at both outer ends, mansard roof.
# Every furniture piece is bevelled; soft things (mattresses, pillows, cushions) are rounded.
import bpy, bmesh, math, os
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TEX = os.path.join(HERE, "..", "textures", "final")
S = 0.28  # metres per stud

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ================================================================ clean procedural textures (tileable PNGs in blender/tex)
TEX2 = os.path.join(HERE, "tex")


def make_textures():
    import numpy as np
    os.makedirs(TEX2, exist_ok=True)
    rng = np.random.default_rng(7)

    def noise(n, sigma):
        """Tileable smooth noise, std 1; sigma = feature size in pixels."""
        w = rng.standard_normal((n, n))
        f = np.fft.fftfreq(n)
        fx, fy = np.meshgrid(f, f)
        k = np.exp(-((fx ** 2 + fy ** 2) * (np.pi * sigma) ** 2))
        r = np.real(np.fft.ifft2(np.fft.fft2(w) * k))
        return (r - r.mean()) / (r.std() + 1e-9)

    def save(name, rgb):
        n = rgb.shape[0]
        img = bpy.data.images.new(name, n, n)
        a = np.ones((n, n, 4), dtype=np.float32)
        a[:, :, :3] = np.clip(rgb, 0, 1)
        img.pixels.foreach_set(a[::-1].ravel())
        img.filepath_raw = os.path.join(TEX2, name + ".png")
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)

    def tiles(n, count, base, grout, gw, var, mott, veins=0.0):
        cell = n // count
        y, x = np.mgrid[0:n, 0:n]
        gx, gy = x % cell, y % cell
        edge = np.minimum(np.minimum(gx, cell - 1 - gx), np.minimum(gy, cell - 1 - gy))
        rgb = np.ones((n, n, 3)) * np.array(base)
        per = rng.normal(0, var, (count, count))
        rgb *= (1 + per[y // cell, x // cell])[..., None]
        rgb *= (1 + mott * noise(n, n / 10) + mott * 0.5 * noise(n, 3))[..., None]
        if veins:
            v = np.abs(np.sin(noise(n, n / 6) * 3.0 + noise(n, n / 30) * 1.5))
            rgb *= (1 - veins * np.exp(-v * 18))[..., None]
        bev = np.clip((edge - gw) / 3.0, 0, 1)
        rgb = rgb * (0.93 + 0.07 * bev)[..., None]
        g = (edge < gw)[..., None]
        return np.where(g, np.array(grout) * (1 + 0.04 * noise(n, 2))[..., None], rgb)

    n = 512 if os.environ.get("ROBLOX_EXPORT") else 1024
    st = np.ones((n, n, 3)) * np.array([0.90, 0.83, 0.71])
    st *= (1 + 0.035 * noise(n, 120) + 0.025 * noise(n, 20) + 0.03 * noise(n, 1.2))[..., None]
    save("tencuiala", st)
    save("gresie_receptie", tiles(n, 2, [0.86, 0.80, 0.71], [0.55, 0.51, 0.46], 5, 0.025, 0.035, veins=0.12))
    save("faianta", tiles(n, 4, [0.95, 0.95, 0.93], [0.80, 0.80, 0.78], 3, 0.01, 0.012))
    save("gresie_baie", tiles(n, 4, [0.70, 0.68, 0.64], [0.45, 0.43, 0.40], 4, 0.03, 0.04))
    cp = np.ones((n, n, 3)) * np.array([0.30, 0.31, 0.34])
    y, x = np.mgrid[0:n, 0:n]
    diamond = (np.abs(((x + y) % 128) - 64) < 3) | (np.abs(((x - y) % 128) - 64) < 3)
    cp *= (1 + 0.09 * noise(n, 1.0) + 0.04 * noise(n, 40) - 0.10 * diamond)[..., None]
    save("mocheta", cp)
    # rug: deep red field, cream border, thin inner line
    r = np.ones((n, n, 3)) * np.array([0.45, 0.12, 0.10])
    d = np.minimum(np.minimum(x, n - 1 - x), np.minimum(y, n - 1 - y))
    r[d < 90] = [0.85, 0.78, 0.62]
    r[(d >= 120) & (d < 132)] = [0.85, 0.78, 0.62]
    r *= (1 + 0.08 * noise(n, 1.0) + 0.04 * noise(n, 60))[..., None]
    save("covor", r)

    # stylized: bold flat colours with a soft painterly grain
    def grain(base, a1=0.05, a2=0.03, a3=0.025):
        t = np.ones((n, n, 3)) * np.array(base)
        return t * (1 + a1 * noise(n, 160) + a2 * noise(n, 25) + a3 * noise(n, 1.5))[..., None]
    save("perete_rosu", grain([0.77, 0.19, 0.27]))
    save("acoperis", grain([0.28, 0.57, 0.59], 0.04, 0.03, 0.03))
    save("beton_cald", grain([0.80, 0.63, 0.51], 0.06, 0.04, 0.04))
    save("desert", grain([0.93, 0.64, 0.45], 0.05, 0.035, 0.03))

    # ---- stylized interior textures
    yy, xx = np.mgrid[0:n, 0:n]
    c = (((xx // (n // 2)) + (yy // (n // 2))) % 2)[..., None]
    ch = np.where(c == 0, np.array([0.94, 0.88, 0.75]), np.array([0.25, 0.55, 0.56]))
    ch = ch * (1 + 0.03 * noise(n, 80) + 0.02 * noise(n, 1.5))[..., None]
    gl = ((xx % (n // 2)) < 3) | ((yy % (n // 2)) < 3)
    ch[gl] *= 0.8
    save("podea_sah", ch)
    p = 128
    px_, py_ = (xx % p) - p / 2, (yy % p) - p / 2
    rr = np.sqrt(px_ ** 2 + py_ ** 2)
    cr = np.ones((n, n, 3)) * np.array([0.17, 0.40, 0.42])
    cr[(rr > 34) & (rr < 44)] = [0.90, 0.50, 0.27]
    cr[rr < 9] = [0.94, 0.86, 0.68]
    cr *= (1 + 0.07 * noise(n, 1.0) + 0.03 * noise(n, 50))[..., None]
    save("mocheta_retro", cr)
    save("faianta_menta", tiles(n, 4, [0.60, 0.84, 0.76], [0.92, 0.93, 0.88], 4, 0.015, 0.015))
    c8 = (((xx // (n // 8)) + (yy // (n // 8))) % 2)[..., None]
    gb = np.where(c8 == 0, np.array([0.95, 0.90, 0.80]), np.array([0.88, 0.42, 0.38]))
    save("gresie_retro", gb * (1 + 0.03 * noise(n, 40) + 0.02 * noise(n, 1.5))[..., None])
    w = np.ones((n, n, 3)) * np.array([0.74, 0.44, 0.25])
    w *= (1 + 0.07 * np.sin(yy * 0.09 + 4 * noise(n, 90)) + 0.03 * noise(n, 2))[..., None]
    w[(yy % 128) < 3] *= 0.75
    save("lemn_stil", w)
    # stylized desert print: gradient sky, big sun, mesas
    t = yy / n
    top, bot = np.array([0.98, 0.80, 0.48]), np.array([0.92, 0.45, 0.48])
    art_ = top * (1 - t[..., None]) + bot * t[..., None]
    sun_ = ((xx - n * 0.62) ** 2 + (yy - n * 0.40) ** 2) < (n * 0.17) ** 2
    art_[sun_] = [1.0, 0.92, 0.55]
    ridge_ = n * 0.62 + n * 0.08 * np.sin(xx / n * 9.0) + n * 0.05 * np.sin(xx / n * 23.0 + 1)
    mesa = np.where((xx > n * 0.08) & (xx < n * 0.38), n * 0.50, ridge_)
    art_[yy > mesa] = [0.72, 0.22, 0.26]
    art_[yy > n * 0.82] = [0.55, 0.16, 0.22]
    save("tablou_desert", art_)


make_textures()

# ================================================================ materials
MATS = {}


def mat(name, color, img=None, tile=8.0, rough=0.8, metal=0.0, emit=0.0, glass=False, tint=None, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if img:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(HERE, img) if img.startswith("tex/") else os.path.join(TEX, img), check_existing=True)
        out = t.outputs["Color"]
        if tint:
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            ins = [i for i in mix.inputs if i.type == "RGBA"]
            mix.inputs[0].default_value = 1.0
            nt.links.new(out, ins[0])
            ins[1].default_value = (*tint, 1)
            out = [o for o in mix.outputs if o.type == "RGBA"][0]
        nt.links.new(out, b.inputs["Base Color"])
    if emit:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    if glass:
        b.inputs["Transmission Weight"].default_value = 1.0
        b.inputs["Roughness"].default_value = rough if rough < 0.8 else 0.02
        b.inputs["IOR"].default_value = 1.45
        m.diffuse_color = (*color, 0.35)
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
    m["tile"] = tile  # studs per texture repeat; 0 = stretch the image over each face
    MATS[name] = m
    return m


stucco = mat("Tencuiala_Bej", (0.90, 0.83, 0.71), "tex/tencuiala.png", tile=20)
stucco_in = mat("Perete_Receptie", (0.88, 0.83, 0.74), rough=0.85)
trim = mat("Vopsea_Alba", (0.92, 0.91, 0.87), rough=0.55)
paint = mat("Perete_Crem", (0.86, 0.80, 0.70), rough=0.9)
accent = mat("Perete_Accent", (0.42, 0.52, 0.50), rough=0.9)
ceiling = mat("Tavan_Alb", (0.93, 0.93, 0.91), rough=0.95)
carpet = mat("Mocheta", (0.30, 0.31, 0.34), "tex/mocheta.png", tile=12, rough=1.0)
tile_f = mat("Gresie_Baie", (0.70, 0.68, 0.64), "tex/gresie_baie.png", tile=8.6, rough=0.25)
tile_w = mat("Faianta", (0.95, 0.95, 0.93), "tex/faianta.png", tile=4.3, rough=0.08)
concrete = mat("Beton", (0.72, 0.70, 0.67), "cracked_concrete.png", tile=16)
roof_t = mat("Tigla", (0.70, 0.38, 0.26), "roof_tiles.png", tile=10, rough=0.7)
gravel = mat("Acoperis_Pietris", (0.6, 0.58, 0.55), "roof_gravel.png", tile=16)
brick = mat("Caramida", (0.66, 0.40, 0.30), "brick.png", tile=8)
door_m = mat("Usa_Metal", (0.07, 0.27, 0.29), rough=0.35)
wood = mat("Lemn_Inchis", (0.45, 0.30, 0.20), "wood_planks.png", tile=5, rough=0.45, tint=(0.75, 0.62, 0.52))
wood_l = mat("Lemn_Deschis", (0.75, 0.60, 0.42), "wood_planks.png", tile=6, rough=0.55, tint=(1.1, 0.98, 0.85))
sheet = mat("Lenjerie", (0.96, 0.96, 0.95), rough=1.0)
duvet = mat("Pilota", (0.93, 0.92, 0.89), rough=1.0)
runner = mat("Traversa_Pat", (0.45, 0.20, 0.18), rough=1.0)
headb = mat("Tablie_Tapitata", (0.35, 0.33, 0.31), rough=1.0)
curtain = mat("Draperie", (0.62, 0.52, 0.40), rough=1.0)
fabric = mat("Tapiterie", (0.25, 0.38, 0.40), rough=1.0)
black = mat("Negru_Lucios", (0.02, 0.02, 0.025), rough=0.15)
metal_b = mat("Metal_Negru", (0.04, 0.04, 0.045), rough=0.4, metal=0.8)
porcelain = mat("Portelan", (0.95, 0.95, 0.94), rough=0.08)
enamel = mat("Email_Interior", (0.82, 0.84, 0.85), rough=0.06)
marble = mat("Blat_Marmura", (0.90, 0.88, 0.84), "tex/gresie_receptie.png", tile=30, rough=0.08)
chrome = mat("Crom", (0.9, 0.9, 0.9), rough=0.08, metal=1.0)
brass = mat("Alama", (0.85, 0.65, 0.35), rough=0.25, metal=1.0)
alu = mat("Aluminiu_Bronz", (0.25, 0.20, 0.16), rough=0.35, metal=0.7)
mirror = mat("Oglinda", (0.92, 0.95, 0.98), rough=0.0, metal=1.0)
glass = mat("Geam", (0.80, 0.88, 0.90), glass=True)
frosted = mat("Geam_Mat", (0.90, 0.92, 0.93), glass=True, rough=0.35)
lamp_warm = mat("Lumina_Calda", (1.0, 0.80, 0.55), emit=6.0)
shade_m = mat("Abajur", (0.95, 0.88, 0.75), rough=1.0, emit=0.6)
art = mat("Tablou", (0.6, 0.7, 0.5), "leaves.png", tile=0)
vend = mat("Automat_Rosu", (0.70, 0.08, 0.10), rough=0.3)
vend_glow = mat("Automat_Lumina", (0.65, 0.85, 1.0), emit=3.0)
lobby_floor = mat("Pardoseala_Receptie", (0.86, 0.80, 0.71), "tex/gresie_receptie.png", tile=4.3, rough=0.15)
shop_floor = mat("Pardoseala_Shop", (0.55, 0.50, 0.45), "wood_planks.png", tile=7, rough=0.4, tint=(0.95, 0.85, 0.75))
leather = mat("Piele", (0.36, 0.20, 0.12), rough=0.45)
rug = mat("Covor", (0.45, 0.12, 0.10), "tex/covor.png", tile=0, rough=1.0)
leaf = mat("Frunze", (0.20, 0.42, 0.20), "hedge.png", tile=4, rough=0.8)
pot = mat("Ghiveci", (0.62, 0.35, 0.22), rough=0.7)
sign_red = mat("Litere_Rosii", (0.85, 0.08, 0.06), rough=0.3, emit=2.5)
sign_board = mat("Panou_Firma", (0.95, 0.94, 0.90), rough=0.4, emit=0.4)
road_sign = mat("Panou_Motel", (1, 1, 1), "sign_motel.png", tile=0, emit=0.3)

# ================================================================ STYLE: stylized desert roadside
# bold flat colours (raspberry walls, petrol-teal roofs/metal, warm desert), soft rounded shapes


def lin(c):
    """sRGB 0-255 -> linear (Blender material colours are linear)."""
    return tuple((v / 255.0) ** 2.2 for v in c)


stucco = mat("Perete_Zmeura", lin((196, 48, 70)), "tex/perete_rosu.png", tile=26, rough=0.9)
teal = mat("Turcoaz", lin((64, 142, 146)), rough=0.55)
teal_d = mat("Turcoaz_Inchis", lin((34, 88, 94)), rough=0.45, metal=0.3)
gravel = mat("Acoperis_Turcoaz", lin((72, 146, 150)), "tex/acoperis.png", tile=34, rough=0.8)
roof_t = gravel
trim = mat("Crem", lin((238, 222, 192)), rough=0.7)
alu = teal_d
door_m = mat("Usa_Petrol", lin((42, 104, 110)), rough=0.5)
concrete = mat("Beton_Cald", lin((204, 160, 130)), "tex/beton_cald.png", tile=22, rough=0.95)
brick = teal_d
metal_b = mat("Metal_Inchis", lin((44, 46, 52)), rough=0.5, metal=0.4)
accent = mat("Perete_Accent", lin((70, 140, 140)), rough=0.9)
sign_red = mat("Neon_Rosu", lin((255, 50, 70)), rough=0.3, emit=2.2)
sign_board = mat("Panou_Crem", lin((240, 228, 200)), rough=0.5, emit=0.25)
red_flat = mat("Rosu_Firma", lin((214, 40, 52)), rough=0.4)
yellow = mat("Galben", lin((244, 196, 60)), rough=0.6)
bulb = mat("Bec_Galben", lin((255, 226, 150)), emit=8.0)
neon_g = mat("Neon_Verde", lin((120, 255, 160)), emit=6.0)
orange = mat("Portocaliu", lin((238, 106, 40)), rough=0.6)
rock = mat("Piatra", lin((206, 100, 64)), rough=0.95)
poster = [mat("Afis1", lin((236, 220, 170)), rough=0.9), mat("Afis2", lin((170, 205, 160)), rough=0.9),
          mat("Afis3", lin((246, 210, 120)), rough=0.9)]
pole_wood = mat("Lemn_Stalp", lin((92, 66, 52)), "wood_planks.png", tile=8, rough=0.9, tint=(0.6, 0.5, 0.45))
plastic = mat("Plastic_Alb", lin((235, 232, 222)), rough=0.4)
bagm = mat("Saci_Negri", lin((30, 30, 34)), rough=0.3)
# ---- stylized interiors: warm pastel walls, retro checker floors, bold flat furniture colours
paint = mat("Perete_Piersica", lin((246, 226, 196)), rough=0.9)
stucco_in = paint
ceiling = mat("Tavan_Crem", lin((250, 240, 218)), rough=0.95)
carpet = mat("Mocheta_Retro", lin((44, 104, 108)), "tex/mocheta_retro.png", tile=9, rough=1.0)
tile_f = mat("Gresie_Retro", lin((240, 200, 180)), "tex/gresie_retro.png", tile=6.5, rough=0.3)
tile_w = mat("Faianta_Menta", lin((156, 214, 194)), "tex/faianta_menta.png", tile=4.3, rough=0.15)
lobby_floor = mat("Podea_Sah", lin((240, 224, 190)), "tex/podea_sah.png", tile=8.6, rough=0.3)
wood = mat("Lemn_Stil", lin((188, 112, 64)), "tex/lemn_stil.png", tile=6, rough=0.6, tint=(0.85, 0.8, 0.78))
wood_l = mat("Lemn_StilDeschis", lin((210, 140, 86)), "tex/lemn_stil.png", tile=7, rough=0.6)
shop_floor = wood_l
sheet = mat("Lenjerie_Crem", lin((252, 246, 232)), rough=1.0)
duvet = mat("Pilota_Coral", lin((238, 118, 104)), rough=1.0)
runner = yellow
headb = mat("Tablie_Turcoaz", lin((52, 122, 128)), rough=0.9)
curtain = mat("Draperie_Mustar", lin((238, 168, 66)), rough=1.0)
fabric = mat("Tapiterie_Portocalie", lin((236, 112, 78)), rough=0.9)
leather = mat("Vinil_Portocaliu", lin((214, 98, 60)), rough=0.5)
shade_m = mat("Abajur_Crem", lin((252, 236, 200)), rough=1.0, emit=0.8)
art = mat("Tablou_Desert", (1, 1, 1), "tex/tablou_desert.png", tile=0)
pot = mat("Ghiveci_Turcoaz", lin((64, 142, 146)), rough=0.6)
leaf = mat("Frunze_Stil", lin((96, 168, 96)), rough=0.8)
marble = mat("Blat_Crem", lin((246, 236, 214)), rough=0.3)

DIRS = {"+x": Vector((1, 0, 0)), "-x": Vector((-1, 0, 0)), "+y": Vector((0, 1, 0)),
        "-y": Vector((0, -1, 0)), "+z": Vector((0, 0, 1)), "-z": Vector((0, 0, -1))}

# ================================================================ geometry helpers
OBJS = []  # (object, group)
COLL = []  # axis-aligned collision boxes for Roblox: (group, centre, size) in studs
NO_COLL = ("Decor_Exterior", "Receptie_Lustre", "Receptie_Neon", "Receptie_Litere", "FirmaShop", "Receptie_Usi",
           "Receptie_Grinzi", "PanouStradal_Becuri")


def collide(group, c, size):
    if group is None or any(group.startswith(p) for p in NO_COLL) or "_Usa" in group:
        return
    if max(size) < 1.0:  # handles, knobs, small trims: not worth a collider
        return
    COLL.append((group, tuple(c), tuple(size)))


def finish(bm, name, slots, group):
    """World-space box UVs (tiled per material, or stretched when tile == 0), then make the object."""
    uv = bm.loops.layers.uv.verify()
    bm.normal_update()
    for f in bm.faces:
        tile = slots[f.material_index].get("tile", 8.0)
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        pick = [(1, 2), (0, 2), (0, 1)][ax]
        pts = [(l.vert.co[pick[0]] / S, l.vert.co[pick[1]] / S) for l in f.loops]
        if tile:
            for l, (u, v) in zip(f.loops, pts):
                l[uv].uv = (u / tile, v / tile)
        else:
            us, vs = [p[0] for p in pts], [p[1] for p in pts]
            u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
            flip = (ax == 0 and n[0] < 0) or (ax == 1 and n[1] > 0)
            for l, (u, v) in zip(f.loops, pts):
                uu = (u - u0) / max(u1 - u0, 1e-6)
                l[uv].uv = (1 - uu if flip else uu, (v - v0) / max(v1 - v0, 1e-6))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for s in slots:
        me.materials.append(s)
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    OBJS.append((o, group))
    return o


BEVK = 1.8  # stylized: rounder edges everywhere


def rbox(name, size, M, m, group, faces=None, bev=0.0, seg=1, smooth=False):
    """Box of `size` (studs) placed by matrix M (studs). faces: {'+y': material} per local side.
    bev: bevel width in studs; seg > 1 with smooth=True gives a soft rounded box."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    slots = [m] + [fm for fm in (faces or {}).values() if fm is not m]
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    bm.normal_update()
    for f in bm.faces:
        f.material_index = 0
        for d, fm in (faces or {}).items():
            if f.normal.dot(DIRS[d]) > 0.9:
                f.material_index = slots.index(fm)
    bev = min(bev * BEVK, min(size) * 0.45)
    if bev > 0.04 and seg == 1:
        seg = 2
    if bev > 0.01:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bev, offset_type="OFFSET", segments=seg,
                        profile=0.5, affect="EDGES", clamp_overlap=True)
    if smooth:
        for f in bm.faces:
            f.smooth = True
    if all(abs(M[i][j] - (1.0 if i == j else 0.0)) < 1e-6 for i in range(3) for j in range(3)):
        collide(group, M.translation, size)
    for v in bm.verts:
        v.co = (M @ v.co) * S
    return finish(bm, name, slots, group)


def box(name, x0, x1, y0, y1, z0, z1, m, group, faces=None, bev=0.0, seg=1, smooth=False):
    if x1 - x0 <= 0.01 or y1 - y0 <= 0.01 or z1 - z0 <= 0.01:
        return None
    c = Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
    return rbox(name, (x1 - x0, y1 - y0, z1 - z0), Matrix.Translation(c), m, group, faces, bev, seg, smooth)


def fbox(name, x0, x1, y0, y1, z0, z1, m, group, bev=0.08, faces=None):
    """Furniture box: small chamfer on every edge."""
    return box(name, x0, x1, y0, y1, z0, z1, m, group, faces, bev=bev)


def soft(name, x0, x1, y0, y1, z0, z1, m, group, r=0.3):
    """Soft rounded box (mattress, pillow, cushion)."""
    return box(name, x0, x1, y0, y1, z0, z1, m, group, bev=r, seg=3, smooth=True)


def cylM(name, r, h, M, m, group, r2=None, segs=20, sx=1.0, sy=1.0, caps=None):
    """Cylinder/cone along local z (centred), radius r (bottom) / r2 (top), scaled sx/sy, placed by M."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r,
                          radius2=r if r2 is None else r2, depth=h)
    for v in bm.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sy, v.co.z))
    bm.normal_update()
    slots = [m] + ([caps] if caps and caps is not m else [])
    for f in bm.faces:
        if abs(f.normal.z) < 0.7:
            f.smooth = True
        elif caps and caps is not m:
            f.material_index = 1
    for v in bm.verts:
        v.co = (M @ v.co) * S
    return finish(bm, name, slots, group)


def cyl(name, cx, cy, z0, z1, r, m, group, r2=None, segs=20, sx=1.0, sy=1.0, caps=None):
    rr = max(r, r2 or 0)
    if rr >= 0.3:  # columns, poles, posts: a box collider around them
        collide(group, ((cx), (cy), (z0 + z1) / 2), (2 * rr * sx * 0.9, 2 * rr * sy * 0.9, z1 - z0))
    return cylM(name, r, z1 - z0, Matrix.Translation((cx, cy, (z0 + z1) / 2)), m, group, r2, segs, sx, sy, caps)


def prism(name, pts, axis, a0, a1, m, group, faces=None):
    """Polygon `pts` (2D) extruded from a0 to a1 along `axis`.
    axis 'y': pts are (x, z); 'z': (x, y); 'x': (y, z)."""
    def P(p, a):
        if axis == "y":
            return Vector((p[0], a, p[1])) * S
        if axis == "z":
            return Vector((p[0], p[1], a)) * S
        return Vector((a, p[0], p[1])) * S
    bm = bmesh.new()
    va = [bm.verts.new(P(p, a0)) for p in pts]
    vb = [bm.verts.new(P(p, a1)) for p in pts]
    bm.faces.new(va)
    bm.faces.new(list(reversed(vb)))
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((va[i], va[j], vb[j], vb[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    slots = [m] + [fm for fm in (faces or {}).values() if fm is not m]
    bm.normal_update()
    for f in bm.faces:
        f.material_index = 0
        for d, fm in (faces or {}).items():
            if f.normal.dot(DIRS[d]) > 0.9:
                f.material_index = slots.index(fm)
    return finish(bm, name, slots, group)


def pleats(name, xa, xb, y, z0, z1, m, group, n=8, amp=0.3, th=0.06):
    """Pleated curtain hanging in the XZ plane at depth y (folds go towards +y)."""
    front = [(xa + (xb - xa) * i / (2 * n), y + (amp if i % 2 else 0.0)) for i in range(2 * n + 1)]
    back = [(x, yy + th) for x, yy in reversed(front)]
    o = prism(name, front + back, "z", z0, z1, m, group)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def pleats_x(name, ya, yb, x, z0, z1, m, group, n=8, amp=0.3, th=0.06):
    """Pleated curtain in the YZ plane at x (folds go towards -x)."""
    front = [(x - (amp if i % 2 else 0.0), ya + (yb - ya) * i / (2 * n)) for i in range(2 * n + 1)]
    back = [(xx - th, y) for xx, y in reversed(front)]
    o = prism(name, [(p[0], p[1]) for p in front + back], "z", z0, z1, m, group)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def text(body, loc, size, m, group, rot_z=0.0, depth=0.05):
    bpy.ops.object.text_add(location=(loc[0] * S, loc[1] * S, loc[2] * S),
                            rotation=(math.radians(90), 0, math.radians(rot_z)))
    t = bpy.context.object
    t.data.body = body
    t.data.size = size * S
    t.data.extrude = depth * S
    t.data.align_x = "CENTER"
    t.data.align_y = "CENTER"
    t.data.materials.append(m)
    bpy.ops.object.convert(target="MESH")
    OBJS.append((t, group))
    return t


def wall(axis, name, a0, a1, t0, t1, z0, z1, holes, m, group, faces=None):
    """Wall running along x (axis 'x': spans x a0..a1, thickness y t0..t1) or along y (axis 'y'),
    with rectangular holes [(a_from, a_to, z_from, z_to)]."""
    def B(a, b, za, zb):
        if axis == "x":
            box(name, a, b, t0, t1, za, zb, m, group, faces)
        else:
            box(name, t0, t1, a, b, za, zb, m, group, faces)
    cur = a0
    for ha, hb, hz0, hz1 in sorted(holes):
        B(cur, ha, z0, z1)
        B(ha, hb, z0, hz0)
        B(ha, hb, hz1, z1)
        cur = hb
    B(cur, a1, z0, z1)


def window(axis, name, a0, a1, z0, z1, t0, t1, group, glass_group, panes=2, fr=0.3, gm=None):
    """Aluminium window frame + glass in a hole of a wall (see wall())."""
    gm = gm or glass
    def B(a, b, za, zb, tt0, tt1, mm, g):
        if axis == "x":
            box(name, a, b, tt0, tt1, za, zb, mm, g, bev=0.03)
        else:
            box(name, tt0, tt1, a, b, za, zb, mm, g, bev=0.03)
    mid0, mid1 = t0 + (t1 - t0) * 0.3, t0 + (t1 - t0) * 0.6
    B(a0, a1, z0, z0 + fr, mid0, mid1, alu, group)
    B(a0, a1, z1 - fr, z1, mid0, mid1, alu, group)
    B(a0, a0 + fr, z0, z1, mid0, mid1, alu, group)
    B(a1 - fr, a1, z0, z1, mid0, mid1, alu, group)
    for k in range(1, panes):
        a = a0 + (a1 - a0) * k / panes
        B(a - fr * 0.4, a + fr * 0.4, z0, z1, mid0, mid1, alu, group)
    gc = (mid0 + mid1) / 2
    B(a0 + fr * 0.5, a1 - fr * 0.5, z0 + fr * 0.5, z1 - fr * 0.5, gc - 0.02, gc + 0.02, gm, glass_group)


# ================================================================ dimensions
RW, D, FH = 15, 24, 12          # room width, wing depth, floor height
WALL, PART = 0.8, 0.6           # exterior / partition wall thickness
TOP = 2 * FH + 0.4              # top of the wing walls (24.4)
WR = 6                          # rooms per floor in each wing
LX = 36                         # half width of the reception block
LY0, LY1 = -18, 44              # reception block front / back
LH = 26.0                       # reception wall height
PITCH = math.radians(22)
WINGS = [(-LX - WR * RW, -LX), (LX, LX + WR * RW)]  # (x0, x1) of the west / east wing


# ================================================================ room
def room(x0, f, num, left_ext, right_ext):
    zA = f * FH
    zB = zA + FH + (0.4 if f == 1 else 0)
    ft = zA + 0.4  # finished floor
    ceil = zA + FH - 0.8 if f == 0 else TOP - 1.2
    F = f"F{f + 1}"
    G = f"{F}_Camera{num}"
    x1 = x0 + RW
    ix0 = x0 + (WALL if left_ext else PART / 2)
    ix1 = x1 - (WALL if right_ext else PART / 2)
    d0, d1 = x0 + 2.0, x0 + 6.4          # entrance door opening
    w0, w1 = x0 + 8.4, x0 + 13.8         # window opening
    dz, wz0, wz1 = ft + 8.0, ft + 3.0, ft + 8.4
    fz0 = zA - (0.6 if f == 0 else 0)
    fl = ft + 0.05
    BY = 16.0                            # bathroom wall (y)
    bx1 = x0 + 7.6                       # bathroom east wall

    # ---------------- shell: facade with door + window, back wall with bathroom window, partition
    wall("x", f"{G}_Fatada", x0, x1, 0, WALL, fz0, zB, [(d0, d1, ft, dz), (w0, w1, wz0, wz1)], stucco, G,
         faces={"+y": paint})
    window("x", f"{G}_Fereastra", w0, w1, wz0, wz1, 0, WALL, G, f"{F}_Geamuri", panes=2)
    fbox(f"{G}_PervazExt", w0 - 0.5, w1 + 0.5, -0.45, 0.25, wz0 - 0.35, wz0, concrete, G, bev=0.05)
    fbox(f"{G}_PervazInt", w0 - 0.3, w1 + 0.3, WALL - 0.1, WALL + 0.45, wz0 - 0.15, wz0, trim, G, bev=0.04)
    for a, b, c, e in ((d0 - 0.35, d0, ft, dz + 0.35), (d1, d1 + 0.35, ft, dz + 0.35), (d0 - 0.35, d1 + 0.35, dz, dz + 0.35)):
        fbox(f"{G}_TocUsa", a, b, -0.12, WALL + 0.1, c, e, trim, G, bev=0.04)
    box(f"{G}_Prag", d0, d1, -0.1, WALL, ft - 0.05, ft + 0.06, alu, G)
    bw0, bw1, bz0, bz1 = x0 + 2.0, x0 + 5.0, ft + 6.0, ft + 8.6
    wall("x", f"{G}_Spate", x0, x1, D - WALL, D, fz0, zB, [(bw0, bw1, bz0, bz1)], stucco, G, faces={"-y": paint})
    window("x", f"{G}_FereastraBaie", bw0, bw1, bz0, bz1, D - WALL, D, G, f"{F}_Geamuri", panes=1, gm=frosted)
    if not right_ext:
        box(f"{G}_Perete", x1 - PART / 2, x1 + PART / 2, WALL, D - WALL, ft, ceil, paint, G)

    # ---------------- outside: through-wall AC grille, room number plaque, wall lantern
    box(f"{G}_GrilaAC", w0 + 0.8, w0 + 4.6, -0.08, 0.0, ft + 0.6, ft + 2.0, alu, G)
    for k in range(5):
        z = ft + 0.75 + k * 0.27
        box(f"{G}_GrilaAC", w0 + 0.9, w0 + 4.5, -0.16, -0.08, z, z + 0.08, alu, G)
    fbox(f"{G}_Placuta", d1 + 0.6, d1 + 2.2, -0.08, 0.0, ft + 5.2, ft + 6.4, brass, G, bev=0.04)
    text(num, (d1 + 1.4, -0.1, ft + 5.8), 0.8, black, G, depth=0.04)
    fbox(f"{G}_Aplica", d0 - 1.65, d0 - 0.85, -0.12, 0.0, ft + 6.0, ft + 7.6, metal_b, G, bev=0.03)
    cyl(f"{G}_AplicaSticla", d0 - 1.25, -0.6, ft + 5.9, ft + 7.0, 0.38, lamp_warm, G, segs=6)
    cyl(f"{G}_AplicaCapac", d0 - 1.25, -0.6, ft + 7.0, ft + 7.4, 0.55, metal_b, G, r2=0.12, segs=6)
    box(f"{G}_AplicaBrat", d0 - 1.35, d0 - 1.15, -0.6, -0.1, ft + 6.9, ft + 7.1, metal_b, G)

    # ---------------- entrance door: painted steel panel door, open 70 degrees (separate object)
    dw, dh = d1 - d0 - 0.2, 7.8
    hinge = Vector((d0 + 0.1, WALL - 0.12, ft + 0.06))
    R = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(70), 4, "Z")
    DG = f"{F}_Usa{num}"

    def DM(x, y, z):
        return R @ Matrix.Translation((x, y, z))
    rbox(f"Usa_{num}", (dw, 0.22, dh), DM(dw / 2, 0.11, dh / 2), door_m, DG, bev=0.03)
    for px0, px1 in ((0.45, dw / 2 - 0.2), (dw / 2 + 0.2, dw - 0.45)):
        for pz0, pz1 in ((0.7, 3.3), (3.8, 7.2)):
            for py in (-0.035, 0.255):
                rbox(f"UsaPanou_{num}", (px1 - px0, 0.07, pz1 - pz0), DM((px0 + px1) / 2, py, (pz0 + pz1) / 2),
                     door_m, DG, bev=0.03)
    for side in (-1, 1):
        y = -0.12 if side < 0 else 0.34
        rbox(f"Clanta_{num}", (0.25, 0.2, 0.45), DM(dw - 0.5, y + side * 0.0, 3.6), chrome, DG, bev=0.04)
        rbox(f"Clanta_{num}", (0.8, 0.12, 0.14), DM(dw - 0.75, y + side * 0.2, 3.65), chrome, DG, bev=0.04)
    cylM(f"Yala_{num}", 0.17, 0.12, DM(dw - 0.5, -0.06, 4.6) @ Matrix.Rotation(math.radians(90), 4, "X"), brass, DG, segs=12)
    cylM(f"Vizor_{num}", 0.1, 0.1, DM(dw / 2, -0.04, 6.3) @ Matrix.Rotation(math.radians(90), 4, "X"), brass, DG, segs=10)
    rbox(f"Placa_{num}", (dw - 0.3, 0.05, 0.9), DM(dw / 2, -0.06, 0.55), chrome, DG, bev=0.02)
    # security chain + latch guard inside
    rbox(f"Opritor_{num}", (0.5, 0.08, 0.3), DM(dw - 0.4, 0.28, 5.4), brass, DG, bev=0.02)

    # ---------------- floors, baseboards
    box(f"{G}_Mocheta", ix0, ix1, WALL, BY, ft, fl, carpet, G)
    box(f"{G}_Mocheta", bx1, ix1, BY, D - WALL, ft, fl, carpet, G)
    box(f"{G}_Gresie", ix0, bx1, BY, D - WALL, ft, fl, tile_f, G)
    for a, b, c, e in ((ix0, ix0 + 0.12, WALL, BY), (ix1 - 0.12, ix1, WALL, D - WALL),
                       (ix0, d0 - 0.35, WALL, WALL + 0.12), (d1 + 0.35, ix1, WALL, WALL + 0.12),
                       (x0 + 5.8, bx1, BY - 0.12, BY), (ix0, x0 + 3.0, BY - 0.12, BY),
                       (bx1, ix1, D - WALL - 0.12, D - WALL)):
        box(f"{G}_Plinta", a, b, c, e, fl, fl + 0.55, trim, G)
    # accent wall behind the bed
    box(f"{G}_PereteAccent", ix1 - 0.05, ix1, WALL + 0.12, BY - 0.12, fl + 0.55, ceil, accent, G)

    # ---------------- bathroom walls + door (open into the bedroom)
    wall("x", f"{G}_PereteBaie", ix0, bx1, BY, BY + 0.5, fl, ceil, [(x0 + 3.0, x0 + 5.8, fl, fl + 7.6)], paint, G)
    box(f"{G}_PereteBaie", bx1 - 0.5, bx1, BY + 0.5, D - WALL, fl, ceil, paint, G)
    for a, b in ((x0 + 2.75, x0 + 3.0), (x0 + 5.8, x0 + 6.05)):
        fbox(f"{G}_TocBaie", a, b, BY - 0.1, BY + 0.6, fl, fl + 7.85, trim, G, bev=0.03)
    fbox(f"{G}_TocBaie", x0 + 2.75, x0 + 6.05, BY - 0.1, BY + 0.6, fl + 7.6, fl + 7.85, trim, G, bev=0.03)
    fbox(f"{G}_UsaBaie", x0 + 3.0, x0 + 3.2, BY - 2.75, BY - 0.05, fl + 0.05, fl + 7.55, trim, G, bev=0.04)
    fbox(f"{G}_ClantaBaie", x0 + 2.75, x0 + 3.45, BY - 2.45, BY - 2.3, fl + 3.5, fl + 3.65, chrome, G, bev=0.03)
    # tiles on the bathroom walls (wainscot) and around the tub
    tx0, tx1, ty0, ty1 = ix0, bx1 - 0.5, D - WALL - 2.6, D - WALL
    box(f"{G}_Faianta", tx0, tx1, ty1 - 0.08, ty1, fl, fl + 7.4, tile_w, G)
    box(f"{G}_Faianta", tx0, tx0 + 0.08, BY + 0.5, ty1, fl, fl + 7.4, tile_w, G)
    box(f"{G}_Faianta", tx1 - 0.08, tx1, BY + 0.5, ty1, fl, fl + 4.0, tile_w, G)
    box(f"{G}_Faianta", tx1 - 0.08, tx1, ty0, ty1, fl + 4.0, fl + 7.4, tile_w, G)
    box(f"{G}_Faianta", ix0, x0 + 3.0, BY + 0.5, BY + 0.58, fl, fl + 4.0, tile_w, G)
    box(f"{G}_Faianta", x0 + 5.8, tx1, BY + 0.5, BY + 0.58, fl, fl + 4.0, tile_w, G)

    # ---------------- bathtub (hollow), shower, pleated curtain
    fbox(f"{G}_Cada", tx0, tx1, ty0, ty0 + 0.35, fl, fl + 1.9, porcelain, G, bev=0.1)
    fbox(f"{G}_Cada", tx0, tx1, ty1 - 0.3, ty1 - 0.08, fl, fl + 1.9, porcelain, G, bev=0.08)
    fbox(f"{G}_Cada", tx0 + 0.08, tx0 + 0.4, ty0, ty1, fl, fl + 1.9, porcelain, G, bev=0.08)
    fbox(f"{G}_Cada", tx1 - 0.4, tx1 - 0.08, ty0, ty1, fl, fl + 1.9, porcelain, G, bev=0.08)
    box(f"{G}_CadaFund", tx0 + 0.3, tx1 - 0.3, ty0 + 0.3, ty1 - 0.25, fl, fl + 0.6, enamel, G)
    cylM(f"{G}_Baterie", 0.12, 0.8, Matrix.Translation((tx0 + 0.45, ty0 + 1.3, fl + 2.6)) @ Matrix.Rotation(math.radians(90), 4, "Y"), chrome, G, segs=10)
    cylM(f"{G}_Dus", 0.12, 1.0, Matrix.Translation((tx0 + 0.55, ty0 + 1.3, fl + 7.0)) @ Matrix.Rotation(math.radians(70), 4, "Y"), chrome, G, segs=10)
    cyl(f"{G}_DusCap", tx0 + 1.0, ty0 + 1.3, fl + 6.6, fl + 6.9, 0.35, chrome, G, r2=0.15, segs=14)
    cylM(f"{G}_BaraDus", 0.07, tx1 - tx0, Matrix.Translation(((tx0 + tx1) / 2, ty0 + 0.1, fl + 7.4)) @ Matrix.Rotation(math.radians(90), 4, "Y"), chrome, G, segs=8)
    pleats(f"{G}_PerdeaDus", tx0 + 0.15, tx0 + 3.2, ty0 + 0.02, fl + 1.6, fl + 7.35, sheet, G, n=7, amp=0.22)

    # ---------------- toilet
    tyc = BY + 2.4
    fbox(f"{G}_Rezervor", ix0 + 0.08, ix0 + 0.85, tyc - 1.0, tyc + 1.0, fl + 1.6, fl + 3.3, porcelain, G, bev=0.12)
    fbox(f"{G}_RezervorCapac", ix0 + 0.05, ix0 + 0.95, tyc - 1.05, tyc + 1.05, fl + 3.3, fl + 3.45, porcelain, G, bev=0.06)
    cyl(f"{G}_ButonApa", ix0 + 0.5, tyc, fl + 3.45, fl + 3.52, 0.18, chrome, G, segs=12)
    cyl(f"{G}_ToaletaPicior", ix0 + 1.45, tyc, fl, fl + 0.85, 0.48, porcelain, G, r2=0.58, segs=20, sx=1.25, sy=1.0)
    cyl(f"{G}_ToaletaVas", ix0 + 1.75, tyc, fl + 0.85, fl + 1.45, 0.62, porcelain, G, r2=0.68, segs=24, sx=1.45, sy=1.0)
    cyl(f"{G}_ToaletaCapac", ix0 + 1.78, tyc, fl + 1.45, fl + 1.58, 0.68, porcelain, G, segs=24, sx=1.45, sy=1.0)
    fbox(f"{G}_ToaletaLegatura", ix0 + 0.8, ix0 + 1.2, tyc - 0.4, tyc + 0.4, fl + 0.85, fl + 1.65, porcelain, G, bev=0.08)
    cylM(f"{G}_SuportHartie", 0.25, 0.6, Matrix.Translation((ix0 + 0.35, tyc + 1.6, fl + 2.6)) @ Matrix.Rotation(math.radians(90), 4, "X"), sheet, G, segs=14)

    # ---------------- vanity with sink, mirror, light, towels
    vx0, vx1, vy0, vy1 = x0 + 5.65, bx1 - 0.5, BY + 0.9, BY + 3.9
    fbox(f"{G}_Lavoar", vx0, vx1, vy0, vy1, fl, fl + 2.75, wood, G, bev=0.05)
    for a, b in ((vy0 + 0.1, (vy0 + vy1) / 2 - 0.05), ((vy0 + vy1) / 2 + 0.05, vy1 - 0.1)):
        fbox(f"{G}_LavoarUsa", vx0 - 0.06, vx0, a, b, fl + 0.3, fl + 2.45, wood, G, bev=0.02)
        cyl(f"{G}_LavoarManer", vx0 - 0.1, (a + b) / 2 + (0.5 if a < vy0 + 1 else -0.5), fl + 1.8, fl + 2.2, 0.05, chrome, G, segs=8)
    fbox(f"{G}_LavoarBlat", vx0 - 0.25, vx1, vy0 - 0.1, vy1 + 0.1, fl + 2.75, fl + 3.0, marble, G, bev=0.03)
    cyl(f"{G}_Chiuveta", (vx0 + vx1) / 2 - 0.1, (vy0 + vy1) / 2, fl + 2.5, fl + 3.01, 0.55, enamel, G, segs=24, sx=0.9, sy=1.5)
    cyl(f"{G}_Robinet", vx1 - 0.25, (vy0 + vy1) / 2, fl + 3.0, fl + 3.8, 0.08, chrome, G, segs=10)
    fbox(f"{G}_RobinetCioc", vx1 - 0.75, vx1 - 0.2, (vy0 + vy1) / 2 - 0.07, (vy0 + vy1) / 2 + 0.07, fl + 3.65, fl + 3.8, chrome, G, bev=0.03)
    fbox(f"{G}_RamaOglinda", vx1 - 0.08, vx1, vy0, vy1, fl + 3.9, fl + 7.1, metal_b, G, bev=0.02)
    box(f"{G}_Oglinda", vx1 - 0.1, vx1 - 0.08, vy0 + 0.12, vy1 - 0.12, fl + 4.02, fl + 6.98, mirror, G)
    fbox(f"{G}_LampaOglinda", vx1 - 0.35, vx1, vy0 + 0.4, vy1 - 0.4, fl + 7.2, fl + 7.55, lamp_warm, G, bev=0.05)
    cylM(f"{G}_BaraProsop", 0.06, 2.4, Matrix.Translation((ix0 + 0.35, tyc - 0.4, fl + 5.6)) @ Matrix.Rotation(math.radians(90), 4, "X"), chrome, G, segs=8)
    soft(f"{G}_Prosop", ix0 + 0.15, ix0 + 0.5, tyc - 1.5, tyc + 0.7, fl + 4.2, fl + 5.7, sheet, G, r=0.12)
    soft(f"{G}_ProsoapeRaft", vx0 + 0.2, vx0 + 1.2, vy1 - 1.0, vy1 - 0.15, fl + 3.0, fl + 3.6, sheet, G, r=0.15)
    box(f"{G}_Ventilator", x0 + 3.0, x0 + 4.2, BY + 2.5, BY + 3.7, ceil - 0.06, ceil, trim, G)

    # ---------------- closet niche: rail, shelf, hangers, luggage rack
    cylM(f"{G}_Bara", 0.08, ix1 - bx1 - 0.6, Matrix.Translation(((bx1 + ix1) / 2, 19.6, fl + 6.6)) @ Matrix.Rotation(math.radians(90), 4, "Y"), chrome, G, segs=8)
    fbox(f"{G}_Raft", bx1, ix1, 17.6, D - WALL, fl + 7.3, fl + 7.5, wood_l, G, bev=0.03)
    for k in range(4):
        hx = bx1 + 1.2 + k * 1.3
        box(f"{G}_Umeras", hx, hx + 0.1, 18.6, 20.6, fl + 6.0, fl + 6.6, wood_l, G)
    fbox(f"{G}_SuportBagaj", bx1 + 1.0, ix1 - 1.0, 18.0, 21.0, fl + 1.6, fl + 1.8, wood_l, G, bev=0.03)
    for lx in (bx1 + 1.1, ix1 - 1.2):
        for ly in (18.1, 20.8):
            box(f"{G}_SuportBagaj", lx, lx + 0.12, ly, ly + 0.12, fl, fl + 1.6, chrome, G)
    soft(f"{G}_Pernele", bx1 + 0.4, ix1 - 0.4, 18.0, D - WALL - 0.2, fl + 7.5, fl + 8.2, sheet, G, r=0.15)

    # ---------------- bed (queen): frame, mattress, duvet, runner, pillows, upholstered headboard
    by0, by1 = 6.0, 11.8
    bxh = ix1 - 0.4  # head end
    fbox(f"{G}_PatCadru", bxh - 7.4, bxh, by0 - 0.1, by1 + 0.1, fl + 0.3, fl + 1.2, wood, G, bev=0.08)
    for lx, ly in ((bxh - 7.3, by0), (bxh - 7.3, by1 - 0.3), (bxh - 0.4, by0), (bxh - 0.4, by1 - 0.3)):
        box(f"{G}_PatPicior", lx, lx + 0.3, ly, ly + 0.3, fl, fl + 0.3, wood, G)
    soft(f"{G}_Saltea", bxh - 7.25, bxh - 0.05, by0 + 0.05, by1 - 0.05, fl + 1.2, fl + 2.45, sheet, G, r=0.3)
    soft(f"{G}_Pilota", bxh - 7.5, bxh - 1.9, by0 - 0.2, by1 + 0.2, fl + 1.5, fl + 2.7, duvet, G, r=0.4)
    soft(f"{G}_Rasfrant", bxh - 2.35, bxh - 1.75, by0 - 0.15, by1 + 0.15, fl + 2.3, fl + 2.85, sheet, G, r=0.2)
    soft(f"{G}_Traversa", bxh - 6.6, bxh - 5.2, by0 - 0.3, by1 + 0.3, fl + 2.55, fl + 2.8, runner, G, r=0.1)
    for py0, py1 in ((by0 + 0.25, (by0 + by1) / 2 - 0.1), ((by0 + by1) / 2 + 0.1, by1 - 0.25)):
        soft(f"{G}_Perna", bxh - 1.75, bxh - 0.35, py0, py1, fl + 2.4, fl + 3.35, sheet, G, r=0.4)
    soft(f"{G}_PernaDecor", bxh - 2.3, bxh - 1.6, (by0 + by1) / 2 - 1.0, (by0 + by1) / 2 + 1.0, fl + 2.6, fl + 3.7, runner, G, r=0.3)
    soft(f"{G}_Tablie", bxh, ix1 - 0.05, by0 - 0.6, by1 + 0.6, fl + 1.0, fl + 5.6, headb, G, r=0.15)
    # framed print above the bed
    fbox(f"{G}_RamaTablou", ix1 - 0.15, ix1 - 0.05, 7.0, 10.8, fl + 6.2, fl + 8.6, metal_b, G, bev=0.02)
    box(f"{G}_Tablou", ix1 - 0.18, ix1 - 0.15, 7.2, 10.6, fl + 6.4, fl + 8.4, art, G)
    # nightstands with drawer + lamp
    for ny0, ny1 in ((by0 - 1.9, by0 - 0.3), (by1 + 0.3, by1 + 1.9)):
        cy = (ny0 + ny1) / 2
        fbox(f"{G}_Noptiera", ix1 - 1.8, ix1 - 0.1, ny0, ny1, fl, fl + 2.1, wood, G, bev=0.06)
        fbox(f"{G}_NoptieraSertar", ix1 - 1.86, ix1 - 1.8, ny0 + 0.12, ny1 - 0.12, fl + 1.2, fl + 1.95, wood, G, bev=0.02)
        cyl(f"{G}_NoptieraManer", ix1 - 1.92, cy, fl + 1.5, fl + 1.65, 0.06, brass, G, segs=8)
        cyl(f"{G}_VeiozaPicior", ix1 - 0.95, cy, fl + 2.1, fl + 3.6, 0.28, porcelain, G, r2=0.12, segs=16)
        cyl(f"{G}_VeiozaAbajur", ix1 - 0.95, cy, fl + 3.4, fl + 4.5, 0.72, shade_m, G, r2=0.5, segs=20)
    # dresser with drawers, TV
    fbox(f"{G}_Comoda", ix0, ix0 + 1.8, 7.2, 13.4, fl, fl + 3.0, wood, G, bev=0.06)
    for k in range(3):
        z0 = fl + 0.25 + k * 0.9
        for a, b in ((7.35, 10.25), (10.35, 13.25)):
            fbox(f"{G}_ComodaSertar", ix0 + 1.8, ix0 + 1.86, a, b, z0, z0 + 0.8, wood, G, bev=0.02)
            fbox(f"{G}_ComodaManer", ix0 + 1.86, ix0 + 1.95, (a + b) / 2 - 0.4, (a + b) / 2 + 0.4, z0 + 0.35, z0 + 0.45, chrome, G, bev=0.02)
    fbox(f"{G}_TVPicior", ix0 + 0.5, ix0 + 1.2, 9.8, 10.8, fl + 3.0, fl + 3.1, metal_b, G, bev=0.02)
    box(f"{G}_TVPicior", ix0 + 0.75, ix0 + 0.9, 10.2, 10.4, fl + 3.1, fl + 3.7, metal_b, G)
    fbox(f"{G}_TV", ix0 + 0.7, ix0 + 0.85, 7.9, 12.7, fl + 3.6, fl + 6.3, black, G, bev=0.03)
    fbox(f"{G}_Telecomanda", ix0 + 1.2, ix0 + 1.45, 8.2, 8.8, fl + 3.0, fl + 3.08, black, G, bev=0.02)
    # PTAC air conditioner under the window
    fbox(f"{G}_AerConditionat", w0 + 0.8, w0 + 4.6, WALL, WALL + 0.95, fl + 0.1, fl + 1.9, trim, G, bev=0.06)
    for k in range(6):
        gx = w0 + 1.1 + k * 0.55
        box(f"{G}_GrilaInt", gx, gx + 0.3, WALL + 0.2, WALL + 0.75, fl + 1.9, fl + 1.94, metal_b, G)
    # pleated curtains + rod
    pleats(f"{G}_Draperie", w0 - 1.3, w0 + 0.9, WALL + 0.55, fl + 0.2, wz1 + 0.7, curtain, G, n=6)
    pleats(f"{G}_Draperie", w1 - 0.9, min(w1 + 1.3, ix1 - 0.1), WALL + 0.55, fl + 0.2, wz1 + 0.7, curtain, G, n=6)
    cylM(f"{G}_Galerie", 0.07, w1 - w0 + 2.8, Matrix.Translation(((w0 + w1) / 2, WALL + 0.7, wz1 + 0.85)) @ Matrix.Rotation(math.radians(90), 4, "Y"), metal_b, G, segs=8)
    # armchair + round table + chair by the window
    soft(f"{G}_FotoliuSezut", x0 + 11.9, ix1 - 0.2, 1.9, 4.0, fl + 0.4, fl + 1.7, fabric, G, r=0.25)
    soft(f"{G}_FotoliuSpatar", ix1 - 0.85, ix1 - 0.15, 1.9, 4.0, fl + 1.5, fl + 3.8, fabric, G, r=0.25)
    for ay0, ay1 in ((1.8, 2.3), (3.5, 4.0)):
        soft(f"{G}_FotoliuBrat", x0 + 11.9, ix1 - 0.2, ay0, ay1, fl + 0.4, fl + 2.5, fabric, G, r=0.2)
    for lx in (x0 + 12.0, ix1 - 0.4):
        for ly in (1.9, 3.75):
            box(f"{G}_FotoliuPicior", lx, lx + 0.18, ly, ly + 0.18, fl, fl + 0.4, wood, G)
    cyl(f"{G}_MasaBlat", x0 + 10.2, 3.2, fl + 2.35, fl + 2.5, 1.05, wood, G, segs=28)
    cyl(f"{G}_MasaPicior", x0 + 10.2, 3.2, fl + 0.1, fl + 2.35, 0.12, metal_b, G, segs=10)
    cyl(f"{G}_MasaBaza", x0 + 10.2, 3.2, fl, fl + 0.1, 0.6, metal_b, G, segs=18)
    fbox(f"{G}_ScaunSezut", x0 + 7.6, x0 + 9.0, 2.5, 3.9, fl + 1.5, fl + 1.7, wood, G, bev=0.04)
    fbox(f"{G}_ScaunSpatar", x0 + 7.6, x0 + 7.75, 2.5, 3.9, fl + 1.7, fl + 3.6, wood, G, bev=0.04)
    for lx in (x0 + 7.62, x0 + 8.82):
        for ly in (2.52, 3.72):
            box(f"{G}_ScaunPicior", lx, lx + 0.16, ly, ly + 0.16, fl, fl + 1.5, wood, G)
    # floor lamp in the corner
    cyl(f"{G}_LampadarBaza", ix0 + 0.9, 14.6, fl, fl + 0.12, 0.5, metal_b, G, segs=16)
    cyl(f"{G}_LampadarStalp", ix0 + 0.9, 14.6, fl + 0.12, fl + 5.8, 0.07, metal_b, G, segs=8)
    cyl(f"{G}_LampadarAbajur", ix0 + 0.9, 14.6, fl + 5.5, fl + 6.7, 0.75, shade_m, G, r2=0.55, segs=20)
    # ceiling light + smoke detector
    cyl(f"{G}_Plafoniera", x0 + 7.5, 8.0, ceil - 0.4, ceil, 1.1, lamp_warm, G, r2=0.8, segs=24)
    cyl(f"{G}_DetectorFum", x0 + 5.0, 4.5, ceil - 0.2, ceil, 0.35, trim, G, segs=14)
    box(f"{G}_Tavan", ix0, ix1, WALL, D - WALL, ceil - 0.02, ceil, ceiling, f"{F}_Tavan")


# ================================================================ room wings
num = {0: 1, 1: 1}
for wx0, wx1 in WINGS:
    for f in range(2):
        zA = f * FH
        zB = zA + FH + (0.4 if f == 1 else 0)
        ft = zA + 0.4
        F = f"F{f + 1}"
        box(f"{F}_Placa", wx0, wx1, WALL, D - WALL, zA - (0.6 if f == 0 else 0.8), ft, concrete, f"{F}_Placa",
            faces={"-z": ceiling})
        for x, inner in ((wx0, "+x"), (wx1, "-x")):
            a, b = (x, x + WALL) if inner == "+x" else (x - WALL, x)
            box(f"{F}_PereteCapat", a, b, 0, D, zA - (0.6 if f == 0 else 0), zB, stucco, f"{F}_Capete", faces={inner: paint})
        for i in range(WR):
            n = f"{f + 1}{num[f]:02d}"
            num[f] += 1
            room(wx0 + i * RW, f, n, i == 0, i == WR - 1)

# walkway, balcony, posts, railing, mansard roof, gutters, stairs - per wing
for wing, (wx0, wx1) in enumerate(WINGS):
    outer = wx0 if wing == 0 else wx1         # end of the wing away from the reception
    sgn = -1 if wing == 0 else 1               # direction away from the reception
    WN = "V" if wing == 0 else "E"
    ox = outer + sgn * 7.5                     # outer edge of the stair landing
    lo, hi = min(wx0, ox), max(wx1, ox)
    box(f"F1_Alee{WN}", lo, hi, -8, 0, -0.6, 0.4, concrete, "F1_Alee", bev=0.05)
    box(f"F1_Bordura{WN}", lo, hi, -8.4, -8, -0.6, 0.55, concrete, "F1_Alee", bev=0.08)
    box(f"F2_Balcon{WN}", wx0, wx1, -7.5, 0, FH - 0.8, FH + 0.4, concrete, "F2_Balcon", faces={"-z": ceiling})
    box(f"F2_Palier{WN}", min(outer, ox), max(outer, ox), -7.5, 4, FH - 0.8, FH + 0.4, concrete, "F2_Balcon", faces={"-z": ceiling})
    # square steel posts at every room boundary + the landing
    xs = [wx0 + k * RW for k in range(WR + 1)] + [ox - sgn * 0.4]
    for x in xs:
        if abs(x) <= LX + 0.01:
            continue
        box("Stalp", x - 0.35, x + 0.35, -7.6, -6.9, 0.4, TOP, trim, "Stalpi", bev=0.06)
    # railing: top rail, bottom rail, balusters (open towards the stairs)
    rz = FH + 0.4
    ra, rb = (min(wx0, ox) + (0 if wing else 7.5), max(wx1, ox) - (7.5 if wing else 0))
    ra, rb = (wx0 - 0.0, wx1) if True else (ra, rb)
    box(f"F2_BalustradaSus{WN}", ra, rb, -7.5, -7.1, rz + 3.3, rz + 3.6, alu, "F2_Balustrada", bev=0.05)
    box(f"F2_BalustradaJos{WN}", ra, rb, -7.4, -7.2, rz + 0.4, rz + 0.6, alu, "F2_Balustrada")
    x = ra + 0.5
    while x < rb:
        box("F2_Balust", x - 0.06, x + 0.06, -7.36, -7.24, rz + 0.6, rz + 3.3, alu, "F2_Balustrada")
        x += 0.9
    # landing railing on the far side
    la, lb = sorted((outer + sgn * 0.0, ox))
    box(f"F2_BalustradaPalier{WN}", ox - 0.2 if wing else ox, ox + 0.2 if wing else ox + 0.4, -1.0, 4, rz + 3.3, rz + 3.6, alu, "F2_Balustrada")

    # roof: flat, thick rounded slab overhanging the balcony (stylized)
    span0 = wx0 - (8.5 if wing == 0 else 0)
    span1 = wx1 + (8.5 if wing == 1 else 0)
    soft(f"Acoperis{WN}", span0 - 1.2, span1 + 1.2, -9.4, D + 1.4, TOP, TOP + 1.8, gravel, "Acoperis", r=0.8)
    box(f"AcoperisSub{WN}", span0, span1, -8.6, D, TOP - 0.05, TOP + 0.2, trim, "Acoperis")
    for k in range(2):
        acx = wx0 + 20 + k * 45
        fbox(f"AC_Acoperis{WN}", acx, acx + 6, 8, 14, TOP + 1.8, TOP + 4.8, trim, "Acoperis", bev=0.1)
        box(f"AC_Grila{WN}", acx + 0.5, acx + 5.5, 7.95, 8.0, TOP + 2.2, TOP + 4.4, metal_b, "Acoperis")

    # stairs: from the walkway up to the landing (top step next to the landing)
    SX0, SX1 = (outer + sgn * 1.0, outer + sgn * 6.5)
    SX0, SX1 = min(SX0, SX1), max(SX0, SX1)
    steps, rise, run = 15, FH / 15, 1.45
    for s in range(steps):
        y1 = -8 - (steps - 1 - s) * run
        box("Treapta", SX0, SX1, y1 - run, y1, 0.4 + s * rise - 0.3, 0.4 + (s + 1) * rise, concrete, "Scara", bev=0.04)
        box("TreaptaNas", SX0, SX1, y1 - run - 0.05, y1 - run + 0.15, 0.4 + (s + 1) * rise - 0.05, 0.4 + (s + 1) * rise + 0.02, alu, "Scara")
    Ls = math.hypot(steps * run, FH)
    ang = math.atan2(FH, steps * run)
    for x in (SX0 - 0.15, SX1 + 0.15):
        mid = Vector((x, -8 - steps * run / 2, 0.4 + FH / 2 - 0.6))
        rbox("Vang", (0.3, Ls, 1.4), Matrix.Translation(mid) @ Matrix.Rotation(ang, 4, "X"), alu, "Scara", bev=0.04)
        mid = Vector((x, -8 - steps * run / 2, 0.4 + FH / 2 + 3.3))
        rbox("ManaCurenta", (0.2, Ls, 0.2), Matrix.Translation(mid) @ Matrix.Rotation(ang, 4, "X"), alu, "Scara", bev=0.06)
        for s in range(0, steps + 1, 3):
            y = -8 - (steps - s) * run
            box("StalpScara", x - 0.08, x + 0.08, y - 0.08, y + 0.08, 0.4 + s * rise, 0.4 + s * rise + 3.3, alu, "Scara")
    box("StalpPalier", ox - 0.4 if wing else ox, ox if wing else ox + 0.4, -7.9, -7.5, 0.4, FH - 0.8, trim, "Scara")

# ice + vending machines against the east end wall, under the landing
ex = WINGS[1][1]
fbox("Automat", ex + 0.1, ex + 2.7, 1.5, 5.3, 0.4, 7.6, vend, "F1_Automate", faces={"+x": vend_glow}, bev=0.08)
fbox("MasinaGheata", ex + 0.1, ex + 2.9, 6.3, 10.3, 0.4, 6.2, trim, "F1_Automate", bev=0.1)
fbox("MasinaGheataUsa", ex + 2.9, ex + 3.0, 6.7, 9.9, 1.0, 4.0, chrome, "F1_Automate", bev=0.03)
text("ICE", (ex + 3.05, 8.3, 5.0), 1.2, sign_red, "F1_Automate", rot_z=90)

# ================================================================ reception block (centre)
RS = "Receptie_Structura"
RG = "Receptie_Geamuri"
LW = 1.0
ridge = LH + (LX + 1) * math.tan(PITCH)
box("Receptie_Fundatie", -LX, LX, LY0, LY1, -0.6, 0.35, concrete, RS)
box("Receptie_Podea", -LX + LW, LX - LW, LY0 + LW, LY1 - LW, 0.35, 0.4, lobby_floor, RS)
# side walls with a door onto each walkway, windows at the front and at the back
for side in (-1, 1):
    xo = side * LX
    a, b = (xo, xo + LW) if side < 0 else (xo - LW, xo)
    holes = [(-7.0, -1.0, 0.4, 9.2), (-16.0, -10.0, 3.0, 15.0), (27.0, 33.0, 3.0, 15.0), (35.0, 41.0, 3.0, 15.0)]
    wall("y", "Receptie_PereteLateral", LY0, LY1, a, b, -0.6, LH, holes, stucco, RS,
         faces={("+x" if side < 0 else "-x"): stucco_in})
    for ha, hb, hz0, hz1 in holes[1:]:
        window("y", "Receptie_Fereastra", ha, hb, hz0, hz1, a, b, RS, RG, panes=2)
        box("Receptie_Pervaz", min(a, b) - 0.4 if side < 0 else max(a, b) - 0.3, min(a, b) + 0.3 if side < 0 else max(a, b) + 0.4,
            ha - 0.4, hb + 0.4, hz0 - 0.3, hz0, concrete, RS)
    # glass side door to the walkway (separate object)
    window("y", "Receptie_UsaLaterala", -7.0, -1.0, 0.4, 9.2, a, b, "Receptie_Usi", "Receptie_Usi", panes=1)
    fbox("Receptie_UsaLateralaBara", (a + b) / 2 - 0.6, (a + b) / 2 + 0.6, -6.6, -6.4, 3.8, 4.1, chrome, "Receptie_Usi", bev=0.03)
    text("RECEPȚIE", (xo + side * 0.1, -4.0, 10.6), 0.9, black, RS, rot_z=90 if side > 0 else -90, depth=0.06)
# back wall (shops are against it)
box("Receptie_PereteSpate", -LX, LX, LY1 - LW, LY1, -0.6, LH, stucco, RS, faces={"-y": stucco_in})
# front: stucco pilasters, brick bulkhead, aluminium storefront with double doors in the middle
DX = 5.5
box("Receptie_Pilastru", -LX, -LX + 6, LY0, LY0 + LW, -0.6, LH, stucco, RS, faces={"+y": stucco_in}, bev=0.1)
box("Receptie_Pilastru", LX - 6, LX, LY0, LY0 + LW, -0.6, LH, stucco, RS, faces={"+y": stucco_in}, bev=0.1)
box("Receptie_Fronton", -LX + 6, LX - 6, LY0, LY0 + LW, 15.0, LH, stucco, RS, faces={"+y": stucco_in})
for a, b in ((-LX + 6, -DX), (DX, LX - 6)):
    box("Receptie_Soclu", a, b, LY0 - 0.2, LY0 + LW, -0.6, 2.2, brick, RS)
    box("Receptie_SocluCapac", a, b, LY0 - 0.35, LY0 + LW + 0.1, 2.2, 2.45, concrete, RS, bev=0.04)
    n = max(1, round((b - a) / 5.5))
    window("x", "Receptie_Vitrina", a, b, 2.45, 15.0, LY0, LY0 + LW, RS, RG, panes=n, fr=0.35)
window("x", "Receptie_Supralumina", -DX, DX, 10.0, 15.0, LY0, LY0 + LW, RS, RG, panes=2, fr=0.35)
box("Receptie_TocIntrare", -DX, DX, LY0, LY0 + LW, 9.6, 10.0, alu, RS)
for a, b in ((-DX + 0.1, -0.05), (0.05, DX - 0.1)):
    window("x", "Receptie_Usa", a, b, 0.4, 9.6, LY0 + 0.25, LY0 + 0.75, "Receptie_Usi", "Receptie_Usi", panes=1, fr=0.45)
    hx = b - 0.6 if a < 0 else a + 0.6
    box("Receptie_UsaManer", hx - 0.1, hx + 0.1, LY0 - 0.35, LY0 + 1.35, 2.5, 7.0, chrome, "Receptie_Usi")
# flat roof: thick rounded slab with a big overhang (stylized), flat ceiling + decorative beams inside
soft("Receptie_Acoperis", -LX - 2.5, LX + 2.5, LY0 - 2.5, LY1 + 2.5, LH, LH + 2.4, gravel, "Receptie_Acoperis", r=1.0)
box("Receptie_Tavan", -LX + LW, LX - LW, LY0 + LW, LY1 - LW, LH - 0.1, LH, ceiling, "Receptie_Acoperis")
for ty in (2.0, 14.0, 26.0, 38.0):
    fbox("Receptie_Grinda", -LX + LW, LX - LW, ty - 0.6, ty + 0.6, 23.2, LH - 0.1, wood, "Receptie_Grinzi", bev=0.08)
# wainscot (wood panelling) + baseboards on the inside walls
WS = "Receptie_Lambriu"
for side in (-1, 1):
    xi = side * (LX - LW)
    a, b = (xi, xi + side * 0.15) if side > 0 else (xi - 0.15, xi)
    a, b = min(xi, xi - side * 0.15), max(xi, xi - side * 0.15)
    for ya, yb in ((LY0 + LW, -16.0), (-10.0, -7.0), (-1.0, 27.0)):
        fbox(WS, a, b, ya, yb, 0.4, 4.6, wood, WS, bev=0.03)
        fbox(WS, a - 0.05 if side > 0 else a, b if side > 0 else b + 0.05, ya, yb, 4.6, 4.85, wood, WS, bev=0.03)
# columns (round, with base and capital) holding the tie beams
for cx in (-14.0, 14.0):
    for cy in (14.0, 26.0):
        cyl("Receptie_Coloana", cx, cy, 1.0, 22.6, 0.9, trim, "Receptie_Coloane", segs=24)
        fbox("Receptie_ColoanaBaza", cx - 1.3, cx + 1.3, cy - 1.3, cy + 1.3, 0.4, 1.0, concrete, "Receptie_Coloane", bev=0.08)
        fbox("Receptie_ColoanaCapitel", cx - 1.2, cx + 1.2, cy - 1.2, cy + 1.2, 22.6, 23.2, trim, "Receptie_Coloane", bev=0.08)
# pendant lights hanging from the tie beams
for ty in (2.0, 14.0, 26.0):
    for px in (-22.0, 0.0, 22.0):
        cyl("Receptie_Cablu", px, ty, 18.0, 23.2, 0.05, metal_b, "Receptie_Lustre", segs=6)
        cyl("Receptie_Pendul", px, ty, 16.8, 18.2, 1.8, metal_b, "Receptie_Lustre", r2=0.35, segs=24)
        cyl("Receptie_Bec", px, ty, 16.7, 16.95, 1.5, lamp_warm, "Receptie_Lustre", segs=20)

# ---------------- thin teal canopy on slim poles in front of the entrance
PC = "Receptie_Copertina"
CX, CY0, CY1, CZ = 16.0, -36.0, LY0, 13.5
soft("Copertina", -CX, CX, CY0, CY1 + 0.6, CZ, CZ + 1.2, teal, PC, r=0.45)
box("Copertina_Sub", -CX + 0.5, CX - 0.5, CY0 + 0.5, CY1, CZ - 0.05, CZ + 0.1, trim, PC)
for cx in (-CX + 1.4, CX - 1.4):
    cyl("Copertina_Stalp", cx, CY0 + 1.4, 0.3, CZ, 0.35, teal_d, PC, segs=12)
    cyl("Copertina_StalpBaza", cx, CY0 + 1.4, -0.6, 0.6, 0.8, concrete, PC, segs=14)
for lx in (-8.0, 0.0, 8.0):
    for ly in (CY0 + 5, CY0 + 12):
        cyl("Copertina_Spot", lx, ly, CZ - 0.12, CZ - 0.04, 0.6, bulb, PC, segs=16)
fbox("Copertina_Firma", -7.5, 7.5, CY0 - 0.5, CY0 - 0.05, CZ + 1.2, CZ + 3.6, sign_board, PC, bev=0.1)
text("RECEPȚIE", (0, CY0 - 0.6, CZ + 2.4), 1.6, red_flat, PC, depth=0.1)
box("Copertina_Pavaj", -CX - 2, CX + 2, CY0 - 2, CY1, -0.6, 0.3, concrete, PC, bev=0.15)
# ---------------- rooftop neon sign "MOTEL" on a metal frame + board "TRIPLE T"
RN = "Receptie_Neon"
rz0 = LH + 2.4
for px_ in (-13.0, 13.0):
    box("Neon_Suport", px_ - 0.3, px_ + 0.3, LY0 + 5.0, LY0 + 5.6, rz0, rz0 + 13.0, metal_b, RN)
    M = Matrix.Translation((px_, LY0 + 8.0, rz0 + 4.0)) @ Matrix.Rotation(math.radians(-35), 4, "X")
    rbox("Neon_Contrafisa", (0.4, 0.4, 9.5), M, metal_b, RN)
box("Neon_Bara", -17.0, 17.0, LY0 + 5.0, LY0 + 5.6, rz0 + 5.4, rz0 + 5.9, metal_b, RN)
text("MOTEL", (0, LY0 + 4.6, rz0 + 9.2), 7.5, sign_red, RN, depth=0.7)
fbox("Neon_Panou", -9.0, 9.0, LY0 + 2.0, LY0 + 2.6, rz0 + 0.6, rz0 + 4.6, sign_board, RN, bev=0.15)
fbox("Neon_PanouRama", -9.4, 9.4, LY0 + 2.3, LY0 + 2.7, rz0 + 0.2, rz0 + 5.0, teal_d, RN, bev=0.1)
text("TRIPLE T  -  NON-STOP", (0, LY0 + 1.9, rz0 + 2.6), 1.5, teal_d, RN, depth=0.08)
for px_ in (-6.0, 6.0):
    box("Neon_PanouPicior", px_ - 0.2, px_ + 0.2, LY0 + 2.6, LY0 + 3.0, rz0, rz0 + 0.6, metal_b, RN)
# ---------------- reception desk (west side, facing the entrance / east)
RB = "Receptie_Birou"
DXF = -24.0                      # guest face of the desk
fbox("Birou_Fata", DXF - 0.6, DXF, -9.0, 7.0, 0.4, 4.9, wood, RB, bev=0.05)
for k in range(4):
    py = -8.6 + k * 4.0
    fbox("Birou_Panou", DXF, DXF + 0.08, py, py + 3.4, 0.9, 4.4, wood, RB, bev=0.03)
fbox("Birou_Blat", DXF - 0.9, DXF + 0.5, -9.3, 7.3, 4.9, 5.2, marble, RB, bev=0.04)
fbox("Birou_Lucru", DXF - 3.2, DXF - 0.6, -9.0, 7.0, 3.0, 3.25, wood_l, RB, bev=0.04)
for y0_, y1_ in ((-9.0, -7.6), (5.6, 7.0)):
    fbox("Birou_Retur", -33.0, DXF - 0.6, y0_, y1_, 0.4, 3.25, wood, RB, bev=0.05)
fbox("Birou_Plinta", DXF - 0.5, DXF + 0.1, -9.1, 7.1, 0.4, 0.8, black, RB, bev=0.02)
for my in (-4.5, 2.5):
    fbox("Monitor", DXF - 2.4, DXF - 2.3, my - 1.3, my + 1.3, 3.9, 5.5, black, RB, bev=0.03)
    box("MonitorPicior", DXF - 2.5, DXF - 2.2, my - 0.15, my + 0.15, 3.25, 3.9, metal_b, RB)
    fbox("Tastatura", DXF - 1.9, DXF - 1.3, my - 1.0, my + 1.0, 3.25, 3.35, black, RB, bev=0.02)
fbox("Telefon", DXF - 2.0, DXF - 1.2, -1.5, -0.6, 3.25, 3.6, black, RB, bev=0.05)
cyl("Clopotel", DXF + 0.0, -1.0, 5.2, 5.45, 0.3, brass, RB, r2=0.08, segs=14)
fbox("Birou_Pliante", DXF - 0.4, DXF + 0.3, 4.0, 5.6, 5.2, 6.3, wood_l, RB, bev=0.03)
for k in range(2):
    sx = -29.5 + k * 0.0
    sy = -4.5 + k * 7.0
    cyl("ScaunBirou_Baza", sx, sy, 0.45, 0.6, 1.0, metal_b, RB, segs=5)
    cyl("ScaunBirou_Piston", sx, sy, 0.6, 2.4, 0.12, chrome, RB, segs=8)
    soft("ScaunBirou_Sezut", sx - 1.0, sx + 1.0, sy - 1.0, sy + 1.0, 2.4, 2.9, black, RB, r=0.2)
    soft("ScaunBirou_Spatar", sx - 1.15, sx - 0.85, sy - 0.9, sy + 0.9, 3.0, 5.2, black, RB, r=0.15)
# back wall behind the desk: key cabinet, sign, clock, staff door
xw = -LX + LW
fbox("Dulap_Chei", xw, xw + 0.8, -6.0, 2.0, 4.0, 10.5, wood, RB, bev=0.05)
for c in range(8):
    for r in range(4):
        cyy = -5.6 + c * 0.95
        box("Cutie_Cheie", xw + 0.8, xw + 0.85, cyy, cyy + 0.75, 4.5 + r * 1.45, 5.7 + r * 1.45, black, RB)
        fbox("Cheie", xw + 0.85, xw + 0.95, cyy + 0.3, cyy + 0.45, 4.8 + r * 1.45, 5.3 + r * 1.45, brass, RB, bev=0.02)
text("RECEPȚIE", (xw + 0.12, -2.0, 14.0), 1.8, brass, RB, rot_z=90, depth=0.15)
cylM("Ceas", 1.1, 0.15, Matrix.Translation((xw + 0.1, 6.0, 12.5)) @ Matrix.Rotation(math.radians(90), 4, "Y"), trim, RB, segs=28, caps=porcelain)
fbox("UsaPersonal", xw, xw + 0.25, 8.5, 12.5, 0.4, 8.6, wood, RB, bev=0.05)
fbox("UsaPersonalManer", xw + 0.25, xw + 0.4, 11.6, 12.1, 3.8, 4.0, chrome, RB, bev=0.02)
fbox("Pliante_Raft", -21.0, -19.5, 8.0, 11.0, 0.4, 6.0, wood_l, RB, bev=0.04)
for k in range(4):
    fbox("Pliant", -21.1, -21.0, 8.3, 10.7, 1.0 + k * 1.3, 2.0 + k * 1.3, sign_board, RB, bev=0.01)
# luggage cart + water cooler near the desk
RD = "Receptie_Decor"
fbox("Carucior_Baza", -20.0, -15.0, -14.0, -11.0, 0.9, 1.2, brass, RD, bev=0.04)
for cx_ in (-20.0, -15.0):
    cyl("Carucior_Roata", cx_ + (0.4 if cx_ < -17 else -0.4), -12.5, 0.4, 0.9, 0.35, black, RD, segs=12)
for cx_ in (-19.9, -15.25):
    box("Carucior_Bara", cx_, cx_ + 0.15, -12.6, -12.45, 1.2, 8.0, brass, RD)
cylM("Carucior_Sus", 0.12, 5.0, Matrix.Translation((-17.5, -12.5, 8.0)) @ Matrix.Rotation(math.radians(90), 4, "Y"), brass, RD, segs=10)
fbox("Bagaj", -19.6, -16.8, -13.7, -11.7, 1.2, 4.6, leather, RD, bev=0.2)
fbox("Bagaj", -16.6, -15.4, -13.5, -11.9, 1.2, 3.4, fabric, RD, bev=0.15)

# ---------------- lounge (east side)
LG = "Receptie_Lounge"
box("Covor_Lounge", 16.0, 33.0, 2.0, 20.0, 0.4, 0.48, rug, LG, bev=0.02)
# sofa against the east wall
sx0_, sx1_ = 30.4, 34.6
fbox("Canapea_Baza", sx0_, sx1_, 5.5, 16.5, 0.6, 1.8, leather, LG, bev=0.15)
for k in range(3):
    cy0 = 5.9 + k * 3.55
    soft("Canapea_Perna", sx0_ - 0.1, sx1_ - 1.0, cy0, cy0 + 3.45, 1.8, 2.8, leather, LG, r=0.35)
    soft("Canapea_Spatar", sx1_ - 1.2, sx1_, cy0, cy0 + 3.45, 2.6, 5.4, leather, LG, r=0.35)
for ay in (4.7, 16.5):
    soft("Canapea_Brat", sx0_, sx1_, ay, ay + 0.8, 0.6, 3.6, leather, LG, r=0.3)
# two armchairs facing the sofa
for ay in (6.0, 12.4):
    soft("Fotoliu_Sezut", 18.6, 22.2, ay, ay + 3.6, 0.9, 2.2, fabric, LG, r=0.35)
    soft("Fotoliu_Spatar", 18.0, 19.0, ay, ay + 3.6, 1.6, 4.8, fabric, LG, r=0.3)
    for by in (ay - 0.2, ay + 3.3):
        soft("Fotoliu_Brat", 18.0, 22.2, by, by + 0.5, 0.9, 3.0, fabric, LG, r=0.2)
    for lx in (18.2, 21.8):
        for ly in (ay + 0.1, ay + 3.3):
            cyl("Fotoliu_Picior", lx, ly, 0.48, 0.9, 0.12, wood, LG, segs=8)
fbox("Masuta_Cafea", 23.5, 28.5, 7.5, 14.5, 1.6, 2.0, wood, LG, bev=0.08)
for lx in (23.8, 28.0):
    for ly in (7.8, 14.0):
        box("Masuta_Picior", lx, lx + 0.25, ly, ly + 0.25, 0.48, 1.6, metal_b, LG)
fbox("Reviste", 25.0, 26.6, 9.0, 10.8, 2.0, 2.15, sign_board, LG, bev=0.02)
cyl("Vaza", 26.6, 12.2, 2.0, 3.1, 0.35, porcelain, LG, r2=0.22, segs=16)
for ly in (2.6, 18.2):
    fbox("Masuta_Laterala", 31.5, 34.0, ly - 1.0, ly + 1.0, 0.48, 2.6, wood, LG, bev=0.06)
    cyl("Lampa_Picior", 32.7, ly, 2.6, 4.2, 0.35, porcelain, LG, r2=0.15, segs=16)
    cyl("Lampa_Abajur", 32.7, ly, 4.0, 5.3, 0.9, shade_m, LG, r2=0.6, segs=20)
# framed pictures above the sofa
for py in (6.5, 12.5):
    fbox("Tablou_Rama", LX - LW - 0.12, LX - LW, py, py + 4.5, 7.5, 11.0, metal_b, LG, bev=0.03)
    box("Tablou_Lounge", LX - LW - 0.16, LX - LW - 0.12, py + 0.2, py + 4.3, 7.7, 10.8, art, LG)
# plants in pots
def plant(x, y, group, h=1.0):
    cyl("Ghiveci", x, y, 0.4, 0.4 + 2.2 * h, 1.0 * h, pot, group, r2=1.2 * h, segs=20)
    for dx, dy, dz, r in ((0, 0, 4.4, 1.6), (0.8, 0.4, 3.4, 1.2), (-0.7, -0.5, 5.4, 1.1), (0.3, -0.7, 6.2, 0.9)):
        me_name = "Planta"
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r * h * S)
        for v in bm.verts:
            v.co += Vector((x + dx * h, y + dy * h, dz * h)) * S
        for fc in bm.faces:
            fc.smooth = True
        finish(bm, me_name, [leaf], group)
for px, py in ((-LX + 3, LY0 + 3), (LX - 3, LY0 + 3), (-DX - 2.5, LY0 + 3), (DX + 2.5, LY0 + 3), (LX - 3, 22.5), (16.5, 1.0)):
    plant(px, py, RD)
fbox("Pres_Intrare", -5.0, 5.0, LY0 + 1.2, LY0 + 7.2, 0.4, 0.46, metal_b, RD, bev=0.02)
fbox("Covor_Traseu", -3.5, 3.5, LY0 + 7.2, 24.0, 0.4, 0.45, rug, RD, bev=0.02)
# water cooler
fbox("Dozator", -21.0, -19.4, 0.0, 1.6, 0.4, 5.4, trim, RD, bev=0.08)
cyl("Dozator_Bidon", -20.2, 0.8, 5.4, 7.6, 0.7, glass, RD, r2=0.55, segs=18)

# ---------------- 4 shop bays along the back wall
BAY_Y0, BAY_Y1 = 30.0, LY1 - LW
inner = 2 * (LX - LW)
BW = (inner - 3 * 1.0) / 4
for k in range(4):
    a = -LX + LW + k * (BW + 1.0)
    SG = f"ZonaShop_{k + 1}"
    box(f"ZonaShop_{k + 1}", a, a + BW, BAY_Y0, BAY_Y1, 0.4, 0.46, shop_floor, SG)
    if k < 3:
        fbox("Shop_Perete", a + BW, a + BW + 1.0, BAY_Y0, BAY_Y1, 0.4, 13.0, stucco_in, "Receptie_Shopuri", bev=0.06)
    # sign board above the bay opening (blank: the shop name goes here)
    FG = f"FirmaShop_{k + 1}"
    fbox(f"FirmaShop_{k + 1}", a + 1.0, a + BW - 1.0, BAY_Y0 - 0.5, BAY_Y0 - 0.1, 13.6, 16.6, sign_board, FG, bev=0.05)
    text(f"SHOP {k + 1}", (a + BW / 2, BAY_Y0 - 0.6, 15.1), 1.5, black, FG, depth=0.05)
    # small counter at the back of the bay (separate object, easy to replace)
    TG = f"ShopTejghea_{k + 1}"
    fbox(f"ShopTejghea_{k + 1}", a + 3.0, a + BW - 3.0, BAY_Y1 - 5.5, BAY_Y1 - 3.5, 0.46, 4.2, wood, TG, bev=0.06)
    fbox(f"ShopTejghea_{k + 1}", a + 2.8, a + BW - 2.8, BAY_Y1 - 5.7, BAY_Y1 - 3.3, 4.2, 4.45, marble, TG, bev=0.03)
    fbox(f"ShopRafturi_{k + 1}", a + 1.0, a + BW - 1.0, BAY_Y1 - 1.2, BAY_Y1, 0.46, 10.0, wood_l, TG, bev=0.05)
    for r in range(4):
        box(f"ShopRaft_{k + 1}", a + 1.0, a + BW - 1.0, BAY_Y1 - 2.2, BAY_Y1 - 1.2, 2.0 + r * 2.2, 2.2 + r * 2.2, wood_l, TG)
    for lx in (a + BW * 0.3, a + BW * 0.7):
        fbox("Shop_Lumina", lx - 1.5, lx + 1.5, BAY_Y0 + 4, BAY_Y0 + 8, 12.8, 13.0, lamp_warm, "Receptie_Shopuri", bev=0.03)
# header beam over the shop fronts + ceiling over the bays
fbox("Shop_Grinda", -LX + LW, LX - LW, BAY_Y0 - 0.1, BAY_Y0 + 1.0, 13.0, 17.0, stucco_in, "Receptie_Shopuri", bev=0.08)
box("Shop_Tavan", -LX + LW, LX - LW, BAY_Y0, BAY_Y1, 13.0, 13.4, ceiling, "Receptie_Shopuri")

# ---------------- roadside oval sign on a pole, with bulbs and a vacancy sign
PS = "PanouStradal"
PX, PY, PZ = 58.0, -62.0, 40.0
cyl("Panou_Baza", PX, PY, -0.6, 0.8, 2.4, concrete, PS, segs=20)
cyl("Panou_Stalp", PX, PY, 0.8, PZ - 6.0, 0.8, teal, PS, segs=16)
fbox("Panou_Liber", PX - 6.0, PX + 6.0, PY - 0.6, PY + 0.6, 28.0, 31.0, sign_board, PS, bev=0.2)
text("LIBER", (PX, PY - 0.7, 29.5), 1.9, neon_g, PS, depth=0.1)
MO = Matrix.Translation((PX, PY, PZ)) @ Matrix.Rotation(math.radians(90), 4, "X")
cylM("Panou_Oval", 7.4, 1.4, MO, red_flat, PS, segs=48, sx=1.6, caps=red_flat)
cylM("Panou_OvalFata", 6.5, 1.7, MO, sign_board, PS, segs=48, sx=1.6, caps=sign_board)
for side in (-1, 1):
    yy = PY + side * 0.95
    rz = 0 if side < 0 else 180
    text("TRIPLE T", (PX, yy, PZ + 1.6), 3.3, red_flat, PS, rot_z=rz, depth=0.15)
    text("MOTEL", (PX, yy, PZ - 2.6), 2.4, teal_d, PS, rot_z=rz, depth=0.15)
    for k in range(30):
        a = 2 * math.pi * k / 30
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.32 * S)
        c = Vector((PX + 6.95 * 1.6 * math.cos(a), PY + side * 0.75, PZ + 6.95 * math.sin(a)))
        for v in bm.verts:
            v.co += c * S
        finish(bm, "Panou_Bec", [bulb], PS)
# pennant arrow under the oval, pointing at the motel
prism("Panou_Sageata", [(PX - 10.0, PZ - 8.5), (PX + 2.0, PZ - 6.0), (PX + 2.0, PZ - 11.0)], "y", PY - 0.3, PY + 0.3, red_flat, PS)
# ---------------- exterior decor: wires, bunting, antennas, dish, props, rocks, posters
DE = "Decor_Exterior"


def seg(name, p0, p1, r, m, group, segs=6):
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    M = Matrix.Translation((p0 + p1) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    return cylM(name, r, d.length, M, m, group, segs=segs)


def sag_pts(p0, p1, sag, n=14):
    p0, p1 = Vector(p0), Vector(p1)
    return [p0.lerp(p1, i / n) - Vector((0, 0, sag * 4 * (i / n) * (1 - i / n))) for i in range(n + 1)]


def wire(name, p0, p1, sag, group, r=0.08, m=None):
    pts = sag_pts(p0, p1, sag)
    for a, b in zip(pts, pts[1:]):
        seg(name, a, b, r, m or metal_b, group, segs=5)
    return pts


def bunting(name, p0, p1, sag, group, n=18):
    pts = sag_pts(p0, p1, sag, n)
    for a, b in zip(pts, pts[1:]):
        seg(name, a, b, 0.05, metal_b, group, segs=4)
    cols = [yellow, teal, sign_board, red_flat]
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        m = (a + b) / 2
        u = (b - a).normalized() * 0.55
        bm = bmesh.new()
        vs = [bm.verts.new(v * S) for v in (m - u, m + u, m + Vector((0, 0, -1.3)))]
        bm.faces.new(vs)
        finish(bm, name + "_Steag", [cols[i % 4]], group)


# utility pole at the west front corner, wires to the wing roof and to the reception roof
UP = (-150.0, -26.0)
cyl("Stalp_Lemn", UP[0], UP[1], -0.6, 44.0, 0.7, pole_wood, DE, r2=0.55, segs=10)
fbox("Stalp_Traversa", UP[0] - 4.5, UP[0] + 4.5, UP[1] - 0.4, UP[1] + 0.4, 40.0, 40.8, pole_wood, DE, bev=0.1)
for dx in (-4.0, 0.0, 4.0):
    cyl("Stalp_Izolator", UP[0] + dx, UP[1], 40.8, 41.6, 0.25, plastic, DE, segs=8)
cyl("Stalp_Transformator", UP[0] + 1.3, UP[1], 32.0, 36.5, 1.1, metal_b, DE, segs=14)
wire("Fir", (UP[0] - 4.0, UP[1], 41.6), (UP[0] - 4.0, UP[1] - 160, 41.6), 4.0, DE)
wire("Fir", (UP[0] + 4.0, UP[1], 41.6), (UP[0] + 4.0, UP[1] - 160, 41.6), 4.0, DE)
wire("Fir", (UP[0], UP[1], 41.6), (-128.0, 6.0, TOP + 1.8), 3.0, DE)
wire("Fir", (UP[0] + 4.0, UP[1], 41.6), (-LX + 4.0, LY0 + 4.0, LH + 2.4), 6.0, DE)
box("Cutie_Electrica", -127.6, -126.9, 6.0, 9.0, 8.0, 11.5, teal_d, DE)
# bunting: pylon -> canopy -> reception front, and along the canopy
bunting("Ghirlanda", (PX, PY, PZ - 7.5), (CX, CY0, CZ + 1.0), 3.0, DE, n=20)
bunting("Ghirlanda", (-CX, CY0, CZ + 1.0), (-LX - 2.0, LY0 - 2.0, LH), 2.5, DE, n=14)
bunting("Ghirlanda", (CX, CY0, CZ + 1.0), (LX + 2.0, LY0 - 2.0, LH), 2.5, DE, n=14)
# rooftop: antennas + satellite dishes
for ax, ay, az in ((-20.0, 30.0, LH + 2.4), (-100.0, 12.0, TOP + 1.8), (96.0, 14.0, TOP + 1.8)):
    cyl("Antena", ax, ay, az, az + 9.0, 0.12, metal_b, DE, segs=6)
    for k, w in enumerate((3.0, 2.2, 1.4)):
        box("Antena_Bara", ax - w, ax + w, ay - 0.06, ay + 0.06, az + 6.0 + k * 1.2, az + 6.12 + k * 1.2, metal_b, DE)
for dx, dy, dz in ((22.0, 34.0, LH + 2.4), (110.0, 4.0, TOP + 1.8)):
    cyl("Satelit_Picior", dx, dy, dz, dz + 2.5, 0.15, metal_b, DE, segs=6)
    M = Matrix.Translation((dx, dy - 0.6, dz + 3.6)) @ Matrix.Rotation(math.radians(70), 4, "X")
    cylM("Satelit_Disc", 2.0, 0.7, M, metal_b, DE, r2=0.4, segs=20)
# props
def pallet(x, y, z, group):
    for k in range(5):
        box("Palet_Scandura", x, x + 4.0, y + k * 0.85, y + k * 0.85 + 0.6, z + 0.5, z + 0.7, wood_l, group)
    for k in range(3):
        box("Palet_Bloc", x + k * 1.8, x + k * 1.8 + 0.4, y, y + 4.0, z, z + 0.5, wood_l, group)


def barrel(x, y, m, group, h=3.2):
    cyl("Butoi", x, y, -0.6, -0.6 + h, 1.0, m, group, segs=18)
    for z in (0.4, h - 1.6):
        cyl("Butoi_Cerc", x, y, -0.6 + z, -0.6 + z + 0.18, 1.06, metal_b, group, segs=18)


def cone(x, y, group):
    box("Con_Baza", x - 0.7, x + 0.7, y - 0.7, y + 0.7, -0.6, -0.45, orange, group)
    cyl("Con", x, y, -0.45, 1.8, 0.55, orange, group, r2=0.08, segs=12)
    cyl("Con_Banda", x, y, 0.4, 0.8, 0.36, sign_board, group, r2=0.29, segs=12)


def rockp(x, y, r, group):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r * S)
    for v in bm.verts:
        v.co = Vector((v.co.x * 1.4, v.co.y * 1.1, v.co.z * 0.6)) + Vector((x, y, -0.6 + r * 0.2)) * S
    finish(bm, "Piatra", [rock], group)


def bag(x, y, group):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.9 * S)
    for v in bm.verts:
        v.co = Vector((v.co.x, v.co.y * 0.9, v.co.z * 1.1)) + Vector((x, y, 0.2)) * S
    for fc in bm.faces:
        fc.smooth = True
    finish(bm, "Sac", [bagm], group)


# behind the east wing: dumpster, barrels, pallets, bags
EX = WINGS[1][1]
fbox("Tomberon", EX - 30, EX - 21, D + 3.0, D + 8.0, -0.6, 4.4, teal_d, DE, bev=0.15)
rbox("Tomberon_Capac", (9.4, 5.4, 0.3), Matrix.Translation((EX - 25.5, D + 5.6, 4.7)) @ Matrix.Rotation(math.radians(-6), 4, "X"), teal, DE, bev=0.08)
for bx_, by_ in ((EX - 16.0, D + 4.0), (EX - 13.6, D + 5.2), (EX - 15.0, D + 7.2)):
    barrel(bx_, by_, metal_b if by_ < D + 5 else teal_d, DE)
pallet(EX - 40.0, D + 3.0, -0.6, DE)
pallet(EX - 39.6, D + 3.2, 0.1, DE)
for bx_, by_ in ((EX - 19.0, D + 3.0), (EX - 20.4, D + 4.0), (EX - 31.5, D + 3.2)):
    bag(bx_, by_, DE)
# old sofa + barrels at the west end, under the stairs
WX = WINGS[0][0]
soft("Canapea_Veche", WX - 6.5, WX - 2.5, 6.0, 15.0, -0.6, 1.2, leather, DE, r=0.4)
soft("Canapea_VecheSpatar", WX - 6.5, WX - 5.3, 6.0, 15.0, 1.0, 3.6, leather, DE, r=0.4)
for yy in (5.4, 14.6):
    soft("Canapea_VecheBrat", WX - 6.5, WX - 2.5, yy, yy + 1.0, -0.6, 2.2, leather, DE, r=0.35)
barrel(WX - 4.5, 19.0, teal_d, DE)
barrel(WX - 4.0, 21.6, metal_b, DE)
pallet(WX - 7.0, -6.5, -0.6, DE)
# cones around the parking and the canopy
for cx_, cy_ in ((-CX - 4, CY0 - 3), (CX + 5, CY0 - 1), (40.0, -30.0), (-60.0, -24.0), (PX + 4, PY - 3)):
    cone(cx_, cy_, DE)
# plastic chairs + small tables outside some rooms
for rx_ in (WINGS[0][0] + 15 * 1 + 10.5, WINGS[0][0] + 15 * 4 + 10.5, WINGS[1][0] + 15 * 2 + 10.5, WINGS[1][0] + 15 * 5 + 10.5):
    fbox("Scaun_Plastic", rx_, rx_ + 1.8, -4.4, -2.6, 1.5, 1.7, plastic, DE, bev=0.08)
    fbox("Scaun_PlasticSpatar", rx_, rx_ + 1.8, -2.75, -2.55, 1.7, 3.6, plastic, DE, bev=0.08)
    for lx in (rx_ + 0.1, rx_ + 1.5):
        for ly in (-4.3, -2.8):
            box("Scaun_PlasticPicior", lx, lx + 0.2, ly, ly + 0.2, 0.4, 1.5, plastic, DE)
# desert rocks scattered around
import random
rnd = random.Random(3)
for _ in range(46):
    while True:
        x, y = rnd.uniform(-220, 220), rnd.uniform(-130, 90)
        if not (-140 < x < 140 and -112 < y < 50):
            break
    rockp(x, y, rnd.uniform(0.8, 2.6), DE)
# paper posters on the walls
rp = random.Random(5)
for k, (x, y, z, ax) in enumerate(((-LX - 0.05, -14.0, 6.0, "x"), (-LX - 0.05, -12.0, 9.5, "x"), (LX + 0.05, 30.0, 5.5, "x"),
                                   (-24.0, LY0 - 0.05, 6.0, "y"), (24.0, LY0 - 0.05, 7.5, "y"), (27.5, LY0 - 0.05, 5.0, "y"),
                                   (WX - 0.05, 4.0, 5.0, "x"), (EX + 0.05, 14.0, 6.0, "x"), (EX + 0.05, 17.5, 4.5, "x"))):
    w, h = rp.uniform(1.6, 2.4), rp.uniform(2.0, 3.0)
    a = math.radians(rp.uniform(-8, 8))
    if ax == "y":
        M = Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Y")
        rbox("Afis", (w, 0.05, h), M, poster[k % 3], DE)
    else:
        M = Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "X")
        rbox("Afis", (0.05, w, h), M, poster[k % 3], DE)
# ---------------- Tung Tung (the user's model) standing behind the reception desk, facing the guests
TUNG = os.path.join(HERE, "assets", "tung_tung", "source", "tung tung tung sahur.fbx")
TUNG_H, TUNG_POS, TUNG_ROT = 8.0, (-30.0, -1.0, 0.4), 90.0  # height (studs), feet position, turn (deg)
if os.path.exists(TUNG) and not os.environ.get("ROBLOX_EXPORT"):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=TUNG)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    t = meshes[0]
    dec = t.modifiers.new("Simplificare", "DECIMATE")
    dec.ratio = 0.45  # 35.8k -> ~16k triangles (Roblox limit per mesh ~20k)
    bpy.ops.object.modifier_apply(modifier=dec.name)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    vs = [v.co.copy() for v in t.data.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    base = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))
    k = TUNG_H * S / (mx.z - mn.z)
    Rz = Matrix.Rotation(math.radians(TUNG_ROT), 3, "Z")
    for v in t.data.vertices:
        v.co = Rz @ ((v.co - base) * k) + Vector(TUNG_POS) * S
    t.data.update()
    t.select_set(False)
    OBJS.append((t, "TungTung_Receptie"))

# ================================================================ join per group (one object per room etc.)
groups = {}
for o, g in OBJS:
    groups.setdefault(g, []).append(o)
for g, objs in groups.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = g
    objs[0].data.name = g
bpy.ops.object.select_all(action="DESELECT")

# ---- Roblox collision boxes -> src/server/Services/MotelColliders.luau
# Stored relative to the lobby roof slab centre (Blender 0, 13, LH + 1.2), in Roblox axes: x = -bx, y = bz, z = by.
ref = Vector((0.0, (LY0 + LY1) / 2, LH + 1.2))
vals = []
for g, c, sz in COLL:
    vals += [-(c[0] - ref.x), c[2] - ref.z, c[1] - ref.y, sz[0], sz[2], sz[1]]
mod = ["--!strict", "-- GENERATED by blender/motel.py - do not edit by hand.",
       "-- Invisible collision boxes of the Blender motel: cx, cy, cz, sx, sy, sz per box (studs),",
       "-- relative to the centre of the lobby roof slab (Receptie_Acoperis), Roblox axes.",
       "return {"]
for i in range(0, len(vals), 12):
    mod.append("\t" + ", ".join(("%.2f" % v).rstrip("0").rstrip(".") for v in vals[i:i + 12]) + ",")
mod.append("}")
with open(os.path.join(HERE, "..", "src", "server", "Services", "MotelColliders.luau"), "w", encoding="utf-8", newline="\n") as fh:
    fh.write("\n".join(mod) + "\n")
print("COLLIDERS", len(COLL))

tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene.objects if o.type == "MESH"}
big = sorted(tris.items(), key=lambda kv: -kv[1])[:5]
print("OBJECTS", len(tris), "TRIS", sum(tris.values()), "TOP", big)

# ================================================================ export (before preview-only things)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "motel.blend"))
if os.environ.get("ROBLOX_EXPORT"):
    # Roblox gives each MeshPart ONE colour/texture: split every object by material so each gets its own part
    for o in [o for o in scene.objects if o.type == "MESH" and len(o.data.materials) > 1]:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        base = o.name
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.separate(type="MATERIAL")
        bpy.ops.object.mode_set(mode="OBJECT")
        for piece in list(bpy.context.selected_objects):
            used = {p.material_index for p in piece.data.polygons}
            mname = piece.data.materials[used.pop()].name if used else "Gol"
            piece.name = base + "__" + mname
        bpy.ops.object.material_slot_remove_unused()
    bpy.ops.object.select_all(action="DESELECT")
    for o in scene.objects:
        if o.type == "MESH" and len(o.data.materials) == 1 and "__" not in o.name:
            o.name = o.name + "__" + o.data.materials[0].name
    print("SPLIT", sum(1 for o in scene.objects if o.type == "MESH"))
bpy.ops.export_scene.fbx(filepath=os.path.join(HERE, "motel.fbx"), use_selection=False, object_types={"MESH"},
                         apply_unit_scale=True, path_mode="COPY", embed_textures=True)

# ================================================================ preview: ground, parking, lights, Cycles
asphalt = mat("Parcare_Praf", lin((150, 112, 96)), "tex/beton_cald.png", tile=40, rough=0.95, tint=(0.62, 0.55, 0.52))
sand = mat("Desert", lin((236, 164, 114)), "tex/desert.png", tile=260, rough=1.0)
ring = mat("Desert_Rosiatic", lin((226, 128, 92)), "tex/desert.png", tile=60, rough=1.0, tint=(0.95, 0.75, 0.68))
def plane(name, x0, x1, y0, y1, z, m):
    bm = bmesh.new()
    vs = [bm.verts.new(Vector(p) * S) for p in ((x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z))]
    bm.faces.new(vs)
    o = finish(bm, name, [m], "Preview")
    return o
plane("Preview_Nisip", -1500, 1500, -1500, 1500, -0.68, sand)
bm = bmesh.new()
bmesh.ops.create_circle(bm, cap_ends=True, segments=64, radius=230 * S)
for v in bm.verts:
    v.co = Vector((v.co.x * 1.25, v.co.y * 0.75 + (-25) * S, -0.64 * S))
finish(bm, "Preview_Inel", [ring], "Preview")
plane("Preview_Parcare", -150, 150, -100, -8.3, -0.6, asphalt)
for k in range(-14, 15):
    if abs(k) < 3:
        continue
    x = k * 9.0
    box("Preview_Linie", x - 0.2, x + 0.2, -28, -8.4, -0.6, -0.57, sign_board, "Preview")

scene.render.engine = "CYCLES"
try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for dev_type in ("OPTIX", "CUDA"):
        try:
            prefs.compute_device_type = dev_type
            prefs.get_devices()
            if any(d.type == dev_type for d in prefs.devices):
                for d in prefs.devices:
                    d.use = d.type == dev_type
                scene.cycles.device = "GPU"
                print("GPU", dev_type)
                break
        except Exception as e:
            print("no", dev_type, e)
except Exception as e:
    print("GPU setup failed", e)
scene.cycles.samples = 160
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 8
scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
try:
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
except Exception:
    pass

# warm flat backdrop (peach), low warm sun from the front-left - like a stylized diorama
world = bpy.data.worlds.new("Cer")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (*lin((236, 168, 118)), 1)
bg.inputs["Strength"].default_value = 1.1
scene.world = world
SUN_EL, SUN_AZ = math.radians(38), math.radians(215)
sun = bpy.data.objects.new("Soare", bpy.data.lights.new("Soare", "SUN"))
sun.data.energy = 3.2
sun.data.angle = math.radians(6)
sun.data.color = (1.0, 0.88, 0.74)
d = Vector((math.sin(SUN_AZ) * math.cos(SUN_EL), math.cos(SUN_AZ) * math.cos(SUN_EL), math.sin(SUN_EL)))
sun.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
scene.collection.objects.link(sun)
# glass should not block the sun in the preview
for o in scene.objects:
    if "Geam" in o.name or o.name.startswith("Receptie_Usi"):
        o.visible_shadow = False


def point(name, x, y, z, w, col=(1.0, 0.82, 0.6), r=0.3):
    lt = bpy.data.objects.new(name, bpy.data.lights.new(name, "POINT"))
    lt.data.energy = w
    lt.data.color = col
    lt.data.shadow_soft_size = r * S
    lt.location = Vector((x, y, z)) * S
    scene.collection.objects.link(lt)


for wx0, wx1 in WINGS:
    for f in range(2):
        for i in range(WR):
            x0 = wx0 + i * RW
            fl = f * FH + 0.45
            ceil = f * FH + FH - 0.8 if f == 0 else TOP - 1.2
            point("Bec_Tavan", x0 + 7.5, 8.0, ceil - 0.8, 60)
            point("Bec_Veioza", x0 + RW - 1.6, 4.9, fl + 3.9, 14)
            point("Bec_Veioza", x0 + RW - 1.6, 12.9, fl + 3.9, 14)
            point("Bec_Lampadar", x0 + 1.2, 14.6, fl + 6.0, 14)
            point("Bec_Baie", x0 + 4.5, 20.0, ceil - 1.0, 35, col=(1.0, 0.92, 0.82))
            point("Bec_Aplica", x0 + 0.75, -0.7, f * FH + 6.8, 12)
for ty in (2.0, 14.0, 26.0):
    for px in (-22.0, 0.0, 22.0):
        point("Bec_Pendul", px, ty, 16.2, 260, r=1.0)
for lx in (-8.0, 0.0, 8.0):
    for ly in (CY0 + 6, CY0 + 14):
        point("Bec_Copertina", lx, ly, CZ - 1.6, 60)
for k in range(4):
    a = -LX + LW + k * (BW + 1.0)
    point("Bec_Shop", a + BW / 2, BAY_Y0 + 6, 12.0, 160, r=1.5)

cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(cam)
scene.camera = cam


def shot(fname, pos, target, lens=28, hide=(), exposure=0.0, samples=None):
    scene.view_settings.exposure = exposure
    scene.cycles.samples = samples or 160
    cam.location = Vector(pos) * S
    cam.rotation_euler = (Vector(target) * S - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    cam.data.clip_start = 0.05
    cam.data.clip_end = 2000
    for o in scene.objects:
        o.hide_render = any(o.name.startswith(h) for h in hide)
    scene.render.filepath = os.path.join(HERE, fname)
    bpy.ops.render.render(write_still=True)
    print("SHOT", fname)


import sys
only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
rx = WINGS[0][0] + 3 * RW  # room 104
SHOTS = {
    "exterior": lambda: shot("motel_exterior.png", (-95, -125, 24), (8, -8, 14), lens=24),
    "aerian": lambda: shot("motel_aerian.png", (190, -250, 130), (0, -10, 8), lens=28),
    "detaliu": lambda: shot("motel_detaliu.png", (-190, -62, 20), (-128, 6, 9), lens=26),
    "spate": lambda: shot("motel_spate.png", (175, 70, 22), (105, 20, 6), lens=26),
    "tung": lambda: shot("motel_tung.png", (-15, -1, 8.5), (-30, -1, 5.0), lens=26, exposure=0.3),
    "receptie": lambda: shot("motel_receptie.png", (2, -14, 7.5), (-4, 40, 9), lens=15, exposure=0.3),
    "birou": lambda: shot("motel_birou.png", (14, -12, 8), (-30, 2, 5), lens=18, exposure=0.3),
    "lounge": lambda: shot("motel_lounge.png", (-6, 22, 8), (30, 6, 3), lens=17, exposure=0.3),
    "camera": lambda: shot("motel_camera.png", (rx + 4.3, 14.3, 7.0), (rx + 12.0, 4.0, 3.0), lens=15, exposure=0.6),
    "camera2": lambda: shot("motel_camera2.png", (rx + 13.6, 2.0, 7.0), (rx + 2.0, 11.0, 3.5), lens=15, exposure=0.6),
    "baie": lambda: shot("motel_baie.png", (rx + 6.6, 16.8, 7.6), (rx + 1.8, 21.5, 1.5), lens=14, exposure=0.6),
    "sectiune": lambda: shot("motel_sectiune.png", (-70, -170, 190), (-20, 10, 0), lens=24, exposure=0.2,
                             hide=("F2_", "F1_Tavan", "Acoperis", "Stalpi", "Receptie_Acoperis", "Receptie_Grinzi", "Receptie_Lustre",
                                   "Receptie_Copertina", "Receptie_Litere")),
}
for k, fn in SHOTS.items():
    if not only or k in only:
        fn()
print("DONE")
