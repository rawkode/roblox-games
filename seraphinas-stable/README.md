# Seraphina's Stable

A cozy Roblox horse-care, riding, adoption, and stable customization game built with Luau and [Rojo](https://rojo.space/).

## Project Structure

```text
seraphinas-stable/
├── default.project.json   # Rojo 7 manifest
├── rokit.toml             # Toolchain versions (Rojo, Lune, StyLua, Selene)
├── stylua.toml            # Luau formatting rules
├── selene.toml            # Luau lint rules (std = "roblox")
├── src/
│   ├── shared/            # Pure Luau types, config, catalog, care/economy logic, remotes
│   ├── server/            # Authoritative server services, world generation, DataStore persistence
│   └── client/            # Riding controller, camera, VFX/audio, cozy HUD & shop UIs
└── tests/
    └── run.luau           # Headless Lune unit tests for shared logic
```

## Prerequisites

Install the toolchain with [Rokit](https://github.com/rojo-rbx/rokit) (recommended):

```bash
cd seraphinas-stable
rokit install
```

Or install `rojo`, `lune`, `stylua`, and `selene` directly from their GitHub releases (matching the versions in `rokit.toml`).

You will also need **Roblox Studio** and the **Rojo Studio plugin** (matching Rojo 7.x).

## Quickstart (Roblox Studio)

### Option A: Build a `.rbxl` place file

```bash
cd seraphinas-stable
rojo build -o SeraphinasStable.rbxl
```

Open `SeraphinasStable.rbxl` in Roblox Studio. (`.rbxl` files are ignored by git.)

### Option B: Live-sync with `rojo serve`

```bash
cd seraphinas-stable
rojo serve
```

In Roblox Studio, open an empty Baseplate place, open the **Rojo** plugin, and click **Connect** (`localhost:34872`). Any edits under `src/` will sync straight into Studio.

### Enable Studio API Services (for DataStore testing)

To test saving/loading player progress (`SeraphinasStable_v1`) inside Roblox Studio:

1. Publish the place to Roblox (can be Private) via **File → Publish to Roblox**.
2. Open **Home → Game Settings → Security**.
3. Toggle **Enable Studio Access to API Services** **On** and click **Save**.

> Note: Without API Services enabled (or in an unpublished local file), the server gracefully falls back to in-memory session data so you can still playtest every mechanic.

## Development Commands

Run from `seraphinas-stable/`:

```bash
# Run shared logic unit tests with Lune
lune run tests/run.luau

# Build the place file to verify Rojo manifest and source layout
rojo build -o SeraphinasStable.rbxl

# Check formatting / format code
stylua --check src tests
stylua src tests

# Lint with Selene
selene src tests
```

## Playtest Checklist

- [ ] **First Join & Starter Horse**: Joining for the first time assigns one of the 6 stable plots and prompts you to claim a starter horse (Clover, Maple, or Sunny).
- [ ] **Stable & Stalls**: Confirm your horse spawns in its stall, moving it between stall and paddock works, and unlocking extra stalls (3–6) deducts coins and opens the stall.
- [ ] **Care Loop**: Test **Feed**, **Brush**, **Water**, **Hooves** (speed buff), and **Pet**. Verify cooldowns, visual/audio care effects, stat bars updating, and Bond XP / level progression.
- [ ] **Riding & Gaits**: Mount and dismount your horse, cycle through **Walk**, **Trot**, and **Gallop**, jump hurdles in the Arena for coin/bond rewards, and test the **Whistle** and **Teleport Home** actions.
- [ ] **Trail Coins**: Ride around the meadow trail to collect coins and verify they respawn after the cooldown.
- [ ] **Adoption Barn**: Visit the Adoption Barn (`-55, 0, -55`), browse realistic and magical breeds (including **Unicorn**, **Pegasus** glide, and **Starlight Alicorn**), customize coat/marking/mane, name the horse, and adopt it.
- [ ] **Tack Shop**: Visit the Tack Shop (`55, 0, -55`), purchase treats (Apple, Carrot, Golden Sugar), unlock tack colors and accessories (mane bows, flower crown, starlight ribbon, saddlebags), and equip them on your active horse.
- [ ] **Persistence**: With Studio API Services enabled, leave and rejoin a playtest session and verify coins, horses, stalls, treats, tack, and stats are restored.
- [ ] **Multiplayer Smoke Test**: Run **Test → Local Server (2 Players)** in Studio and verify each player receives their own plot, horses render/replicate smoothly, and care/shop actions stay isolated per player.
