{
  den.aspects.niri =
    {
      outputs ? [ ],
    }:
    {
      nixos = { pkgs, ... }: {
        programs.niri.enable = true;

        # niri auto-spawns xwayland-satellite on demand for X11 clients.
        environment.systemPackages = [ pkgs.xwayland-satellite ];
      };
      provides.to-users = {
        homeManager = { lib, ... }: {
          wayland.windowManager.niri = {
            enable = true;
            # niri itself, its systemd units, xwayland-satellite and the portals
            # are provided at the NixOS level by programs.niri.
            package = null;
            systemd.enable = false;
            xwaylandSatellitePackage = null;
            portalPackage = null;

            settings = {
              input = {
                keyboard.numlock = { };
                touchpad.tap = { };
              };

              cursor.xcursor-size = 24;

              xwayland-satellite.path = "xwayland-satellite";

              layout = {
                gaps = 2;
                struts = {
                  left = 2;
                  right = 2;
                  top = 2;
                  bottom = 2;
                };

                center-focused-column = "never";

                preset-column-widths._children = [
                  { proportion = 0.33333; }
                  { proportion = 0.5; }
                  { proportion = 0.66667; }
                ];

                default-column-width.proportion = 0.7;

                focus-ring = {
                  width = 4;
                  active-color = "#7fc8ff";
                  inactive-color = "#505050";
                };

                border = {
                  off = { };
                  width = 4;
                  active-color = "#ffc87f";
                  inactive-color = "#505050";
                  urgent-color = "#9b0000";
                };

                shadow = {
                  softness = 30;
                  spread = 5;
                  offset._props = {
                    x = 0;
                    y = 5;
                  };
                  color = "#0007";
                };

                background-color = "transparent";
              };

              hotkey-overlay.skip-at-startup = { };

              prefer-no-csd = { };

              screenshot-path = "~/res/images/screenshots/%Y-%m-%d_%H-%M-%S.png";

              layer-rule = {
                match._props.namespace = "^wpaperd";
                place-within-backdrop = true;
              };

              _children = outputs ++ [
                {
                  window-rule = {
                    match._props = {
                      app-id = "firefox$";
                      title = "^Picture-in-Picture$";
                    };
                    open-floating = true;
                  };
                }
                {
                  window-rule = {
                    geometry-corner-radius = 2;
                    clip-to-geometry = true;
                  };
                }
                {
                  window-rule = {
                    match._props.is-active = false;
                    opacity = 0.94;
                  };
                }
              ];

              binds = {
                "Mod+Shift+Slash" = {
                  show-hotkey-overlay = { };
                };
                "Mod+Return" = {
                  _props.hotkey-overlay-title = "Open a Terminal: alacritty";
                  spawn = [ "alacritty" ];
                };
                "Mod+D" = {
                  _props.hotkey-overlay-title = "Run an Application: fuzzel";
                  spawn = [ "fuzzel" ];
                };
                "Mod+L" = {
                  _props.hotkey-overlay-title = "Lock the Screen: hyprlock";
                  spawn = [ "hyprlock" ];
                };
                "Mod+V" = {
                  _props.hotkey-overlay-title = "Clipboard History: clipcat";
                  spawn = [
                    "clipcat-menu"
                    "insert"
                  ];
                };
                "Mod+Q" = {
                  _props.repeat = false;
                  close-window = { };
                };
                "Mod+Shift+E" = {
                  quit = { };
                };
                "Ctrl+Alt+Delete" = {
                  quit = { };
                };
                "Mod+Escape" = {
                  _props.allow-inhibiting = false;
                  toggle-keyboard-shortcuts-inhibit = { };
                };

                "Mod+O" = {
                  _props.repeat = false;
                  toggle-overview = { };
                };

                "Mod+Left" = {
                  focus-column-left = { };
                };
                "Mod+Right" = {
                  focus-column-right = { };
                };
                "Mod+Down" = {
                  focus-workspace-down = { };
                };
                "Mod+Up" = {
                  focus-workspace-up = { };
                };
                "Mod+Home" = {
                  focus-column-first = { };
                };
                "Mod+End" = {
                  focus-column-last = { };
                };

                "Mod+Ctrl+Left" = {
                  move-column-left = { };
                };
                "Mod+Ctrl+Right" = {
                  move-column-right = { };
                };
                "Mod+Ctrl+Down" = {
                  move-column-to-workspace-down = { };
                };
                "Mod+Ctrl+Up" = {
                  move-column-to-workspace-up = { };
                };
                "Mod+Ctrl+Home" = {
                  move-column-to-first = { };
                };
                "Mod+Ctrl+End" = {
                  move-column-to-last = { };
                };

                "Mod+Shift+Left" = {
                  focus-monitor-left = { };
                };
                "Mod+Shift+Right" = {
                  focus-monitor-right = { };
                };
                "Mod+Shift+Down" = {
                  focus-monitor-down = { };
                };
                "Mod+Shift+Up" = {
                  focus-monitor-up = { };
                };

                "Mod+Shift+Ctrl+Left" = {
                  move-column-to-monitor-left = { };
                };
                "Mod+Shift+Ctrl+Right" = {
                  move-column-to-monitor-right = { };
                };
                "Mod+Shift+Ctrl+Down" = {
                  move-column-to-monitor-down = { };
                };
                "Mod+Shift+Ctrl+Up" = {
                  move-column-to-monitor-up = { };
                };

                "Mod+Page_Down" = {
                  focus-workspace-down = { };
                };
                "Mod+Page_Up" = {
                  focus-workspace-up = { };
                };
                "Mod+U" = {
                  focus-workspace-down = { };
                };
                "Mod+I" = {
                  focus-workspace-up = { };
                };
                "Mod+Ctrl+Page_Down" = {
                  move-column-to-workspace-down = { };
                };
                "Mod+Ctrl+Page_Up" = {
                  move-column-to-workspace-up = { };
                };
                "Mod+Ctrl+U" = {
                  move-column-to-workspace-down = { };
                };
                "Mod+Ctrl+I" = {
                  move-column-to-workspace-up = { };
                };
                "Mod+Shift+Page_Down" = {
                  move-workspace-down = { };
                };
                "Mod+Shift+Page_Up" = {
                  move-workspace-up = { };
                };
                "Mod+Shift+U" = {
                  move-workspace-down = { };
                };
                "Mod+Shift+I" = {
                  move-workspace-up = { };
                };
                "Mod+Tab" = {
                  focus-workspace-previous = { };
                };

                "Mod+1" = {
                  focus-workspace = 1;
                };
                "Mod+2" = {
                  focus-workspace = 2;
                };
                "Mod+3" = {
                  focus-workspace = 3;
                };
                "Mod+4" = {
                  focus-workspace = 4;
                };
                "Mod+5" = {
                  focus-workspace = 5;
                };
                "Mod+6" = {
                  focus-workspace = 6;
                };
                "Mod+7" = {
                  focus-workspace = 7;
                };
                "Mod+8" = {
                  focus-workspace = 8;
                };
                "Mod+9" = {
                  focus-workspace = 9;
                };

                "Mod+Shift+1" = {
                  move-column-to-workspace = 1;
                };
                "Mod+Shift+2" = {
                  move-column-to-workspace = 2;
                };
                "Mod+Shift+3" = {
                  move-column-to-workspace = 3;
                };
                "Mod+Shift+4" = {
                  move-column-to-workspace = 4;
                };
                "Mod+Shift+5" = {
                  move-column-to-workspace = 5;
                };
                "Mod+Shift+6" = {
                  move-column-to-workspace = 6;
                };
                "Mod+Shift+7" = {
                  move-column-to-workspace = 7;
                };
                "Mod+Shift+8" = {
                  move-column-to-workspace = 8;
                };
                "Mod+Shift+9" = {
                  move-column-to-workspace = 9;
                };

                "Mod+BracketLeft" = {
                  consume-or-expel-window-left = { };
                };
                "Mod+BracketRight" = {
                  consume-or-expel-window-right = { };
                };
                "Mod+Comma" = {
                  consume-window-into-column = { };
                };
                "Mod+Period" = {
                  expel-window-from-column = { };
                };
                "Mod+R" = {
                  switch-preset-column-width = { };
                };
                "Mod+Shift+R" = {
                  switch-preset-column-width-back = { };
                };
                "Mod+Ctrl+Shift+R" = {
                  switch-preset-window-height = { };
                };
                "Mod+Ctrl+R" = {
                  reset-window-height = { };
                };
                "Mod+Ctrl+F" = {
                  expand-column-to-available-width = { };
                };
                "Mod+C" = {
                  center-column = { };
                };
                "Mod+Ctrl+C" = {
                  center-visible-columns = { };
                };
                "Mod+W" = {
                  toggle-column-tabbed-display = { };
                };

                "Mod+Minus" = {
                  set-column-width = "-10%";
                };
                "Mod+Equal" = {
                  set-column-width = "+10%";
                };
                "Mod+Shift+Minus" = {
                  set-window-height = "-10%";
                };
                "Mod+Shift+Equal" = {
                  set-window-height = "+10%";
                };

                "Mod+F" = {
                  fullscreen-window = { };
                };
                "Mod+Shift+F" = {
                  maximize-column = { };
                };
                "Mod+Space" = {
                  toggle-window-floating = { };
                };
                "Mod+Shift+Space" = {
                  switch-focus-between-floating-and-tiling = { };
                };

                "Print" = {
                  screenshot = { };
                };
                "Mod+S" = {
                  screenshot = { };
                };
                "Mod+Shift+S" = {
                  screenshot-screen = { };
                };
                "Ctrl+Print" = {
                  screenshot-screen = { };
                };
                "Alt+Print" = {
                  screenshot-window = { };
                };

                "Mod+Shift+P" = {
                  power-off-monitors = { };
                };
              };
            };
          };

          programs.waybar = {
            settings.main = {
              # niri modules layer after the base waybar config; don't enable
              # the Hyprland aspect at the same time.
              modules-left = lib.mkOrder 102 [
                "niri/workspaces"
                "niri/window"
              ];
            };
            style = lib.mkAfter ''
              * {
                font-size: 16px;
              }
              window#waybar {
                min-height: 24px;
              }
              #workspaces button {
                /* Override Adwaita's 16px button min-width: niri/workspaces
                   left-packs its label, so the extra width would otherwise end
                   up on the right and shift the underline off the numeral. */
                min-width: 0;
                padding: 1px 6px;
              }
              #workspaces button.active {
                border-bottom: 2px solid #d65d0e;
              }
            '';
          };
        };
      };
    };
}
