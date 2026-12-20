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

          publishApp = pkgs.writeShellApplication {
            name = "seraphinas-publish";
            runtimeInputs = [
              pkgs.rojo
              pkgs.curl
              pkgs.jq
              pkgs.git
              pkgs.coreutils
            ];
            text = ''
              ${resolveProjectDir}

              usage() {
                cat <<'EOF'
              Usage: nix run .#publish -- [options]

              Builds Seraphina's Stable with Rojo (when run inside a repo checkout) and
              uploads it directly to Roblox via the Open Cloud Place Publishing v1 API
              without opening Roblox Studio or Wine.

              Options:
                --universe-id <id>          Experience (Universe) ID (env: ROBLOX_UNIVERSE_ID)
                --place-id <id>             Place ID (env: ROBLOX_PLACE_ID)
                --api-key-file <path>       Read API key from file (env: ROBLOX_API_KEY_FILE)
                --version-type <type>       Published (default) or Saved (env: ROBLOX_VERSION_TYPE)
                --save-only                 Shorthand for --version-type Saved
                -h, --help                  Show this help message

              Environment variables:
                ROBLOX_API_KEY              Open Cloud API key with universe-places:write permission
                ROBLOX_API_KEY_FILE         Path to a file containing the API key (e.g. sops-nix/agenix)
                ROBLOX_UNIVERSE_ID          Experience (Universe) ID
                ROBLOX_PLACE_ID             Place ID
                ROBLOX_VERSION_TYPE         Published (default) or Saved

              Create an API key at:
                https://create.roblox.com/dashboard/credentials
                Access Permissions -> Experience / Place -> universe-places:write
              EOF
              }

              universe_id="''${ROBLOX_UNIVERSE_ID:-}"
              place_id="''${ROBLOX_PLACE_ID:-}"
              api_key="''${ROBLOX_API_KEY:-}"
              api_key_file="''${ROBLOX_API_KEY_FILE:-}"
              version_type="''${ROBLOX_VERSION_TYPE:-Published}"

              while [ "$#" -gt 0 ]; do
                case "$1" in
                  --universe-id)
                    [ "$#" -ge 2 ] || { echo "error: --universe-id requires a value" >&2; exit 1; }
                    universe_id="$2"
                    shift 2
                    ;;
                  --place-id)
                    [ "$#" -ge 2 ] || { echo "error: --place-id requires a value" >&2; exit 1; }
                    place_id="$2"
                    shift 2
                    ;;
                  --api-key-file)
                    [ "$#" -ge 2 ] || { echo "error: --api-key-file requires a value" >&2; exit 1; }
                    api_key_file="$2"
                    shift 2
                    ;;
                  --version-type)
                    [ "$#" -ge 2 ] || { echo "error: --version-type requires a value" >&2; exit 1; }
                    version_type="$2"
                    shift 2
                    ;;
                  --save-only)
                    version_type="Saved"
                    shift
                    ;;
                  -h|--help)
                    usage
                    exit 0
                    ;;
                  *)
                    echo "error: unknown option: $1" >&2
                    usage >&2
                    exit 1
                    ;;
                esac
              done

              if [ -n "$api_key_file" ]; then
                if [ ! -r "$api_key_file" ]; then
                  echo "error: API key file is not readable: $api_key_file" >&2
                  exit 1
                fi
                api_key="$(tr -d '\r\n' < "$api_key_file")"
              fi

              if [ -z "$api_key" ]; then
                echo "error: missing Roblox Open Cloud API key (set ROBLOX_API_KEY or pass --api-key-file)." >&2
                echo "Create one at https://create.roblox.com/dashboard/credentials with universe-places:write." >&2
                exit 1
              fi

              if ! [[ "$universe_id" =~ ^[0-9]+$ ]]; then
                echo "error: invalid or missing universe ID (set ROBLOX_UNIVERSE_ID or pass --universe-id)." >&2
                exit 1
              fi

              if ! [[ "$place_id" =~ ^[0-9]+$ ]]; then
                echo "error: invalid or missing place ID (set ROBLOX_PLACE_ID or pass --place-id)." >&2
                exit 1
              fi

              if [ "$version_type" != "Published" ] && [ "$version_type" != "Saved" ]; then
                echo "error: version type must be 'Published' or 'Saved' (got: $version_type)." >&2
                exit 1
              fi

              if project_dir="$(resolve_project_dir)"; then
                rbxl_path="$project_dir/seraphinas-stable.rbxl"
                echo "==> Building Seraphina's Stable from local checkout..."
                rojo build "$project_dir/default.project.json" -o "$rbxl_path"
              else
                rbxl_path="${seraphinasStable}/seraphinas-stable.rbxl"
              fi

              header_file=""
              resp_file=""
              cleanup() {
                if [ -n "$header_file" ]; then
                  rm -f -- "$header_file"
                fi
                if [ -n "$resp_file" ]; then
                  rm -f -- "$resp_file"
                fi
              }
              trap cleanup EXIT

              header_file="$(mktemp)"
              chmod 600 "$header_file"
              printf 'x-api-key: %s\n' "$api_key" > "$header_file"
              resp_file="$(mktemp)"

              url="https://apis.roblox.com/universes/v1/''${universe_id}/places/''${place_id}/versions?versionType=''${version_type}"
              echo "==> Uploading $rbxl_path ($version_type) to universe $universe_id, place $place_id..."

              http_code=""
              curl_exit=0
              http_code="$(curl -sS -X POST "$url" \
                -H "@$header_file" \
                -H "Content-Type: application/octet-stream" \
                -H "Accept: application/json" \
                --data-binary "@$rbxl_path" \
                -o "$resp_file" \
                -w '%{http_code}')" || curl_exit=$?

              if [ "$curl_exit" -ne 0 ]; then
                echo "error: curl failed with exit code $curl_exit" >&2
                exit "$curl_exit"
              fi

              if [ "$http_code" = "200" ] || [ "$http_code" = "201" ]; then
                version_number="$(jq -r '.versionNumber // empty' "$resp_file" 2>/dev/null || true)"
                echo "Success! ($version_type, HTTP $http_code)"
                echo "  Universe ID : $universe_id"
                echo "  Place ID    : $place_id"
                if [ -n "$version_number" ]; then
                  echo "  Version     : $version_number"
                fi
                echo "  Play URL    : https://www.roblox.com/games/''${place_id}"
              else
                echo "error: Roblox Open Cloud publish failed (HTTP $http_code)" >&2
                if [ -s "$resp_file" ]; then
                  cat "$resp_file" >&2
                  echo "" >&2
                fi
                if [ "$http_code" = "401" ] || [ "$http_code" = "403" ]; then
                  echo "hint: verify your API key has universe-places:write permission for universe $universe_id and allows your IP." >&2
                elif [ "$http_code" = "409" ]; then
                  echo "hint: close Roblox Studio if this place is open, and ensure Team Create is not locking the place." >&2
                fi
                exit 1
              fi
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
            publish = {
              type = "app";
              program = lib.getExe publishApp;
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
              echo "  nix run .#publish - build & publish to Roblox via Open Cloud API"
              echo "  nix run .#check   - StyLua + Selene + Lune tests + Rojo build"
              echo "  nix build         - build result/seraphinas-stable.rbxl"
              echo "  nix flake check   - offline sandbox format, test & build checks"
            '';
          };
        }
      );
    };
}
