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

### Option 1: NixOS / Nix Flake (from repo root)

```bash
cd ..
nix develop        # shell with rojo, lune, stylua, selene, luau, luau-lsp (+ vinegar on x86_64-linux)
nix run .#play     # builds seraphinas-stable.rbxl and opens it in Roblox Studio via Vinegar
nix run .#serve    # live-syncs src/ into Roblox Studio via the Rojo plugin
nix run .#check    # runs stylua --check, selene, lune tests, and rojo build
nix build          # builds result/seraphinas-stable.rbxl
```

See the root [`README.md`](../README.md#nixos--nix-flake-quickstart) for NixOS graphics and Sober notes.

### Option 2: Rokit (Windows / macOS / Linux)

Install the toolchain with [Rokit](https://github.com/rojo-rbx/rokit):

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

### Enable Mesh APIs (for sculpted horses)

The horses are sculpted at server start with Roblox's `EditableMesh` API, which published experiences
must opt in to:

1. Open **Experience Settings > Security** in Studio (or **Configure > Settings** on the Creator
   Dashboard).
2. Turn on **Allow Mesh / Image APIs**, save, and restart the servers.

Without it the game still works, but horses are built from simple blocks and the server log shows a
`[SculptKit]` warning. Shapes live in `src/shared/HorseMeshLibrary.luau`, and
`src/server/HorseSculpt.luau` assembles them.

### Configure Max Players

Set **Maximum Visitor Count (Max Players) = 6** in Roblox Game Settings (`Configure Place → Access`) to match the 6 personal stable plots (`Config.PLOT_COUNT = 6`). If a 7th player ever joins a live server, `init.server.luau` safely releases their lock without saving and asks them to rejoin a fresh meadow.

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
- [ ] **Yucky Stall Muck-Out**: Feed a horse or wait for its stall to get stinky, inspect the lumpy brown pile with rising green stink clouds, buzzing flies, and `"Ew! Stinky Stall!"` sign, hold the `MuckPrompt` to scoop it out with soggy splat audio/FX and an `"Ew! Yuck!"` popup, and confirm the `+25 Horseshoes` reward plus Cleanliness/Happiness/Bond boost.
- [ ] **Riding & Gaits**: Mount and dismount your horse, cycle through **Walk**, **Trot**, and **Gallop**, jump hurdles in the Arena for coin/bond rewards, and test the **Whistle** and **Teleport Home** actions.
- [ ] **Leading & Return to Stall**: Walk near your horse and press **`L`** (or click **Lead**) to attach a visible lead rope; verify your horse walks/trots smoothly behind you and stays with you on **Home**. Use **Release** (or mount your horse) to drop the rope, and verify **To Stall** works from the Care Bar, the Leading bar, the Riding HUD (auto-dismounting cleanly), and the Stable UI.
- [ ] **Riding School Memory Circuit**: Open the **Riding School** panel (via the `School` button while riding or the `RidingSchoolBoard` outside the Arena South Gate), pick a lesson tier, watch the glowing golden orb guide you through the 8 dressage letters (`A–K–E–H–C–M–B–F`), ride the pattern from memory, test the one-time **Peek** button and mistake hearts, and confirm Horseshoe + Perfect Memory Bonus + Bond XP rewards.
- [ ] **Trail Coins**: Ride around the meadow trail to collect coins and verify they respawn after the cooldown.
- [ ] **Adoption Barn**: Visit the Adoption Barn (`-55, 0, -55`), browse realistic and magical breeds (including **Unicorn**, **Pegasus** glide, and **Starlight Alicorn**), customize coat/marking/mane, name the horse, and adopt it.
- [ ] **Tack Shop**: Visit the Tack Shop (`55, 0, -55`), purchase treats (Apple, Carrot, Golden Sugar), unlock tack colors and accessories (mane bows, flower crown, starlight ribbon, saddlebags), and equip them on your active horse.
- [ ] **Persistence**: With Studio API Services enabled, leave and rejoin a playtest session and verify coins, horses, stalls, treats, tack, and stats are restored.
- [ ] **Multiplayer Smoke Test**: Run **Test → Local Server (2 Players)** in Studio and verify each player receives their own plot, horses render/replicate smoothly, and care/shop actions stay isolated per player.

## Production Hardening Safeguards

- **`ClientReady` Handshake**: Clients fire `ClientReady` only after all controllers and UI listeners connect (with automatic retry), eliminating missed initial `StateSync` races.
- **`UpdateAsync` Session Locking & Dirty Tracking**: `SessionDataLogic` + `DataService` wrap saves in a lock envelope (`SESSION_LOCK_TTL = 300s`), block overwrites during transient DataStore outages or active locks on other servers, skip clean autosaves, respect `UpdateAsync` request budgets, and safely release locks on mid-load disconnects.
- **Live Text Moderation Compliance**: `HorseService.FilterHorseName` strictly falls back to the safe default horse name on live server filtering errors (raw sanitized fallback is Studio-only).
- **Rate Limiting & Anti-Exploit Checks**: `RateLimiter` protects gameplay and `TextService` remotes from spam; `HurdleCleared` checks valid hurdle IDs, proximity, global spacing, and movement/jump state; `TrailCoins` are tracked per-player with distance validation against `firetouchinterest` exploits.
- **Physics & Hurdle Clearance**: All 11 breeds' `JumpPower` values (`44–60`) clear the `2.84`-stud arena hurdles under Roblox gravity (`196.2 studs/s²`), thin floor overlays are non-colliding, and stall half-doors swing wide open so horses ride straight out.
- **Headless Verification & CI**: `lune run tests/run.luau` executes pure-Luau unit tests plus a full headless E2E gameplay simulation, and `.github/workflows/ci.yml` runs `stylua`, `selene`, `lune`, and `rojo build` on every push and PR.

## Monetization (Developer Products) & Owner Perks

Stall upgrades remain fully earnable with free **Horseshoes** (`250 / 500 / 850 / 1,300`), and players can also open the **Stable Shop** (`Shop` button, `+` on the Horseshoe pill, or the `Instant` buttons in Stable/Tack Shop) for optional instant Robux upgrades:

| Product Key | Name | Reward | Suggested R$ |
| :--- | :--- | :--- | ---: |
| `unlock_next_stall` | Instant Next Stall | Unlock the next stall immediately (`+500` Horseshoe fallback if maxed) | 49 |
| `unlock_all_stalls` | Unlock All 6 Stalls | Open all 6 stalls immediately (`+2,000` Horseshoe fallback if maxed) | 199 |
| `coins_small` | Horseshoe Pouch (+500) | `+500` Horseshoes | 49 |
| `coins_medium` | Meadow Coin Chest (+1,500) | `+1,500` Horseshoes | 129 |
| `coins_large` | Royal Treasury (+4,000) | `+4,000` Horseshoes | 299 |
| `treat_bundle` | Deluxe Treat Basket | 10 Crisp Apples, 10 Sweet Carrots, 5 Golden Sugar Cubes | 79 |
| `unlock_all_tack` | Master Tack Collection | Unlock all tack colors & accessories (`+1,200` Horseshoe fallback if owned) | 149 |

- **Configuring live Robux IDs**: Create each Developer Product in **Roblox Creator Hub → Monetization → Developer Products** and paste the numeric IDs into `src/shared/MonetizationConfig.luau`. Products left at `ProductId = 0` stay visible with suggested prices without prompting live purchases.
- **Receipt Safety**: `src/server/MonetizationService.luau` handles `MarketplaceService.ProcessReceipt` idempotently (recording the last 50 `PurchaseId`s in `PlayerData.ProcessedReceipts`) and rolls back rewards with `NotProcessedYet` if the forced DataStore save fails.
- **Automatic Owner Bypass**: The game creator (User owner, Group rank 255 owner, any ID listed in `MonetizationConfig.OwnerUserIds`, and local unpublished Studio tests where `CreatorId == 0`) gets all Developer Product upgrades and bundles for **free** without Robux prompts. If publishing under a parent's account, add Seraphina's Roblox UserId to `OwnerUserIds` in `src/shared/MonetizationConfig.luau`.
- **Seraphina's Exclusive Pony (`seraphinas_pony`)**: An owner-only **Magical** chestnut **Shetland Pony** with a fluffy `pastel_rainbow` mane, tiny royal golden crown with glowing rose-pink gem, rainbow sparkle aura, and free (`0` Horseshoes) adoption exclusively for the owner.

## Adding Custom Audio

`src/client/SoundConfig.luau` now ships pre-wired with 13 verified public Roblox Creator Store sound effects (`Feed`, `Brush`, `Water`, `Hooves`, `Pet`, `Jump`, `Hurdle`, `Coin`, `Whistle`, `Adopt`, `LevelUp`, `ButtonClick`, `Muck`). Replace any `SoundId` with your own `"rbxassetid://<ID>"` string to customize a cue, or set `SoundConfig.Enabled = false` to mute all SFX.
