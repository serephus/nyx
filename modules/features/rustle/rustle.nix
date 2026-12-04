{ inputs, ... }: {
  den.aspects.rustle = {
    nixos =
      { config, ... }:
      {
        imports = [ inputs.rustle.nixosModules.default ];

        vaultix.secrets = {
          rustleBotToken.file = ./telegram-bot-token.age;
          rustleChannelId.file = ./telegram-channel-id.age;
        };

        # rustle takes the chat id as a plain option, so render it into a
        # systemd EnvironmentFile: the real value stays in the vaultix secret
        # and is substituted when the secret is deployed.
        vaultix.templates.rustleEnv = {
          name = "rustle.env";
          content = "TELEGRAM_CHAT_ID=${config.vaultix.placeholder.rustleChannelId}";
        };

        services.rustle = {
          enable = true;
          # Required by the module, but the effective value comes from
          # rustleEnv. Use a valid dummy rather than the vaultix placeholder
          # ("{{ <hash> }}"), whose spaces break the generated Environment=.
          chatId = "0";
          botTokenFile = config.vaultix.secrets.rustleBotToken.path;
          proxy = "socks5://localhost:7890";
          limit = 20;
        };

        systemd.services.rustle.serviceConfig.EnvironmentFile = [
          config.vaultix.templates.rustleEnv.path
        ];

        # restart mihomo every morning at 07:55 local time
        systemd.services.mihomo-restart = {
          description = "Restart mihomo";
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${config.systemd.package}/bin/systemctl --no-block restart mihomo.service";
          };
        };

        systemd.timers.mihomo-restart = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "*-*-* 07:55:00";
            Unit = "mihomo-restart.service";
          };
        };
      };
  };
}
