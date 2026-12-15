# Black Market Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A working Black Market: research items once, buy them repeatedly, gated by Settlement level, saved per player.

**Architecture:** Item catalog in `Config.BlackMarket` (shared). A server `BlackMarketService` validates research/buy and saves `Unlocked`/`Inventory` through `DataService`. A client `BlackMarket` window (built with the existing `UI/Kit`) shows state the server sends.

**Tech Stack:** Luau (`--!strict`), Rojo 7.7.1, Roblox Studio.

**Spec:** `docs/superpowers/specs/2026-12-15-black-market-design.md`

## Global Constraints
- All player-facing text in Romanian, matching the existing UI.
- Never trust the client: every purchase is re-checked on the server.
- Red fuse and red decoder are never in the catalog.
- No Luau test runner exists here: each task is verified by a Studio Play test (steps say what to see in Output / on screen).

## Review Focus
- Double-click on Buy/Research: must charge once per click that the server accepts, never twice for one research.
- Player leaves the trailer then clicks Buy: refused with a message, no charge.
- Unknown or tampered item id from the client: ignored, no error.
- Old saves without `Unlocked`, or with `Inventory = {}`: load and work.
- Player can't afford / level too low: button disabled on client and refused on server.

---

### Task 1: Catalog and saved data

**Files:** Modify `src/shared/Config.luau`, `src/server/Services/DataService.luau`

**Interfaces – Produces:**
- `Config.BlackMarket.Categories: { { Id: string, Name: string, Icon: string } }` (order = tab order): `Weapons` Arme 🔫, `Armor` Armură și medicale 🛡️, `Tools` Unelte de hoț 🔧, `Defense` Apărare 🔐, `Vehicles` Vehicule 🚗, `Base` Blueprinturi 🏗️
- `Config.BlackMarket.Items: { { Id, Name, Category, Icon, Level: number, Research: number, Price: number, Text: string } }` — levels per the spec's Settlement table, vehicle prices from the doc.
- `Config.BlackMarket.Reach = 30`, `Config.BlackMarket.LaptopLevel = 4`
- Player data gains `Unlocked: { [string]: boolean }` (default `{}`); `Inventory: { [string]: number }`.
- `DataService.AddItem(player, id: string, count: number)` and `DataService.Unlock(player, id: string)`.

- [ ] Add catalog, constants, default `Unlocked = {}` in `defaultData()`.
- [ ] Verify: Play in Studio, no new errors in Output.

### Task 2: BlackMarketService (server)

**Files:** Create `src/server/Services/BlackMarketService.luau`; modify `Remotes.luau`, `Main.server.luau`, `TravelService`-style prompt on the `BlackMarket` trailer part.

**Interfaces – Consumes:** Task 1. **Produces:** remotes
- `OpenBlackMarket` s→c `(state: State)`; `BlackMarketState` s→c `(state: State)`; `BlackMarketAction` c→s `(action: "research" | "buy", id: string)`; `RequestBlackMarket` c→s `()` (button B).
- `State = { CanTrade: boolean, Unlocked: {[string]: boolean}, Inventory: {[string]: number} }`

- [ ] Trailer prompt "Deschide Black Market" → mark opened time, send state with `CanTrade = true`.
- [ ] `RequestBlackMarket`: `CanTrade` = level ≥ 4 and Location == "Settlement" (laptop), else false.
- [ ] Action: validate id exists, level, money via `DataService.Spend`, research-before-buy, trade allowed (trailer window + distance, or laptop rule). Notify kinds `success`/`error`. Send new state.
- [ ] Verify: Play, hold E at trailer, Output has no errors.

### Task 3: Black Market window (client)

**Files:** Create `src/client/UI/BlackMarket.luau`; modify `src/client/Main.client.luau` (button B gets `OnClick = BlackMarket.Toggle`).

**Interfaces – Consumes:** Task 2 remotes, `Kit.window`, `Kit.button`, `Kit.setEnabled`, `Theme`.
- Window 900×540, red accent. Left: category tabs. Right: scrolling grid of cards (icon, name, text, "Ai: N", level badge, one action button). Header shows money.
- Card states: level too low → 🔒 "Necesită Settlement nivel X" (disabled); not researched → "Cercetează $X"; researched → "Cumpără $Y". Red price text when unaffordable. When `CanTrade` is false the button reads "Mergi la remorca din Triple T Motel" (or the laptop hint).

- [ ] Build window, refresh on state events and Money/SettlementLevel changes.
- [ ] Verify: Play → open at trailer, research then buy Bandaj, see money drop and "Ai: 1".

### Task 4: Review and commit
- [ ] Re-read all changed files against Review Focus; fix.
- [ ] Commit on `muiuirl`.
