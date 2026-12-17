# Skibidi Springs

- Read README.md. Run git status -sb and git fetch origin before starting. Preserve other people's edits. Create a separate feature or fix branch from origin/main for new work.
- Use Git for src and mapped assets. Use Studio for Maps, Terrain, Lighting and Inputs. Never replace the shared place with a build or an old .rbxlx file.
- Test in a local copy with PlaceId 0. Keep Studio and live saves separate. Run node tools/check.cjs and a Rojo build, then test affected gameplay in Studio. Report skipped checks.
- Push a topic branch and use a pull request with one teammate review. Never force-push shared branches. Do not edit the same binary asset concurrently.
- Only the designated integrator syncs the approved main commit to Team Create using tools/team-sync.ps1 after a backup and inspection of the changes. Publishing requires a separate explicit request.
