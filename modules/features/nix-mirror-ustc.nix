{
  den.aspects.nix-mirror-ustc = {
    nixos =
      let
        url = "https://mirrors.ustc.edu.cn/nix-channels/store";
      in
      {
        nix.settings = {
          # The global substituter order (including this mirror) is defined in
          # modules/cache.nix so it stays in sync with the flake nixConfig.
          trusted-substituters = [ url ];
        };
      };
  };
}
