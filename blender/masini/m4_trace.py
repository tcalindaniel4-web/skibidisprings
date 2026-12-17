"""Trace the owner's M4 side reference into numbers (metres, car frame).

Run:  blender --background --python blender/masini/m4_trace.py
Out:  blender/masini/m4_profile.json, preview/m4_trace_side.png

Car frame: X forward (+X = nose), Z up, ground at Z = 0, X = 0 halfway between the axles.
The side picture shows the car's left side with the nose pointing left.
Wheel centres and the hand-read lines (window, belt, lights, kit) were measured on enlarged,
gridded crops of the picture; the roof/bonnet/boot top line and the lower body line are traced
from the picture's pixels.
"""
import bpy, json, os
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
REF = os.path.join(ROOT, "blender", "masini", "ref", "m4_side.jpg")
OUT_JSON = os.path.join(ROOT, "blender", "masini", "m4_profile.json")
OUT_PNG = os.path.join(ROOT, "preview", "m4_trace_side.png")

WHEELBASE = 2.857
# Wheel centres and tyre radius in picture pixels (measured on 3x gridded crops).
FRONT_WHEEL_PX = (388.7, 501.0)
REAR_WHEEL_PX = (990.3, 496.5)
TYRE_R_PX = 69.0
GROUND_PX = 569.5

S = WHEELBASE / (REAR_WHEEL_PX[0] - FRONT_WHEEL_PX[0])  # metres per pixel
MID_X_PX = (FRONT_WHEEL_PX[0] + REAR_WHEEL_PX[0]) / 2


def to_m(px, py):
	return [round((MID_X_PX - px) * S, 4), round((GROUND_PX - py) * S, 4)]


# Lines read by hand from the gridded crops, picture pixels, front to back.
HAND = {
	# side window opening (glass + black frame), clockwise from the mirror corner
	"window": [(590, 372), (560, 365), (640, 300), (700, 293), (800, 293), (880, 300), (930, 318), (965, 345),
	           (900, 352), (800, 360), (700, 366), (600, 372)],
	"windscreen_base": (500, 352),     # where the windscreen meets the bonnet
	"roof_front": (645, 284),          # top of the windscreen
	"roof_rear": (925, 300),           # where the roof meets the rear window
	"deck_front": (1062, 340),         # rear window meets the boot lid
	"belt": [(500, 372), (600, 372), (800, 362), (965, 348), (1060, 342)],
	"shoulder": [(240, 400), (400, 382), (600, 378), (800, 372), (1000, 372), (1165, 375)],
	"b_pillar_x": 800,
	"mirror": [(577, 350), (617, 366)],
	"headlight": [(220, 420), (312, 447)],
	"taillight": [(1090, 378), (1166, 408)],
	"splitter": [(186, 520), (305, 545)],
	"front_face_x": 204,
	"rear_face_x": 1168,
	"diffuser": [(1075, 498), (1190, 528)],
	"skirt": [(470, 530), (905, 552)],
	"wing": [(1055, 284), (1190, 342)],
	"arch_r_px": 82,                   # arch opening radius around the wheel centre
	"fender_vent": [(476, 410), (515, 450)],
}


def load(path):
	img = bpy.data.images.load(path)
	w, h = img.size
	px = np.array(img.pixels[:], np.float32).reshape(h, w, 4)[::-1, :, :3]
	return px, w, h


def trace():
	px, w, h = load(REF)
	bg = px[5:40, 5:40].reshape(-1, 3).mean(0)
	solid = np.abs(px - bg).sum(-1) > 0.12
	lighter = px.mean(-1) > bg.mean() + 0.07
	mx, mn = px.max(-1), px.min(-1)
	sat = (mx - mn) / np.maximum(mx, 1e-4)
	purple = (sat > 0.3) & (px[..., 2] > px[..., 1] + 0.1) & (px[..., 0] > px[..., 1] + 0.05) & (mx > 0.2)

	front_px, rear_px = HAND["front_face_x"], HAND["rear_face_x"]
	wing_from = HAND["wing"][0][0] - 5
	top, bottom = [], []
	for x in range(front_px + 2, rear_px - 1, 4):
		col = np.nonzero(solid[200:600, x])[0] + 200
		if x >= wing_from:  # under the wing: the body is the purple boot
			pc = np.nonzero(purple[300:600, x])[0] + 300
			t = pc.min() if len(pc) else col.min()
		else:
			t = col.min()
		top.append(to_m(x, t))
		# lower body edge: skip columns covered by a tyre
		in_wheel = any(abs(x - c[0]) < TYRE_R_PX + 4 for c in (FRONT_WHEEL_PX, REAR_WHEEL_PX))
		if not in_wheel:
			# the ground shadow is darker than the background; the car's lowest parts are lighter
			low = np.nonzero(lighter[200:int(GROUND_PX), x])[0] + 200
			bottom.append(to_m(x, low.max()))
	return px, w, h, top, bottom


def overlay(px, w, h, prof):
	img = px.copy()

	def dot(xm, zm, colr):
		x = int(round(MID_X_PX - xm / S)); y = int(round(GROUND_PX - zm / S))
		if 1 <= x < w - 1 and 1 <= y < h - 1:
			img[y - 1:y + 2, x - 1:x + 2] = colr

	for p in prof["top"]:
		dot(*p, (0, 1, 0))
	for p in prof["bottom"]:
		dot(*p, (0, 1, 1))
	for (cx, cz, r) in prof["wheels"]:
		for a in np.linspace(0, 2 * np.pi, 160):
			dot(cx + r * np.cos(a), cz + r * np.sin(a), (1, 1, 0))
	for p in prof["window"]:
		dot(*p, (1, 0.3, 0.3))
	for p in prof["belt"] + prof["shoulder"]:
		dot(*p, (1, 1, 1))
	out = bpy.data.images.new("trace", w, h)
	rgba = np.concatenate([img, np.ones((h, w, 1), np.float32)], -1)[::-1]
	out.pixels[:] = rgba.ravel()
	out.filepath_raw = OUT_PNG
	out.file_format = "PNG"
	out.save()


def main():
	px, w, h, top, bottom = trace()
	r = TYRE_R_PX * S
	fw, rw = to_m(*FRONT_WHEEL_PX), to_m(*REAR_WHEEL_PX)
	prof = {
		"scale_m_per_px": S,
		"top": top, "bottom": bottom,
		"wheels": [[fw[0], fw[1], round(r, 4)], [rw[0], rw[1], round(r, 4)]],
		"front_x": to_m(HAND["splitter"][0][0], 0)[0],
		"front_face_x": to_m(HAND["front_face_x"], 0)[0],
		"rear_x": to_m(HAND["diffuser"][1][0], 0)[0],
		"rear_face_x": to_m(HAND["rear_face_x"], 0)[0],
		"arch_r": round(HAND["arch_r_px"] * S, 4),
		"b_pillar_x": to_m(HAND["b_pillar_x"], 0)[0],
	}
	for k in ("window", "belt", "shoulder"):
		prof[k] = [to_m(*p) for p in HAND[k]]
	for k in ("windscreen_base", "roof_front", "roof_rear", "deck_front"):
		prof[k] = to_m(*HAND[k])
	for k in ("mirror", "headlight", "taillight", "splitter", "diffuser", "skirt", "wing", "fender_vent"):
		a, b = to_m(*HAND[k][0]), to_m(*HAND[k][1])
		prof[k] = [[max(a[0], b[0]), max(a[1], b[1])], [min(a[0], b[0]), min(a[1], b[1])]]  # [front/top, rear/bottom]
	length = prof["front_x"] - prof["rear_x"]
	height = max(p[1] for p in top)
	print(f"TRACE wheelbase {WHEELBASE:.3f} length {length:.3f} height {height:.3f} tyre_d {2 * r:.3f}"
	      f" front_wheel {fw} rear_wheel {rw} m/px {S:.5f}")
	with open(OUT_JSON, "w") as f:
		json.dump(prof, f, indent=1)
	overlay(px, w, h, prof)
	print("TRACE wrote", OUT_JSON, OUT_PNG)


main()
