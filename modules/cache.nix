{ lib, inputs, ... }:
let
  cacheUrl = "https://cache.sereph.us";
  cacheKey = "nyx-cache-1:YUoX1NSTy+W7yWmfsltl1HNCcSSLQRquMZWePB40dt4=";
  ustcUrl = "https://mirrors.ustc.edu.cn/nix-channels/store";
  nixosCacheUrl = "https://cache.nixos.org/";
  nixosCacheKey = "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=";
  raspberryUrl = "https://nixos-raspberrypi.cachix.org";
  raspberryKey = "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI=";

  # Keep this order in both flake nixConfig and every host's nix.settings:
  # cache.sereph.us, USTC mirror, cache.nixos.org, nixos-raspberrypi.
  # Nix orders substituters by priority (lower first), not list order; the
  # URL query overrides the servers' own Priority (USTC/cache.nixos.org use 40).
  substituters = [
    "${cacheUrl}?priority=10"
    "${ustcUrl}?priority=20"
    "${nixosCacheUrl}?priority=30"
    "${raspberryUrl}?priority=40"
  ];
  trustedPublicKeys = [
    cacheKey
    nixosCacheKey
    raspberryKey
  ];

  # Custom flake inputs that aren't re-exported as packages in this flake.
  # merry, vaultix and lanzaboote already have local packages in their modules.
  customPackages = system: {
    anastome = inputs.anastome.packages.${system}.default;
    cocoon = inputs.cocoon.packages.${system}.default;
    komi = inputs.komi.packages.${system}.default;
    nixit = inputs.nixit.packages.${system}.default;
    rustle = inputs.rustle.packages.${system}.default;
    telagent = inputs.telagent.packages.${system}.default;
    truesight = inputs.truesight.packages.${system}.default;
    xmmrpc = inputs.xmmrpc.packages.${system}.default;
  };
in
{
  # Flake-level substituters for builds of this repo (accept-flake-config is on).
  # Use substituters (not extra-substituters) so the order is authoritative.
  flake-file.nixConfig = {
    substituters = substituters;
    extra-trusted-public-keys = trustedPublicKeys;
  };

  # Make the ordered cache list available to every host for normal nix commands too.
  den.default.nixos.nix.settings = {
    substituters = lib.mkForce substituters;
    extra-substituters = lib.mkForce [ ];
    trusted-public-keys = lib.mkForce trustedPublicKeys;
    extra-trusted-public-keys = lib.mkForce [ ];
  };

  perSystem =
    { system, ... }:
    {
      packages = customPackages system;
    };
}
