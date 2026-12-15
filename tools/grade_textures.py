# Graded copies of the owner's ground photos (Texturi/) for the Blender motel grounds.
# Run:  blender --background --python tools/grade_textures.py
# The photo-style textures (roads, asphalt, sand) get more saturation and slightly posterized tones so they
# sit next to the cartoon ones (grass, dirt, wood, tiles). Originals in Texturi/ are never written.
import bpy, os
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "Texturi")
DST = os.path.join(ROOT, "blender", "tex", "grounds")
os.makedirs(DST, exist_ok=True)

# output name: (source file, graded?)
FILES = {
    "sand": ("textura_6.jpeg", True),
    "dirt": ("texture_3.jpeg", False),
    "road2": ("textura_9.jpeg", True),
    "road4": ("textura_1.jpeg", True),
    "asphalt": ("textura_4.jpeg", True),
    "tiles": ("textura_2.jpeg", False),
    "concrete": ("textura_8.jpeg", False),
    "wood": ("textura_7.jpeg", False),
    "grass": ("textura_5.jpeg", False),
}


def grade(px):
    rgb = px[..., :3]
    grey = rgb.mean(axis=-1, keepdims=True)
    rgb = grey + (rgb - grey) * 1.18          # +18% saturation
    rgb = np.round(rgb * 24) / 24 * 0.35 + rgb * 0.65  # light posterize: flatter, painted tones
    rgb = (rgb - 0.5) * 1.06 + 0.5           # a touch more contrast
    px[..., :3] = np.clip(rgb, 0, 1)
    return px


for name, (src, graded) in FILES.items():
    img = bpy.data.images.load(os.path.join(SRC, src))
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    if graded:
        px = grade(px)
    out = bpy.data.images.new(name, w, h)
    out.pixels.foreach_set(px.ravel())
    out.filepath_raw = os.path.join(DST, name + ".png")
    out.file_format = "PNG"
    out.save()
    print("wrote", name, w, h, "graded" if graded else "copy")
