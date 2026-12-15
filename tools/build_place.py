"""Build SkibidiSprings.rbxlx from src/ without Rojo.
Maps: src/shared -> ReplicatedStorage.Shared, src/server -> ServerScriptService.Server,
src/client -> StarterPlayer.StarterPlayerScripts.Client.
*.server.luau -> Script, *.client.luau -> LocalScript, *.luau -> ModuleScript, folders -> Folder.
"""
import pathlib, itertools
from xml.sax.saxutils import escape

root = pathlib.Path(__file__).resolve().parent.parent
ref = itertools.count(1)

def item(cls, name, children="", extra=""):
    return (f'<Item class="{cls}" referent="RBX{next(ref)}"><Properties>'
            f'<string name="Name">{escape(name)}</string>{extra}</Properties>{children}</Item>')

def source(text):
    assert "]]>" not in text
    return f'<ProtectedString name="Source"><![CDATA[{text}]]></ProtectedString>'

def tree(folder: pathlib.Path, name: str):
    kids = []
    for p in sorted(folder.iterdir()):
        if p.is_dir():
            kids.append(tree(p, p.name))
        elif p.suffix == ".luau":
            text = p.read_text(encoding="utf-8")
            stem = p.name[:-5]
            if stem.endswith(".server"):
                kids.append(item("Script", stem[:-7], extra=source(text)))
            elif stem.endswith(".client"):
                kids.append(item("LocalScript", stem[:-7], extra=source(text)))
            else:
                kids.append(item("ModuleScript", stem, extra=source(text)))
    return item("Folder", name, "".join(kids))

spawn = item("SpawnLocation", "SpawnLocation", extra=(
    '<bool name="Anchored">true</bool>'
    '<CoordinateFrame name="CFrame"><X>0</X><Y>300.5</Y><Z>0</Z>'
    '<R00>1</R00><R01>0</R01><R02>0</R02><R10>0</R10><R11>1</R11><R12>0</R12>'
    '<R20>0</R20><R21>0</R21><R22>1</R22></CoordinateFrame>'
    '<Vector3 name="size"><X>8</X><Y>1</Y><Z>8</Z></Vector3>'
    '<float name="Transparency">1</float><bool name="CanCollide">false</bool>'))

import re
tex = dict(re.findall(r"(\w+)\s*=\s*id\((\d+)\)", (root / "src/shared/Textures.luau").read_text(encoding="utf-8")))
# name, base material (enum name, value), texture key, studs per tile
MATS = [("SS_Asphalt", "Asphalt", 1376, "owner_asphalt", 20), ("SS_Sidewalk", "Pavement", 836, "owner_tiles", 12),
        ("SS_Concrete", "Concrete", 816, "owner_concrete", 16), ("SS_Stucco", "Plaster", 2310, "stucco_beige", 14),
        ("SS_Brick", "Brick", 848, "brick", 12), ("SS_Grass", "Grass", 1280, "owner_grass", 24),
        ("SS_Sand", "Sand", 1296, "owner_sand", 32), ("SS_Corrugated", "CorrodedMetal", 1040, "corrugated_metal", 10),
        ("SS_TreeBark", "Wood", 512, "tree_bark", 6), ("SS_PalmBark", "Sandstone", 912, "palm_bark", 4),
        ("SS_Planks", "WoodPlanks", 528, "owner_wood", 10), ("SS_DiamondPlate", "DiamondPlate", 1056, "diamond_plate", 6),
        ("SS_Leaves", "LeafyGrass", 1284, "leaves", 8), ("SS_Cobblestone", "Cobblestone", 880, "cobblestone", 14),
        ("SS_Dirt", "Ground", 1360, "owner_dirt", 24)]
variants = "".join(item("MaterialVariant", n, extra=(
    f'<token name="BaseMaterial">{v}</token>'
    f'<Content name="ColorMap"><url>rbxassetid://{tex[k]}</url></Content>'
    f'<float name="StudsPerTile">{t}</float>')) for n, b, v, k, t in MATS)
overrides = "".join(f'<string name="{b}Name">{n}</string>' for n, b, v, k, t in MATS)
material_service = item("MaterialService", "MaterialService", variants, overrides)

# Models exported from Studio (assets/*.rbxmx, e.g. the Blender motel) go into ServerStorage
storage, shared = [], []
for p in sorted((root / "assets").glob("*.rbxmx")):
    doc = p.read_text(encoding="utf-8")
    body = doc[doc.index("<Item"):]
    cut = body.rfind("<SharedStrings>")
    if cut >= 0:
        shared.append(body[cut + len("<SharedStrings>"):body.rindex("</SharedStrings>")])
        body = body[:cut]
    storage.append(body[:body.rindex("</Item>") + len("</Item>")])

xml = ('<roblox version="4">'
       + material_service
       + item("Workspace", "Workspace", spawn)
       + item("ReplicatedStorage", "ReplicatedStorage", tree(root / "src/shared", "Shared"))
       + item("ServerScriptService", "ServerScriptService", tree(root / "src/server", "Server"))
       + item("StarterPlayer", "StarterPlayer",
              item("StarterPlayerScripts", "StarterPlayerScripts", tree(root / "src/client", "Client")))
       + item("ServerStorage", "ServerStorage", "".join(storage))
       + ("<SharedStrings>" + "".join(shared) + "</SharedStrings>" if shared else "")
       + '</roblox>')
out = root / "SkibidiSprings.rbxlx"
out.write_text(xml, encoding="utf-8")
print("wrote", out, len(xml), "bytes")
