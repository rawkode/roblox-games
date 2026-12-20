# roblox-games

A collection of Roblox experiences built with Luau, [Rojo](https://rojo.space/), and [Lune](https://lune-org.github.io/docs).

## Games

| Game | Description | Quickstart |
| --- | --- | --- |
| [Seraphina's Stable](./seraphinas-stable/) | Cozy horse-care, riding, adoption, and stable customization game featuring 11 realistic and magical breeds. | [seraphinas-stable/README.md](./seraphinas-stable/README.md) |
| [Caleb's Moose Ranch](./calebs-moose-ranch/) | Cozy northern pinewoods moose-care, riding, adoption, and ranch customization game featuring 11 realistic and magical moose breeds (plus Caleb's King Moose). | [calebs-moose-ranch/README.md](./calebs-moose-ranch/README.md) |

## Tooling

Each game directory manages its toolchain with [Rokit](https://github.com/rojo-rbx/rokit):

- **Rojo** — Syncs Luau source files with Roblox Studio and builds `.rbxl` place files
- **Lune** — Standalone Luau runtime for running headless unit tests
- **StyLua** — Code formatter for Luau
- **Selene** — Static analyzer/linter for Luau (`std = "roblox"`)

## NixOS / Nix Flake Quickstart

The root [`flake.nix`](./flake.nix) pins the Luau/Roblox toolchain from `nixpkgs` (`nixos-unstable`) — including `rojo`, `lune`, `stylua`, `selene`, `luau`, `luau-lsp`, and [Vinegar](https://vinegarhq.org/) (`x86_64-linux`) for running Roblox Studio locally on NixOS.

```bash
# Build & open in Roblox Studio via Vinegar (x86_64-linux) — press F5 inside Studio to play!
nix run .#play           # Seraphina's Stable
nix run .#caleb-play     # Caleb's Moose Ranch

# Live-sync edits into Roblox Studio via the Rojo plugin
nix run .#serve          # Seraphina's Stable
nix run .#caleb-serve    # Caleb's Moose Ranch

# Build and publish straight to Roblox via Open Cloud API (no Studio/Wine needed)
# Use ROBLOX_API_KEY_FILE instead for sops-nix/agenix, or add `-- --save-only` to save without publishing
ROBLOX_API_KEY=... ROBLOX_UNIVERSE_ID=... ROBLOX_PLACE_ID=... nix run .#publish
ROBLOX_API_KEY=... ROBLOX_UNIVERSE_ID=... ROBLOX_PLACE_ID=... nix run .#caleb-publish

# Run StyLua format check, Selene lint, Lune tests + E2E/regression suites, and Rojo build
nix run .#check          # Seraphina's Stable
nix run .#caleb-check    # Caleb's Moose Ranch
nix run .#check-all      # Both games

# Pure offline Nix builds and sandbox checks
nix build                      # result/seraphinas-stable.rbxl
nix build .#calebs-moose-ranch # result/calebs-moose-ranch.rbxl
nix flake check

# Enter the full dev shell (works with direnv: `use flake`)
nix develop

# Open the Vinegar configuration manager (x86_64-linux)
nix run .#studio -- manage
```

### NixOS Notes
- Enable graphics drivers in your NixOS configuration (`hardware.graphics.enable = true;`) so Wine/Vulkan/OpenGL work smoothly under Vinegar.
- The first time Vinegar runs, it initializes Wine and Roblox Studio and prompts you to sign in to Roblox.
- If Vinegar fails during `Checking for updates` with `User is moderated`, set `channel = "LIVE"` under `[studio]` in `~/.config/vinegar/config.toml` so it skips the pre-launch authenticated channel lookup, or use `nix run .#publish` / `nix run .#caleb-publish` to upload builds without Wine or Studio.
- `nix flake check` runs offline checks (`stylua`, `lune`, `rojo build`). Because Selene's `std = "roblox"` downloads its schema on first use, full linting runs via `nix run .#lint`, `nix run .#caleb-lint`, `nix run .#check`, `nix run .#caleb-check`, or `nix run .#check-all`.
- To play the **published** experience via the Roblox Player client on NixOS (rather than Studio), the community standard is [Sober](https://sober.vinegarhq.org/) (`flatpak install flathub org.vinegarhq.Sober`).
