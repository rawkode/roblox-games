{
  description = "Roblox games monorepo (Seraphina's Stable) — build, test, and play locally on NixOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];

      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          lib = pkgs.lib;

          seraphinasSrc = lib.cleanSourceWith {
            src = ./seraphinas-stable;
            filter =
              path: type:
              let
                baseName = baseNameOf (toString path);
              in
              lib.cleanSourceFilter path type
              && baseName != ".rokit"
              && baseName != "sourcemap.json"
              && !(lib.hasSuffix ".rbxl" baseName)
              && !(lib.hasSuffix ".rbxlx" baseName)
              && !(lib.hasSuffix ".rbxl.lock" baseName)
              && !(lib.hasSuffix ".rbxlx.lock" baseName);
          };

          seraphinasStable = pkgs.stdenvNoCC.mkDerivation {
            pname = "seraphinas-stable";
            version = "0.1.0";
            src = seraphinasSrc;

            nativeBuildInputs = [ pkgs.rojo ];

            buildPhase = ''
              runHook preBuild
              rojo build default.project.json -o seraphinas-stable.rbxl
              runHook postBuild
            '';

            installPhase = ''
              runHook preInstall
              mkdir -p "$out"
              cp seraphinas-stable.rbxl "$out/seraphinas-stable.rbxl"
              runHook postInstall
            '';

            meta = {
              description = "Seraphina's Stable Roblox place file built with Rojo";
              platforms = systems;
            };
          };
        in
        {
          seraphinas-stable = seraphinasStable;
          default = seraphinasStable;
        }
      );

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          lib = pkgs.lib;

          seraphinasSrc = lib.cleanSourceWith {
            src = ./seraphinas-stable;
            filter =
              path: type:
              let
                baseName = baseNameOf (toString path);
              in
              lib.cleanSourceFilter path type
              && baseName != ".rokit"
              && baseName != "sourcemap.json"
              && !(lib.hasSuffix ".rbxl" baseName)
              && !(lib.hasSuffix ".rbxlx" baseName)
              && !(lib.hasSuffix ".rbxl.lock" baseName)
              && !(lib.hasSuffix ".rbxlx.lock" baseName);
          };
        in
        {
          # Offline sandbox checks (note: selene std="roblox" fetches its schema online,
          # so full lint including selene is provided via `nix run .#lint` / `nix run .#check`).
          seraphinas-stable-build = self.packages.${system}.seraphinas-stable;

          seraphinas-stable-format = pkgs.runCommand "seraphinas-stable-format" {
            nativeBuildInputs = [ pkgs.stylua ];
          } ''
            cp -r ${seraphinasSrc} ./project
            chmod -R u+w ./project
            cd ./project
            stylua --check src tests
            touch "$out"
          '';

          seraphinas-stable-tests = pkgs.runCommand "seraphinas-stable-tests" {
            nativeBuildInputs = [ pkgs.lune ];
          } ''
            cp -r ${seraphinasSrc} ./project
            chmod -R u+w ./project
            cd ./project
            lune run tests/run.luau
            lune run tests/regression.luau
            touch "$out"
          '';
        }
      );

      apps = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          lib = pkgs.lib;
          seraphinasStable = self.packages.${system}.seraphinas-stable;

          resolveProjectDir = ''
            resolve_project_dir() {
              local root=""
              if root="$(git rev-parse --show-toplevel 2>/dev/null)" && [ -f "$root/seraphinas-stable/default.project.json" ]; then
                printf '%s\n' "$root/seraphinas-stable"
                return 0
              fi
              if [ -f "$PWD/seraphinas-stable/default.project.json" ]; then
                printf '%s\n' "$PWD/seraphinas-stable"
                return 0
              fi
              if [ -f "$PWD/default.project.json" ] && [ -d "$PWD/src/shared" ]; then
                printf '%s\n' "$PWD"
                return 0
              fi
              return 1
            }
          '';

          buildApp = pkgs.writeShellApplication {
            name = "seraphinas-build";
            runtimeInputs = [
              pkgs.rojo
              pkgs.git
            ];
            text = ''
              ${resolveProjectDir}
              if ! project_dir="$(resolve_project_dir)"; then
                echo "error: run this from inside the roblox-games repository checkout." >&2
                exit 1
              fi
              rojo build "$project_dir/default.project.json" -o "$project_dir/seraphinas-stable.rbxl"
              echo "Built: $project_dir/seraphinas-stable.rbxl"
            '';
          };

          serveApp = pkgs.writeShellApplication {
            name = "seraphinas-serve";
            runtimeInputs = [
              pkgs.rojo
              pkgs.git
            ];
            text = ''
              ${resolveProjectDir}
              if ! project_dir="$(resolve_project_dir)"; then
                echo "error: run this from inside the roblox-games repository checkout." >&2
                exit 1
              fi
              echo "Serving Seraphina's Stable from $project_dir (connect via the Rojo Studio plugin)..."
              exec rojo serve "$project_dir/default.project.json" "$@"
            '';
          };

          testApp = pkgs.writeShellApplication {
            name = "seraphinas-test";
            runtimeInputs = [
              pkgs.lune
              pkgs.git
            ];
            text = ''
              ${resolveProjectDir}
              if ! project_dir="$(resolve_project_dir)"; then
                echo "error: run this from inside the roblox-games repository checkout." >&2
                exit 1
              fi
              cd "$project_dir"
              lune run tests/run.luau
              lune run tests/regression.luau
            '';
          };

          lintApp = pkgs.writeShellApplication {
            name = "seraphinas-lint";
            runtimeInputs = [
              pkgs.stylua
              pkgs.selene
              pkgs.git
            ];
            text = ''
              ${resolveProjectDir}
              if ! project_dir="$(resolve_project_dir)"; then
                echo "error: run this from inside the roblox-games repository checkout." >&2
                exit 1
              fi
              cd "$project_dir"
              stylua --check src tests
              selene src tests
            '';
          };

          checkApp = pkgs.writeShellApplication {
            name = "seraphinas-check";
            runtimeInputs = [
              pkgs.stylua
              pkgs.selene
              pkgs.lune
              pkgs.rojo
              pkgs.git
            ];
            text = ''
              ${resolveProjectDir}
              if ! project_dir="$(resolve_project_dir)"; then
                echo "error: run this from inside the roblox-games repository checkout." >&2
                exit 1
              fi
              cd "$project_dir"
              echo "==> Checking formatting (StyLua)"
              stylua --check src tests
              echo "==> Linting (Selene)"
              selene src tests
              echo "==> Running unit tests & E2E simulation (Lune)"
              lune run tests/run.luau
              echo "==> Running concurrency & persistence regression suite (Lune)"
              lune run tests/regression.luau
              echo "==> Building place file (Rojo)"
              rojo build default.project.json -o seraphinas-stable.rbxl
              echo "All checks passed! Built: $project_dir/seraphinas-stable.rbxl"
            '';
          };

          linuxApps = lib.optionalAttrs (system == "x86_64-linux") {
            studio = {
              type = "app";
              program = lib.getExe (
                pkgs.writeShellApplication {
                  name = "seraphinas-studio";
                  runtimeInputs = [ pkgs.vinegar ];
                  text = ''
                    exec vinegar "$@"
                  '';
                }
              );
            };

            play = {
              type = "app";
              program = lib.getExe (
                pkgs.writeShellApplication {
                  name = "seraphinas-play";
                  runtimeInputs = [
                    pkgs.rojo
                    pkgs.vinegar
                    pkgs.git
                    pkgs.coreutils
                  ];
                  text = ''
                    ${resolveProjectDir}
                    if project_dir="$(resolve_project_dir)"; then
                      rbxl_path="$project_dir/seraphinas-stable.rbxl"
                      echo "==> Building Seraphina's Stable from local checkout..."
                      rojo build "$project_dir/default.project.json" -o "$rbxl_path"
                    else
                      cache_dir="''${XDG_CACHE_HOME:-$HOME/.cache}/seraphinas-stable"
                      mkdir -p "$cache_dir"
                      rbxl_path="$cache_dir/seraphinas-stable.rbxl"
                      cp -f "${seraphinasStable}/seraphinas-stable.rbxl" "$rbxl_path"
                      chmod 644 "$rbxl_path"
                    fi

                    abs_path="$(realpath "$rbxl_path")"
                    win_path="Z:''${abs_path//\//\\}"

                    cat <<EOF
                    ============================================================
                      Seraphina's Stable — launching in Roblox Studio (Vinegar)
                    ============================================================
                      Place file : $abs_path
                      Wine path  : $win_path

                      Tips:
                        - First run opens Vinegar to set up Wine & Roblox Studio.
                        - Once Studio loads the place, press F5 to play locally!
                        - For live-sync editing, run: nix run .#serve
                        - To configure Vinegar, run:  nix run .#studio -- manage
                    ============================================================
                    EOF

                    exec vinegar run "$win_path"
                  '';
                }
              );
            };
          };

          baseApps = {
            build = {
              type = "app";
              program = lib.getExe buildApp;
            };
            serve = {
              type = "app";
              program = lib.getExe serveApp;
            };
            test = {
              type = "app";
              program = lib.getExe testApp;
            };
            lint = {
              type = "app";
              program = lib.getExe lintApp;
            };
            check = {
              type = "app";
              program = lib.getExe checkApp;
            };
          };
        in
        baseApps
        // linuxApps
        // {
          default = if system == "x86_64-linux" then linuxApps.play else baseApps.build;
        }
      );

      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = [
              pkgs.rojo
              pkgs.lune
              pkgs.stylua
              pkgs.selene
              pkgs.luau
              pkgs.luau-lsp
            ]
            ++ pkgs.lib.optionals (system == "x86_64-linux") [
              pkgs.vinegar
            ];

            shellHook = ''
              echo "Seraphina's Stable dev shell ready."
              echo "  nix run .#play    - build & open in Roblox Studio via Vinegar (x86_64-linux)"
              echo "  nix run .#serve   - live-sync with the Rojo Studio plugin"
              echo "  nix run .#check   - StyLua + Selene + Lune tests + Rojo build"
              echo "  nix build         - build result/seraphinas-stable.rbxl"
              echo "  nix flake check   - offline sandbox format, test & build checks"
            '';
          };
        }
      );
    };
}
