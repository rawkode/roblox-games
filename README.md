# roblox-games

A collection of Roblox experiences built with Luau, [Rojo](https://rojo.space/), and [Lune](https://lune-org.github.io/docs).

## Games

| Game | Description | Quickstart |
| --- | --- | --- |
| [Seraphina's Stable](./seraphinas-stable/) | Cozy horse-care, riding, adoption, and stable customization game featuring 10 realistic and magical breeds. | [seraphinas-stable/README.md](./seraphinas-stable/README.md) |

## Tooling

Each game directory manages its toolchain with [Rokit](https://github.com/rojo-rbx/rokit):

- **Rojo** — Syncs Luau source files with Roblox Studio and builds `.rbxl` place files
- **Lune** — Standalone Luau runtime for running headless unit tests
- **StyLua** — Code formatter for Luau
- **Selene** — Static analyzer/linter for Luau (`std = "roblox"`)
