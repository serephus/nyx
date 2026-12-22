{ den, inputs, ... }: {
  den.aspects.truesight =
    let
      truesightPort = 11440;
    in
    {
      includes = [
        (den.aspects.cloudflared "truesight.sereph.us" "http://localhost:${toString truesightPort}")
      ];

      nixos = { config, ... }: {
        imports = [ inputs.truesight.nixosModules.default ];
        vaultix.secrets = {
          truesightSteamApiKey.file = ./steam-api-key.age;
          truesightTelegramBotToken.file = ./telegram-bot-token.age;
          truesightTelegramChatId.file = ./telegram-chat-id.age;
        };

        vaultix.templates.truesightEnv = {
          name = "truesight.env";
          content = "TRUESIGHT_TELEGRAM_CHAT_ID=${config.vaultix.placeholder.truesightTelegramChatId}";
        };

        services.truesight = {
          enable = true;
          steamApiKeysFile = config.vaultix.secrets.truesightSteamApiKey.path;
          patch = {
            name = "7.42";
            start = 1795040000;
          };
          port = truesightPort;
          openFirewall = true;
          collector = {
            pollIntervalMs = 6000;
            minPollIntervalMs = 2000;
            maxPollIntervalMs = 16000;

            # Optional: daily maximum-lag report via a Telegram bot.
            lagReport = {
              enable = true;
              intervalSecs = 86400;
            };
          };
          telegram = {
            botTokenFile = config.vaultix.secrets.truesightTelegramBotToken.path;
            # Dummy value: the real chat id comes from the EnvironmentFile
            # below, which overrides Environment= at exec time. The vaultix
            # placeholder ("{{ <hash> }}") contains spaces, which systemd
            # rejects in Environment=.
            chatId = "0";
          };
          nginx.enable = false;
          environment = {
            HTTPS_PROXY = "http://127.0.0.1:7890";
            NO_PROXY = "api.steampowered.com,steampowered.com,127.0.0.1,localhost";
          };
        };

        systemd.services.truesight.serviceConfig.EnvironmentFile = [
          config.vaultix.templates.truesightEnv.path
        ];

        preservation.preserveAt."/persist" = {
          directories = [
            "/var/lib/truesight"
          ];
        };
      };
    };
}
