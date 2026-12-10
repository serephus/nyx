{ inputs, ... }:
{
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
      # Upstream rejects the OpenCode Go session header, but opencode.ai
      # requires it. Keep the input on upstream and carry the header support as
      # a local patch.
      src = pkgs.applyPatches {
        name = "merry-opencode-session-header";
        src = inputs.merry;
        patches = [ ./_patches/merry/opencode-session-header.patch ];
      };

      cargoNix =
        pkgs.callPackage
          (inputs.crate2nix.tools.${system}.generatedCargoNix {
            name = "merry";
            inherit src;
          })
          {
            buildRustCrateForPkgs =
              pkgs':
              pkgs'.buildRustCrate.override {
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
