# Loot catalog V3 source

One hand-written row per item. `SS001`-`SS495` are the V2 codes, `SS496`+ are new in V3.

`code|name|role|links|size|stack|value|description|art`

- `~` in a name stands for the English form of the item's V2 Brainrot name (see `twists.json`), which also picks its emblem.
- `role`: collectible, valuable, material, consumable, snack, weapon, ammo, gear, tool, key, kit, module, part, vehicle, deed, permit, gadget, cargo, output, badge, record.
- `links`: `set:` collection, `salv:` workbench yield, `mat:` material unit, `buy:research/price@level`, plus the mechanic the item feeds.
- empty `size` keeps the V2 footprint, empty `stack` uses the default of the role, `value` is the base value in game dollars.
- new rows (`new-*.txt`) add the group and the rarity after the code: `code|group|rarity|name|role|...`.
- `art`: shape, then `;`-separated options for `../icons.cjs`.

Run `node tools/catalog/build.cjs` after every change.
