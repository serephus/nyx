{
  flake-file.inputs = {
    nixos-raspberrypi = {
      url = "github:nvmd/nixos-raspberrypi/main";
      # the Pi host is built from the same nixpkgs as every other host
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-compat.follows = "flake-compat";
    };
  };

  # The nixos-raspberrypi binary cache (for the RPi kernel/firmware) is included
  # in the global ordered substituter list in modules/cache.nix.
}
