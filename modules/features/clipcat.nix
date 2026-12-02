{
  den.aspects.clipcat = {
    nixos = {
      services.clipcat.enable = true;
    };
    provides.to-users = { user, ... }: {
      nixos = {
        preservation.preserveAt."/persist" = {
          users."${user.userName}" = {
            # clipcat keeps its history in
            # $XDG_CACHE_HOME/clipcat/clipcatd-history by default.
            directories = [ ".cache/clipcat" ];
          };
        };
      };
      homeManager = {
        services.clipcat = {
          enable = true;
          daemonSettings = {
            daemonize = false;

            # Track the regular clipboard only. Enabling the primary
            # selection would put every text selection into the history.
            watcher = {
              enable_clipboard = true;
              enable_primary = false;
              enable_secondary = false;
            };
            synchronize_selection_with_clipboard = false;
          };

          # fuzzel is already installed for the Mod+D launcher.
          menuSettings.finder = "fuzzel";
        };

        # graphical-session.target starts its Wanted units in parallel with
        # the compositor. Without this ordering clipcat can start before niri
        # has created its Wayland socket and imported WAYLAND_DISPLAY, so it
        # falls back to X11 and watches an empty clipboard. Ordering it after
        # niri makes it inherit the Wayland environment.
        systemd.user.services.clipcat.Unit.After = [ "niri.service" ];
      };
    };
  };
}
