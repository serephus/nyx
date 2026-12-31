{ lib, inputs, ... }: {
  flake-file.inputs.lanzaboote = {
    url = "github:nix-community/lanzaboote";
    inputs = {
      crane.follows = "vaultix/crane";
      nixpkgs.follows = "nixpkgs";
      pre-commit.follows = "pre-commit-hooks";
      rust-overlay.follows = "rust-overlay";
    };
  };

  # Build lanzaboote with crate2nix instead of the upstream crane derivation,
  # which compiles all dependencies in a single derivation. The UEFI stub needs
  # its own target and a toolchain that ships the UEFI targets, so the crate2nix
  # package set is adjusted to cross-compile just that workspace.
  perSystem =
    { system, pkgs, ... }:
    let
      rustPkgs = pkgs.extend inputs.rust-overlay.overlays.default;
      rustBuild = rustPkgs.rust-bin.stable.latest.minimal;
      toolchain = rustPkgs.rust-bin.fromRustupToolchainFile "${inputs.lanzaboote}/rust/uefi/rust-toolchain.toml";

      uefiTarget = "${pkgs.stdenv.hostPlatform.qemuArch}-unknown-uefi";
      base = pkgs.stdenv.hostPlatform;
      uefiHostPlatform = base // {
        config = uefiTarget;
        system = uefiTarget;
        rust = base.rust // {
          rustcTarget = uefiTarget;
          rustcTargetSpec = uefiTarget;
          cargoEnvVarTarget = lib.toUpper (lib.replaceStrings [ "-" ] [ "_" ] uefiTarget);
          cargoShortTarget = uefiTarget;
          isNoStdTarget = true;
          platform = base.rust.platform // {
            os = "uefi";
            env = "";
            target-family = [ ];
          };
        };
        parsed = base.parsed // {
          kernel = base.parsed.kernel // {
            name = "uefi";
          };
        };
        extensions = base.extensions // {
          executable = ".efi";
          library = ".a";
        };
      };
      # The UEFI target uses rust-lld from the toolchain; there is no C compiler.
      stdenv-uefi = (pkgs.stdenv.override { hostPlatform = uefiHostPlatform; }) // {
        hasCC = false;
      };
      pkgs-uefi = pkgs // {
        stdenv = stdenv-uefi;
      };

      buildRustCrateForPkgs =
        p:
        p.buildRustCrate.override {
          stdenv = p.stdenv;
          rustc = toolchain;
          cargo = toolchain;
        };

      stubNix =
        pkgs.callPackage
          (inputs.crate2nix.tools.${system}.generatedCargoNix {
            name = "lanzaboote-uefi";
            src = "${inputs.lanzaboote}/rust/uefi";
          })
          {
            pkgs = pkgs-uefi;
            stdenv = stdenv-uefi;
            inherit buildRustCrateForPkgs;
            crate2nixConfig.dotCargoConfig = {
              build.rustflags = [
                "-C"
                "link-args=/Brepro"
              ];
            };
          };
      # The PDB debug file embeds absolute paths into the Rust toolchain and
      # crate2nix dependency outputs, which drags the entire UEFI toolchain
      # and crate build closure into lanzaboote's runtime closure (and thus
      # into the binary cache). Only the .efi is needed at runtime.
      stub = (stubNix.workspaceMembers."lanzaboote_stub".build).overrideAttrs (old: {
        postInstall = (old.postInstall or "") + ''
          rm -f "$out"/bin/*.pdb
        '';
      });

      toolNix =
        pkgs.callPackage
          (inputs.crate2nix.tools.${system}.generatedCargoNix {
            name = "lanzaboote-tool";
            src = "${inputs.lanzaboote}/rust/tool";
          })
          {
            buildRustCrateForPkgs =
              p:
              p.buildRustCrate.override {
                rustc = rustBuild;
                cargo = rustBuild;
              };
          };
    in
    {
      packages.lanzaboote = (toolNix.workspaceMembers."lzbt-systemd".build).overrideAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.makeWrapper ];
        postInstall = (old.postInstall or "") + ''
          makeWrapper $out/bin/lzbt-systemd $out/bin/lzbt \
            --prefix PATH : ${
              lib.makeBinPath [
                pkgs.binutils-unwrapped
                pkgs.sbsigntool
              ]
            } \
            --set LANZABOOTE_STUB ${stub}/bin/lanzaboote_stub.efi
        '';
        meta = (old.meta or { }) // {
          mainProgram = "lzbt";
        };
      });
    };

  den.aspects.lanzaboote =
    {
      secureboot ? true,
      autoReboot ? true,
    }:
    {
      nixos = { pkgs, config, ... }: {
        imports = [
          inputs.lanzaboote.nixosModules.lanzaboote
          # make sure the preservation option exists for the pkiBundle below
          inputs.preservation.nixosModules.preservation
        ];

        environment.systemPackages = [
          # For debugging and troubleshooting Secure Boot.
          pkgs.sbctl
        ];

        # Lanzaboote currently replaces the systemd-boot module.
        boot.loader.systemd-boot.enable = lib.mkForce (!secureboot);

        # TODO: use yubikey once lanzaboote supported?
        boot.lanzaboote = {
          enable = secureboot;
          # Use our crate2nix build instead of the upstream crane package.
          package = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.lanzaboote;
          pkiBundle = "/var/lib/sbctl";
          configurationLimit = 8;
          # with these options we only need minimal intervention
          autoGenerateKeys.enable = true;
          autoEnrollKeys = {
            inherit autoReboot;
            enable = true;
          };
        };

        preservation.preserveAt."/persist" = {
          directories = [ config.boot.lanzaboote.pkiBundle ];
        };
      };
    };
}
