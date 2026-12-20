{
  description = "Roblox games monorepo (Seraphina's Stable & Caleb's Moose Ranch) — build, test, publish, and play locally on NixOS";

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

      cleanGameSource =
        lib: srcPath:
        lib.cleanSourceWith {
          src = srcPath;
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

      mkGamePackage =
        {
          pkgs,
          name,
          src,
          description,
        }:
        pkgs.stdenvNoCC.mkDerivation {
          pname = name;
          version = "0.1.0";
          inherit src;

          nativeBuildInputs = [ pkgs.rojo ];

          buildPhase = ''
            runHook preBuild
            rojo build default.project.json -o ${name}.rbxl
            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            mkdir -p "$out"
            cp ${name}.rbxl "$out/${name}.rbxl"
            runHook postInstall
          '';

          meta = {
            inherit description;
            platforms = systems;
          };
        };

      mkResolveProjectDir = dirName: ''
        resolve_project_dir() {
          local root=""
          if root="$(git rev-parse --show-toplevel 2>/dev/null)" && [ -f "$root/${dirName}/default.project.json" ]; then
            printf '%s\n' "$root/${dirName}"
            return 0
          fi
          if [ -f "$PWD/${dirName}/default.project.json" ]; then
            printf '%s\n' "$PWD/${dirName}"
            return 0
          fi
          if [ -f "$PWD/default.project.json" ] && [ "$(basename "$PWD")" = "${dirName}" ] && [ -d "$PWD/src/shared" ]; then
            printf '%s\n' "$PWD"
            return 0
          fi
          return 1
        }
      '';

      mkGameApps =
        {
          pkgs,
          system,
          dirName,
          shortName,
          displayName,
          package,
          serveCmd,
          publishCmd,
        }:
        let
          lib = pkgs.lib;
          resolveProjectDir = mkResolveProjectDir dirName;

          buildApp = pkgs.writeShellApplication {
            name = "${shortName}-build";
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
              rojo build "$project_dir/default.project.json" -o "$project_dir/${dirName}.rbxl"
              echo "Built: $project_dir/${dirName}.rbxl"
            '';
          };

          serveApp = pkgs.writeShellApplication {
            name = "${shortName}-serve";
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
              echo "Serving ${displayName} from $project_dir (connect via the Rojo Studio plugin)..."
              exec rojo serve "$project_dir/default.project.json" "$@"
            '';
          };

          testApp = pkgs.writeShellApplication {
            name = "${shortName}-test";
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
              if [ -f tests/ui.luau ]; then lune run tests/ui.luau; fi
            '';
          };

          lintApp = pkgs.writeShellApplication {
            name = "${shortName}-lint";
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
            name = "${shortName}-check";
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
              echo "==> [${displayName}] Checking formatting (StyLua)"
              stylua --check src tests
              echo "==> [${displayName}] Linting (Selene)"
              selene src tests
              echo "==> [${displayName}] Running unit tests & E2E simulation (Lune)"
              lune run tests/run.luau
              echo "==> [${displayName}] Running concurrency & persistence regression suite (Lune)"
              lune run tests/regression.luau
              if [ -f tests/ui.luau ]; then lune run tests/ui.luau; fi
              echo "==> [${displayName}] Building place file (Rojo)"
              rojo build default.project.json -o ${dirName}.rbxl
              echo "All checks passed! Built: $project_dir/${dirName}.rbxl"
            '';
          };

          publishApp = pkgs.writeShellApplication {
            name = "${shortName}-publish";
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
              Usage: ${publishCmd} -- [options]

              Builds ${displayName} with Rojo (when run inside a repo checkout) and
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
                rbxl_path="$project_dir/${dirName}.rbxl"
                echo "==> Building ${displayName} from local checkout..."
                rojo build "$project_dir/default.project.json" -o "$rbxl_path"
              else
                rbxl_path="${package}/${dirName}.rbxl"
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

          playApp = pkgs.writeShellApplication {
            name = "${shortName}-play";
            runtimeInputs = [
              pkgs.rojo
              pkgs.vinegar
              pkgs.git
              pkgs.coreutils
            ];
            text = ''
              ${resolveProjectDir}
              if project_dir="$(resolve_project_dir)"; then
                rbxl_path="$project_dir/${dirName}.rbxl"
                echo "==> Building ${displayName} from local checkout..."
                rojo build "$project_dir/default.project.json" -o "$rbxl_path"
              else
                cache_dir="''${XDG_CACHE_HOME:-$HOME/.cache}/${dirName}"
                mkdir -p "$cache_dir"
                rbxl_path="$cache_dir/${dirName}.rbxl"
                cp -f "${package}/${dirName}.rbxl" "$rbxl_path"
                chmod 644 "$rbxl_path"
              fi

              abs_path="$(realpath "$rbxl_path")"
              win_path="Z:''${abs_path//\//\\}"

              cat <<EOF
              ============================================================
                ${displayName} — launching in Roblox Studio (Vinegar)
              ============================================================
                Place file : $abs_path
                Wine path  : $win_path

                Tips:
                  - First run opens Vinegar to set up Wine & Roblox Studio.
                  - Once Studio loads the place, press F5 to play locally!
                  - For live-sync editing, run: ${serveCmd}
                  - To configure Vinegar, run:  nix run .#studio -- manage
              ============================================================
              EOF

              exec vinegar run "$win_path"
            '';
          };
        in
        {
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
          checkBin = checkApp;
        }
        // lib.optionalAttrs (system == "x86_64-linux") {
          play = {
            type = "app";
            program = lib.getExe playApp;
          };
        };
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          lib = pkgs.lib;

          seraphinasStable = mkGamePackage {
            inherit pkgs;
            name = "seraphinas-stable";
            src = cleanGameSource lib ./seraphinas-stable;
            description = "Seraphina's Stable Roblox place file built with Rojo";
          };

          calebsMooseRanch = mkGamePackage {
            inherit pkgs;
            name = "calebs-moose-ranch";
            src = cleanGameSource lib ./calebs-moose-ranch;
            description = "Caleb's Moose Ranch Roblox place file built with Rojo";
          };
        in
        {
          seraphinas-stable = seraphinasStable;
          calebs-moose-ranch = calebsMooseRanch;
          default = seraphinasStable;
        }
      );

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          lib = pkgs.lib;

          seraphinasSrc = cleanGameSource lib ./seraphinas-stable;
          calebsSrc = cleanGameSource lib ./calebs-moose-ranch;

          mkFormatCheck =
            name: src:
            pkgs.runCommand "${name}-format"
              {
                nativeBuildInputs = [ pkgs.stylua ];
              }
              ''
                cp -r ${src} ./project
                chmod -R u+w ./project
                cd ./project
                stylua --check src tests
                touch "$out"
              '';

          mkTestCheck =
            name: src:
            pkgs.runCommand "${name}-tests"
              {
                nativeBuildInputs = [ pkgs.lune ];
              }
              ''
                cp -r ${src} ./project
                chmod -R u+w ./project
                cd ./project
                lune run tests/run.luau
                lune run tests/regression.luau
                if [ -f tests/ui.luau ]; then lune run tests/ui.luau; fi
                touch "$out"
              '';
        in
        {
          # Offline sandbox checks (note: selene std="roblox" fetches its schema online,
          # so full lint including selene is provided via `nix run .#lint` / `nix run .#check`).
          seraphinas-stable-build = self.packages.${system}.seraphinas-stable;
          seraphinas-stable-format = mkFormatCheck "seraphinas-stable" seraphinasSrc;
          seraphinas-stable-tests = mkTestCheck "seraphinas-stable" seraphinasSrc;

          calebs-moose-ranch-build = self.packages.${system}.calebs-moose-ranch;
          calebs-moose-ranch-format = mkFormatCheck "calebs-moose-ranch" calebsSrc;
          calebs-moose-ranch-tests = mkTestCheck "calebs-moose-ranch" calebsSrc;
        }
      );

      apps = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          lib = pkgs.lib;

          seraphinaApps = mkGameApps {
            inherit pkgs system;
            dirName = "seraphinas-stable";
            shortName = "seraphinas";
            displayName = "Seraphina's Stable";
            package = self.packages.${system}.seraphinas-stable;
            serveCmd = "nix run .#serve";
            publishCmd = "nix run .#publish";
          };

          calebApps = mkGameApps {
            inherit pkgs system;
            dirName = "calebs-moose-ranch";
            shortName = "caleb";
            displayName = "Caleb's Moose Ranch";
            package = self.packages.${system}.calebs-moose-ranch;
            serveCmd = "nix run .#caleb-serve";
            publishCmd = "nix run .#caleb-publish";
          };

          checkAllApp = pkgs.writeShellApplication {
            name = "roblox-games-check-all";
            text = ''
              ${lib.getExe seraphinaApps.checkBin}
              ${lib.getExe calebApps.checkBin}
            '';
          };

          studioApps = lib.optionalAttrs (system == "x86_64-linux") {
            studio = {
              type = "app";
              program = lib.getExe (
                pkgs.writeShellApplication {
                  name = "roblox-studio";
                  runtimeInputs = [ pkgs.vinegar ];
                  text = ''
                    exec vinegar "$@"
                  '';
                }
              );
            };
            play = seraphinaApps.play;
            caleb-play = calebApps.play;
          };

          baseApps = {
            build = seraphinaApps.build;
            serve = seraphinaApps.serve;
            test = seraphinaApps.test;
            lint = seraphinaApps.lint;
            check = seraphinaApps.check;
            publish = seraphinaApps.publish;

            caleb-build = calebApps.build;
            caleb-serve = calebApps.serve;
            caleb-test = calebApps.test;
            caleb-lint = calebApps.lint;
            caleb-check = calebApps.check;
            caleb-publish = calebApps.publish;

            check-all = {
              type = "app";
              program = lib.getExe checkAllApp;
            };
          };
        in
        baseApps
        // studioApps
        // {
          default = if system == "x86_64-linux" then studioApps.play else baseApps.build;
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
              echo "roblox-games dev shell ready (Seraphina's Stable & Caleb's Moose Ranch)."
              echo "  nix run .#play          - build & open Seraphina's Stable in Roblox Studio (x86_64-linux)"
              echo "  nix run .#caleb-play    - build & open Caleb's Moose Ranch in Roblox Studio (x86_64-linux)"
              echo "  nix run .#serve         - live-sync Seraphina's Stable with Rojo"
              echo "  nix run .#caleb-serve   - live-sync Caleb's Moose Ranch with Rojo"
              echo "  nix run .#publish       - build & publish Seraphina's Stable via Open Cloud API"
              echo "  nix run .#caleb-publish - build & publish Caleb's Moose Ranch via Open Cloud API"
              echo "  nix run .#check-all     - StyLua + Selene + Lune tests + Rojo build for both games"
              echo "  nix flake check         - offline sandbox format, test & build checks"
            '';
          };
        }
      );
    };
}
