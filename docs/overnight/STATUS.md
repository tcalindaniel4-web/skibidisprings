# Overnight status

| | |
|---|---|
| Worktree | `ssr-overnight` (next to `ssr`) |
| Branch | `feature/economy-v3`, local only, never pushed |
| Baseline | `7ca1f76` (`test/unire-masini-adrian`): newest local systems (loot V2, inventory, lobby, movement, AK, cars); its merge-base with `origin/main` is `origin/main` itself |
| Test place | built with Rojo into the scratch folder, PlaceId 0, Studio data store name, no publishing |
| Next runnable task | registry and generator (`node tools/catalog/build.cjs`), then the shop path |

## Done
- Map v37 interiors and residential robbery: 89/89 checks with two local clients (`blender/overhaul37/STATUS.md`).
- Catalog V3 source rows: 495/495 originals rewritten, 155 new items written (`tools/catalog/v3`).
