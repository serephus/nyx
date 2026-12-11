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

      cargoNix =
        pkgs.callPackage
          (inputs.crate2nix.tools.${system}.generatedCargoNix {
            name = "merry";
            src = inputs.merry;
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
      packages.merry = cargoNix.workspaceMembers."merry-cli".build;
    };
}
