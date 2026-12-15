# Bridge kit: one 50-stud bridge segment, shared by pod.py (the Roblox export) and the island previews.
# exec()'d inside a host script that already defines mat, obox, cyl, tube, LIGHTS, asph, line_w and line_y.
# The game (MapBuilders.bridge) repeats the exported segment along every bridge, stretching it to fit the length.
#
# Segment frame: deck road top at y = 0, along = local z (length L), across = local x (road 26 + kerbs + balustrade).
# In the game the deck top sits 0.1 above the link roads' level and only ~1.8 studs above the sea, so what shows
# above water is the deck edge, the glowing waterline strip, the balustrade and the lamps; piers and girders are seen
# through the water.
POD_SEG = 50.0
POD_LAMP = (11.0, 12.6)                  # lamp light offset: across, height (both sides, mid-segment)

if "POD_M" not in globals():
    POD_M = {
        "deck": mat("PodBeton", (218, 213, 205), rough=0.8),
        "walk": mat("PodTrotuar", (190, 184, 180), rough=0.75),
        "rail": mat("PodBalustrada", (248, 246, 240), rough=0.4),
        "steel": mat("PodOtel", (48, 62, 88), rough=0.35, metal=0.6),
        "lamp": mat("PodLampa", (255, 236, 200), emit=8),
        "glow": mat("PodNeon", (60, 220, 255), emit=10),
    }


def pod_segment(cu, cw, heading, L=POD_SEG, y=0.0, variant="all", prefix="Pod"):
    """One bridge segment centred at (cu, cw), running along `heading` (radians in the u-w plane).
    variant: "bulevard" (double yellow), "linie" (dashed centre line) or "all" (both, for the export)."""
    M = POD_M
    ca, sa = math.cos(heading), math.sin(heading)
    xu, xw = -sa, ca                     # across
    yaw_x = -math.atan2(xw, xu)          # obox yaw that turns local x onto "across"
    h = L / 2

    def P(x, z):
        return (cu + x * xu + z * ca, cw + x * xw + z * sa)

    def blk(group, m, x, yy, z, sx, sy, sz):
        pu, pw = P(x, z)
        obox(prefix + group, m, (pu, y + yy, pw), (sx, sy, sz), yaw=yaw_x, coll=False)

    # deck: asphalt on a concrete slab, raised kerb-walkways, deck-edge beams with a glowing waterline strip
    blk("_Punte", asph, 0, -0.35, 0, 26.0, 0.7, L)
    blk("_Punte", M["deck"], 0, -1.95, 0, 30.4, 2.5, L)
    for s in (-1, 1):
        blk("_Trotuar", M["walk"], s * 13.5, -0.2, 0, 1.0, 1.4, L)          # kerb top +0.5
        blk("_Fatada", M["deck"], s * 15.0, -0.9, 0, 1.0, 3.6, L)          # edge beam -2.7 .. +0.9
        blk("_Fatada", M["steel"], s * 15.55, 0.75, 0, 0.12, 0.3, L)       # dark drip line under the coping
        blk("_Neon", M["glow"], s * 15.58, -1.15, 0, 0.12, 0.35, L)        # waterline glow
        # balustrade: plinth, posts every ~2.5 studs, steel mid rail, white handrail
        blk("_Balustrada", M["rail"], s * 14.5, 0.75, 0, 1.0, 0.5, L)
        n = max(2, int(round(L / 2.5)))
        for k in range(n):
            blk("_Balustrada", M["rail"], s * 14.5, 2.0, -h + (k + 0.5) * L / n, 0.45, 2.0, 0.45)
        blk("_Balustrada", M["steel"], s * 14.5, 2.0, 0, 0.18, 0.18, L)
        blk("_Balustrada", M["rail"], s * 14.5, 3.2, 0, 0.9, 0.4, L)
        # a stone pier post where two segments meet (each segment carries half of it) with a glowing cap
        for e in (-1, 1):
            blk("_Stalpi", M["deck"], s * 14.6, 2.2, e * (h - 0.45), 1.7, 4.4, 0.9)
            blk("_Stalpi", M["steel"], s * 14.6, 4.55, e * (h - 0.45), 1.9, 0.3, 0.9)
            blk("_Stalpi", M["lamp"], s * 14.6, 4.9, e * (h - 0.35), 0.9, 0.4, 0.7)
            blk("_Fatada", M["steel"], s * 15.52, -0.9, e * (h - 0.1), 0.06, 3.4, 0.2)   # expansion joint on the edge beam
    for e in (-1, 1):                    # steel expansion joint across the road at both ends
        blk("_Marcaj", M["steel"], 0, 0.015, e * (h - 0.15), 26.0, 0.03, 0.3)
        # lamp post over the pier: steel pole, curved arm over the lane, glowing head
        pu, pw = P(s * 14.5, 0)
        cyl(prefix + "_Felinare", M["steel"], pu, pw, y + 1.0, y + 1.8, 0.7, 0.55, segs=10)
        cyl(prefix + "_Felinare", M["steel"], pu, pw, y + 1.8, y + 13.0, 0.3, 0.24, segs=8)
        arm = [P(s * 14.5, 0), P(s * 13.6, 0), P(s * 12.4, 0), P(s * 11.2, 0)]
        tube(prefix + "_Felinare", M["steel"], [(a[0], y + yy, a[1]) for a, yy in zip(arm, (12.6, 13.4, 13.6, 13.4))], 0.16, 6)
        blk("_Felinare", M["steel"], s * 11.0, 13.25, 0, 2.4, 0.4, 1.1)
        blk("_Felinare", M["lamp"], s * 11.0, 12.98, 0, 2.0, 0.15, 0.8)
        lu, lw = P(s * POD_LAMP[0], 0)
        LIGHTS.append((lu, y + POD_LAMP[1], lw, 255, 232, 190, 36, "pod"))
    # road markings: edge lines always, centre line per variant
    for s in (-1, 1):
        blk("_Marcaj", line_w, s * 12.1, 0.03, 0, 0.4, 0.06, L)
    if variant in ("all", "bulevard"):
        for off in (-0.7, 0.7):
            blk("Bulevard_Marcaj", line_y, off, 0.035, 0, 0.45, 0.07, L)
    if variant in ("all", "linie"):
        for k in range(4):
            blk("Linie_Marcaj", line_w, 0, 0.035, -h + (k + 0.5) * L / 4, 0.5, 0.07, 6.0)
    # under the deck: two steel box girders, cross beams, a pier of two round columns on a cap beam
    for s in (-1, 1):
        blk("_Grinda", M["steel"], s * 8.0, -4.4, 0, 2.2, 2.6, L)
    for k in range(5):
        blk("_Grinda", M["steel"], 0, -3.7, -h + (k + 0.5) * L / 5, 18.0, 1.0, 0.8)
    blk("_Pila", M["deck"], 0, -6.4, 0, 24.0, 1.6, 4.0)
    for s in (-1, 1):
        pu, pw = P(s * 8.0, 0)
        cyl(prefix + "_Pila", M["deck"], pu, pw, y - 40.0, y - 7.2, 2.0, segs=16)
