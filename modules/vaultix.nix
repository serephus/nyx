{
  self,
  inputs,
  lib,
  ...
}:
{
  flake-file.inputs.vaultix = {
    url = "github:milieuim/vaultix";
    inputs = {
      flake-parts.follows = "flake-parts";
      nixpkgs.follows = "nixpkgs";
      pre-commit-hooks.follows = "pre-commit-hooks";
    };
  };

  # vaultix flake-level options
  imports = [ inputs.vaultix.flakeModules.default ];

  # Build vaultix with crate2nix instead of the upstream crane derivation,
  # which compiles all dependencies in a single derivation.
  perSystem =
    { system, pkgs, ... }:
    let
      rustPkgs = pkgs.extend inputs.rust-overlay.overlays.default;
      rustBuild = rustPkgs.rust-bin.stable.latest.minimal;

      cargoNix =
        pkgs.callPackage
          (inputs.crate2nix.tools.${system}.generatedCargoNix {
            name = "vaultix";
            src = inputs.vaultix;
          })
          {
            crate2nixConfig.dotCargoConfig = true;
            buildRustCrateForPkgs =
              pkgs':
              let
                buildCrate = pkgs'.buildRustCrate.override {
                  rustc = rustBuild;
                  cargo = rustBuild;
                  defaultCrateOverrides = pkgs'.defaultCrateOverrides // {
                    # loopdev-3 reads CARGO_PKG_RUST_VERSION in its build script and
                    # passes it to bindgen's rust_target. Its Cargo.toml has no
                    # rust-version, so crate2nix leaves the variable empty and
                    # bindgen rejects it.
                    loopdev-3 = attrs: {
                      rust-version = "1.85";
                      nativeBuildInputs = (attrs.nativeBuildInputs or [ ]) ++ [ pkgs'.rustPlatform.bindgenHook ];
                    };
                  };
                };
              in
              # Upstream .cargo/config.toml selects mold via rustflags.
              crate:
              buildCrate (
                crate
                // {
                  nativeBuildInputs = (crate.nativeBuildInputs or [ ]) ++ [ pkgs'.mold ];
                }
              );
          };
    in
    {
      packages.vaultix = cargoNix.rootCrate.build;

      # this make it easier to call renc
      # nix run .#seal => nix run .#vaultix.app.<system>.renc
      # Build the wrappers with our crate2nix package instead of the upstream
      # crane-built one.
      apps =
        let
          vaultixPackage = inputs.self.packages.${system}.vaultix;
          appArgs = {
            inherit (self.vaultix)
              nodes
              identity
              extraRecipients
              cache
              extraPackages
              pinentryPackage
              ;
            inherit pkgs lib;
            package = vaultixPackage;
          };
        in
        {
          seal = {
            type = "app";
            meta.description = "Shortcut to re-encrypt all vaultix secrets.";
            program = lib.getExe (import "${inputs.vaultix}/apps/renc.nix" appArgs);
          };
          edit = {
            type = "app";
            meta.description = "Shortcut to edit the specified vaultix secret.";
            program = lib.getExe (import "${inputs.vaultix}/apps/edit.nix" appArgs);
          };
        };
    };

  # vaultix flake-level config: identities and node mappings
  flake.vaultix = {
    nodes = {
      # minimal does not have any secrets
      inherit (inputs.self.nixosConfigurations)
        nyx
        x1c
        nova
        vex
        aly
        rpi
        ;
    };
    # YubiKey identity used ONLY for re-encryption (nix run .#seal).
    # Target hosts decrypt with their SSH host key (see the aspect below).
    # This is an age-plugin-yubikey stub, but it still shouldn't be published;
    # rotate it if the repo is ever mirrored.
    identity = "${../secrets/age-yubikey-identity-af10df80.txt}";
    # backup extra recipients
    extraRecipients = [ "age1yubikey1qgqgeuzz7qak8fxs6nef2nwdznfeyedr5f42htcdpz6j0pjk7vu97mqmcd9" ];
  };

  # parameterized vaultix aspect, takes the public key as parameter
  den.aspects.vaultix = key: {
    nixos = { pkgs, ... }: {
      imports = [ inputs.vaultix.nixosModules.default ];
      # Use our crate2nix build instead of the upstream crane package.
      vaultix.package = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.vaultix;
      # vaultix requires userborn or sysusers
      # systemd.sysusers only spawn system users
      services.userborn.enable = true;
      vaultix.settings.hostPubkey = key;
      # pass self here to avoid pass specialArgs
      vaultix.settings.flake = self;
    };
  };
}
