{ inputs, ... }: {
  flake-file.inputs.merry = {
    url = "github:locez/merry";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # Build merry from the pinned upstream source with crate2nix instead of the
  # upstream `buildRustPackage` derivation, then use it for the home-manager
  # module below.
  perSystem =
    { system, pkgs, ... }:
    let
      rustPkgs = pkgs.extend inputs.rust-overlay.overlays.default;
      rustBuild = rustPkgs.rust-bin.stable.latest.minimal;

      cargoToml = builtins.fromTOML (builtins.readFile "${inputs.merry}/Cargo.toml");

      # The `web` feature of merry-cli embeds the local Web trajectory viewer.
      # Build the frontend and place it where merry-web's build.rs looks for
      # packaged builds (crates/merry-web/dist).
      merry-web-ui = pkgs.buildNpmPackage {
        pname = "merry-web-ui";
        inherit (cargoToml.workspace.package) version;

        src = inputs.merry;

        npmDeps = pkgs.fetchNpmDeps {
          name = "merry-web-ui-npm-deps";
          src = "${inputs.merry}/web";
          hash = "sha256-fqjjoPkvoRwqhexZ5WKg3Iqetk4eccWnVisGZtC2Rno=";
        };

        npmRoot = "web";

        buildPhase = ''
          runHook preBuild
          pushd web
          npm run build
          popd
          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          mkdir -p "$out"
          cp -r web/dist "$out/dist"
          runHook postInstall
        '';
      };

      merrySrc = pkgs.runCommand "merry-src" { } ''
        mkdir -p $out
        cp -r ${inputs.merry}/. $out/
        chmod -R u+w $out
        mkdir -p $out/crates/merry-web/dist
        cp -r ${merry-web-ui}/dist/. $out/crates/merry-web/dist/
      '';

      cargoNix =
        pkgs.callPackage
          (inputs.crate2nix.tools.${system}.generatedCargoNix {
            name = "merry";
            src = merrySrc;
          })
          {
            buildRustCrateForPkgs =
              pkgs':
              pkgs'.buildRustCrate.override {
                rustc = rustBuild;
                cargo = rustBuild;
                defaultCrateOverrides = pkgs'.defaultCrateOverrides // {
                  onig_sys = attrs: {
                    nativeBuildInputs = (attrs.nativeBuildInputs or [ ]) ++ [ pkgs'.pkg-config ];
                    buildInputs = (attrs.buildInputs or [ ]) ++ [ pkgs'.oniguruma ];
                  };
                  wayland-sys = attrs: {
                    nativeBuildInputs = (attrs.nativeBuildInputs or [ ]) ++ [ pkgs'.pkg-config ];
                    buildInputs = (attrs.buildInputs or [ ]) ++ [ pkgs'.wayland ];
                  };
                  # rmcp embeds env!("CARGO_CRATE_NAME"), which cargo sets but
                  # buildRustCrate does not.
                  rmcp = attrs: {
                    CARGO_CRATE_NAME = "rmcp";
                  };
                };
              };
          };
    in
    {
      packages.merry = cargoNix.workspaceMembers."merry-cli".build.override {
        features = [
          "default"
          "web"
        ];
      };
    };
}
