{
  den.aspects.alacritty = {
    nixos = { pkgs, ... }: {
      fonts = {
        packages = with pkgs; [
          fira-code
          # new way to add nerd fonts
          nerd-fonts.fira-code
          font-awesome
        ];
      };
    };

    provides.to-users.homeManager = { pkgs, lib, ... }: {
      programs.alacritty = {
        enable = true;
        settings = {
          font = {
            size = 15;
            # this font have no korean or japanese variant?
            # set default fonts for alacritty
            normal.family = "FiraCode Nerd Font Mono";
          };
        };
        theme = "gruvbox_dark";
      };

      # Alacritty has no fallback-font setting and leaves missing glyphs to
      # fontconfig. Without this rule fontconfig picks Noto Sans Mono CJK KR,
      # which renders Han characters with Japanese glyph variants.
      fonts.fontconfig.configFile.alacritty-cjk = {
        enable = true;
        priority = 70;
        # fontconfig checks all <test>s before applying any <edit>, so the
        # generated element order (attributes are sorted, <edit> comes first)
        # still scopes the rule to the FiraCode family.
        settings = {
          match = {
            "@target" = "pattern";
            test = {
              "@qual" = "any";
              "@name" = "family";
              string = "FiraCode Nerd Font Mono";
            };
            edit = {
              "@name" = "family";
              "@mode" = "append";
              "@binding" = "strong";
              string = "Sarasa Term SC";
            };
          };
        };
      };

      wayland.windowManager.hyprland.settings."$terminal" =
        lib.mkOverride 100 "${lib.getExe pkgs.alacritty}";
    };
  };
}
