{
  den.aspects.pipewire = {
    nixos = { pkgs, ... }: {
      environment.systemPackages = [ pkgs.wiremix ];
      services.pipewire = {
        enable = true;
        alsa.enable = true;

        # Feishu opens the mic when joining a meeting, which makes WirePlumber
        # switch the EDIFIER Z1 Plus from A2DP to HSP/HFP.  The HFP sink is a
        # new route with no stored volume, so without this it gets WirePlumber's
        # default sink volume (0.064 linear = 40% on the cubic scale).
        wireplumber.extraConfig."51-edifier-default-volume" = {
          "monitor.bluez.rules" = [
            {
              matches = [
                { "device.name" = "bluez_card.64_68_76_12_86_3C"; }
              ];
              actions.update-props."device.routes.default-sink-volume" = 1.0;
            }
          ];
        };
      };
    };
  };
}
