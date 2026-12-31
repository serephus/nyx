{ inputs, ... }:
let
  cacheUrl = "https://cache.sereph.us";
  cacheKey = "nyx-cache-1:YUoX1NSTy+W7yWmfsltl1HNCcSSLQRquMZWePB40dt4=";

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
  # Flake-level substituter for builds of this repo (accept-flake-config is on).
  flake-file.nixConfig = {
    extra-substituters = [ cacheUrl ];
    extra-trusted-public-keys = [ cacheKey ];
  };

  # Make the cache available to every host for normal nix commands too.
  den.default.nixos.nix.settings = {
    extra-substituters = [ cacheUrl ];
    extra-trusted-public-keys = [ cacheKey ];
  };

  perSystem =
    { system, ... }:
    {
      packages = customPackages system;
    };
}
