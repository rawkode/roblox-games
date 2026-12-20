# Caleb's Moose Ranch

A cozy northern pinewoods Roblox moose-care, riding, adoption, and ranch customization game built with Luau and [Rojo](https://rojo.space/).

## Project Structure

```text
calebs-moose-ranch/
├── default.project.json   # Rojo 7 manifest
├── rokit.toml             # Toolchain versions (Rojo, Lune, StyLua, Selene)
├── stylua.toml            # Luau formatting rules
├── selene.toml            # Luau lint rules (std = "roblox")
├── src/
│   ├── shared/            # Pure Luau types, config, moose catalog, care/economy logic, remotes
│   ├── server/            # Authoritative server services, pinewoods world generation, 3D moose builder, DataStore persistence
│   └── client/            # Riding controller, moose animator, VFX/audio, cozy ranch HUD & shop UIs
└── tests/
    ├── run.luau           # Headless Lune unit tests & E2E simulation for shared logic
    ├── regression.luau    # Headless Lune regression suite (persistence, concurrency, Trail School, leading, 3D anatomy)
    └── ui.luau            # Builds every client panel headlessly and fails if one shows words
```

## Playing Without Reading

Caleb's Moose Ranch is made for players who can't read yet. Buttons, signs, prompts, stats and popups
are pictures, and typing a name is always optional.

- `src/shared/Icons.luau` holds every picture. A care stat and the button that restores it share one:
  the 💧 bar is low, so press 💧. That button also wiggles inside a red ring.
- `src/client/ui/MoosePortrait.luau` draws moose for the starter, adoption, ranch and gear screens, so
  breeds, coats, markings and tack are picked by look.
- Trail School stations are pictures (🍎 🌙 🌲 🐟 🍇 🦊 🐸 🌸). The code still identifies them by arena
  letter.
- Messages lead with a large picture, with a small caption for grown-ups. Pass the picture as the last
  argument to `DataService.Notify`.
- Items sold for Robux keep their words, so a grown-up can read what is being bought.

`tests/ui.luau` fails when a panel shows words or a new treat, accessory, station or product has no
picture.

## Prerequisites

### Option 1: NixOS / Nix Flake (from repo root)

```bash
cd ..
nix develop               # shell with rojo, lune, stylua, selene, luau, luau-lsp (+ vinegar on x86_64-linux)
nix run .#caleb-play      # builds calebs-moose-ranch.rbxl and opens it in Roblox Studio via Vinegar
nix run .#caleb-serve     # live-syncs src/ into Roblox Studio via the Rojo plugin
nix run .#caleb-publish -- --universe-id <ID> --place-id <ID>  # builds & uploads to Roblox via Open Cloud API
nix run .#caleb-check     # runs stylua --check, selene, lune tests, and rojo build
nix build .#calebs-moose-ranch  # builds result/calebs-moose-ranch.rbxl
```

See the root [`README.md`](../README.md#nixos--nix-flake-quickstart) for NixOS graphics and Sober notes.

### Option 2: Rokit (Windows / macOS / Linux)

Install the toolchain with [Rokit](https://github.com/rojo-rbx/rokit):

```bash
cd calebs-moose-ranch
rokit install
```

Or install `rojo`, `lune`, `stylua`, and `selene` directly from their GitHub releases (matching the versions in `rokit.toml`).

You will also need **Roblox Studio** and the **Rojo Studio plugin** (matching Rojo 7.x).

## Quickstart (Roblox Studio)

### Option A: Build a `.rbxl` place file

```bash
cd calebs-moose-ranch
rojo build -o calebs-moose-ranch.rbxl
```

Open `calebs-moose-ranch.rbxl` in Roblox Studio. (`.rbxl` files are ignored by git.)

### Option B: Live-sync with `rojo serve`

```bash
cd calebs-moose-ranch
rojo serve
```

In Roblox Studio, open an empty Baseplate place, open the **Rojo** plugin, and click **Connect** (`localhost:34872`). Any edits under `src/` will sync straight into Studio.

### Enable Studio API Services (for DataStore testing)

To test saving/loading player progress (`CalebsMooseRanch_v1`) inside Roblox Studio:

1. Publish the place to Roblox (can be Private) via **File → Publish to Roblox**.
2. Open **Home → Game Settings → Security**.
3. Toggle **Enable Studio Access to API Services** **On** and click **Save**.

> Note: Without API Services enabled (or in an unpublished local file), the server gracefully falls back to in-memory session data so you can still playtest every mechanic.

### Enable Mesh APIs (for sculpted moose)

The moose are sculpted at server start with Roblox's `EditableMesh` API, which published experiences
must opt in to:

1. Open **Experience Settings > Security** in Studio (or **Configure > Settings** on the Creator
   Dashboard).
2. Turn on **Allow Mesh / Image APIs**, save, and restart the servers.

Without it the game still works, but moose are built from simple blocks and the server log shows a
`[SculptKit]` warning. Shapes live in `src/shared/MooseMeshLibrary.luau`, and
`src/server/MooseSculpt.luau` assembles them.

### Configure Max Players

Set **Maximum Visitor Count (Max Players) = 6** in Roblox Game Settings (`Configure Place → Access`) to match the 6 personal ranch plots (`Config.PLOT_COUNT = 6`). If a 7th player ever joins a live server, `init.server.luau` safely releases their lock without saving and asks them to rejoin fresh pinewoods.

## Development Commands

Run from `calebs-moose-ranch/`:

```bash
# Run shared logic unit tests and regression suite with Lune
lune run tests/run.luau
lune run tests/regression.luau
lune run tests/ui.luau

# Build the place file to verify Rojo manifest and source layout
rojo build -o calebs-moose-ranch.rbxl

# Check formatting / format code
stylua --check src tests
stylua src tests

# Lint with Selene
selene src tests
```

## Playtest Checklist

- [ ] **No Reading Needed**: Every picture shows up (no empty boxes) on a phone, a tablet and a computer, and a non-reader can claim a moose, feed it, ride it and come home.
- [ ] **First Join & Starter Moose**: Joining for the first time assigns one of the 6 pinewoods ranch plots and prompts you to claim a starter moose (**Acorn** Woodland Calf, **Birch** Eastern Moose, or **River** River Moose).
- [ ] **Ranch & Stalls**: Confirm your moose spawns in its cedar timber stall, moving it between stall and fenced paddock works, and unlocking extra stalls (3–6) deducts Pinecones and opens the stall.
- [ ] **Care Loop**: Test **Feed** (Fresh Willow Twigs, Crisp Apples, Wild Forest Berries, Golden Maple Treats), **Brush**, **Water**, **Hooves** (speed buff), and **Pet**. Verify cooldowns, visual/audio care effects, stat bars updating, and Bond XP / level progression.
- [ ] **Yucky Stall Muck-Out**: Feed a moose or wait for its stall to get stinky, inspect the lumpy brown pile with rising green stink clouds, buzzing flies, and 💩🧹 sign, hold the `MuckPrompt` to scoop it out with soggy splat audio/FX and a 💩 popup, and confirm the `+25 Pinecones` reward plus Cleanliness/Happiness/Bond boost.
- [ ] **Riding & Gaits**: Mount and dismount your moose, cycle through **Walk**, **Trot**, and **Gallop**, jump log hurdles in the Woodland Arena for Pinecone/bond rewards, and test **Whistle** and **Home**.
- [ ] **Leading & Return to Stall**: Walk near your moose and press **`L`** (or click 🚶) to attach a visible lead rope; verify your moose walks/trots smoothly behind you and stays with you on **Home**. Use 👋 (or mount your moose) to drop the rope, and verify 🛏️ works from the Care Bar, the Leading bar, the Riding HUD (auto-dismounting cleanly), and the Ranch UI.
- [ ] **Trail School Memory Circuit**: Open **Trail School** (via the 🎯 button while riding or the `TrailSchoolBoard` outside the Arena South Gate), pick a one, two or three 🎯 trail, watch the glowing golden orb guide you through the 8 picture stations, ride the pattern from memory, test the one-time 👀 button and mistake hearts, and confirm Pinecone + Perfect Memory Bonus + Bond XP rewards.
- [ ] **Golden Pinecones**: Ride along the Scenic Pine Trail and across the Moose Creek wooden bridge to collect spinning Golden Pinecones and verify they respawn after the cooldown.
- [ ] **Moose Adoption Lodge**: Visit the Adoption Lodge (`-55, 0, -55`), browse 7 realistic and 4 magical moose breeds (including **Crystal Antler Moose**, **Sky Winged Moose** glide, **Starlight Aurora Moose**, and **Caleb's King Moose**), customize coat, marking, and antler finish, name your moose, and adopt it.
- [ ] **Gear & Feed Shop**: Visit the Gear Shop (`55, 0, -55`), purchase treats, unlock gear colors and 3D moose accessories (**Antler Ribbons**, **Pinecone Crown**, **Aurora Antler Lanterns**, **Ranger Trail Packs**), and equip them on your active moose.
- [ ] **Persistence**: With Studio API Services enabled, leave and rejoin a playtest session and verify Pinecones, moose, stalls, treats, gear, and stats are restored.

## Production Hardening Safeguards

- **`ClientReady` Handshake**: Clients fire `ClientReady` only after all controllers and UI listeners connect (with automatic retry), eliminating missed initial `StateSync` races.
- **`UpdateAsync` Session Locking & Dirty Tracking**: `SessionDataLogic` + `DataService` wrap saves in a lock envelope (`SESSION_LOCK_TTL = 300s`), block overwrites during transient DataStore outages or active locks on other servers, skip clean autosaves, respect `UpdateAsync` request budgets, and safely release locks on mid-load disconnects.
- **Live Text Moderation Compliance**: `MooseService.FilterMooseName` strictly falls back to the safe default moose name on live server filtering errors (raw sanitized fallback is Studio-only).
- **Rate Limiting & Anti-Exploit Checks**: `RateLimiter` protects gameplay and `TextService` remotes from spam; `HurdleCleared` checks valid hurdle IDs, proximity, global spacing, and movement/jump state; `TrailCoins` are tracked per-player with distance validation against `firetouchinterest` exploits.
- **Physics & Hurdle Clearance**: All 11 breeds' `JumpPower` values (`44–60`) clear the `2.84`-stud arena log hurdles under Roblox gravity (`196.2 studs/s²`), thin floor overlays are non-colliding, and stall half-doors swing wide open so moose ride straight out.

## Monetization (Developer Products) & Owner Perks

Stall upgrades remain fully earnable with free **Pinecones** (`250 / 500 / 850 / 1,300`), and players can also open the **Ranch Shop** (any `R$` button, or `+` on the Pinecone pill) for optional instant Robux upgrades:

| Product Key | Name | Reward | Suggested R$ |
| :--- | :--- | :--- | ---: |
| `unlock_next_stall` | Instant Next Stall | Unlock the next stall immediately (`+500` Pinecone fallback if maxed) | 49 |
| `unlock_all_stalls` | Unlock All 6 Stalls | Open all 6 stalls immediately (`+2,000` Pinecone fallback if maxed) | 199 |
| `coins_small` | Pinecone Pouch (+500) | `+500` Pinecones | 49 |
| `coins_medium` | Woodland Coin Chest (+1,500) | `+1,500` Pinecones | 129 |
| `coins_large` | King's Pinecone Vault (+4,000) | `+4,000` Pinecones | 299 |
| `treat_bundle` | Deluxe Moose Treat Basket | 10 Crisp Apples, 10 Wild Forest Berries, 5 Golden Maple Treats | 79 |
| `unlock_all_tack` | Master Ranger Gear Collection | Unlock all gear colors & moose accessories (`+1,200` Pinecone fallback if owned) | 149 |

- **Configuring live Robux IDs**: Create each Developer Product in **Roblox Creator Hub → Monetization → Developer Products** and paste the numeric IDs into `src/shared/MonetizationConfig.luau`. Products left at `ProductId = 0` stay visible with suggested prices without prompting live purchases.
- **Adding Caleb's Roblox UserId**: In local Studio playtests (`StudioOwnerBypass = true`), owner perks are enabled automatically. When publishing under a parent's Roblox account, add Caleb's numeric Roblox UserId to `OwnerUserIds` in `src/shared/MonetizationConfig.luau` (for example `OwnerUserIds = { 1234567890 }`) so he always gets free owner upgrades and **Caleb's King Moose** on live servers too.
- **Caleb's Exclusive King Moose (`calebs_king_moose`)**: An owner-only **Magical** bull moose with massive glowing golden crown antlers (`AntlerStyle = "royal_crown"`), a jeweled royal crown on its brow, shimmering aurora sparkle aura, and free (`0` Pinecones) adoption exclusively for the owner.

## Adding Custom Audio

`src/client/SoundConfig.luau` ships pre-wired with 13 verified public Roblox Creator Store sound effects (`Feed`, `Brush`, `Water`, `Hooves`, `Pet`, `Jump`, `Hurdle`, `Coin`, `Whistle`, `Adopt`, `LevelUp`, `ButtonClick`, `Muck`). Replace any `SoundId` with your own `"rbxassetid://<ID>"` string to customize a cue, or set `SoundConfig.Enabled = false` to mute all SFX.
