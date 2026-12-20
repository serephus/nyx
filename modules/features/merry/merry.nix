{ den, inputs, ... }: {

  den.aspects.merry-deepseek-apikey = user: {
    provides.to-hosts = {
      nixos = {
        vaultix.secrets."merry-deepseek-apikey-${user}" = {
          file = ./deepseek-api-key.age;
          owner = user;
          mode = "0400";
        };
      };
    };
  };

  den.aspects.merry-opencode-go-apikey = user: {
    provides.to-hosts = {
      nixos = {
        vaultix.secrets."merry-opencode-go-apikey-${user}" = {
          file = ./opencode-go-api-key.age;
          owner = user;
          mode = "0400";
        };
      };
    };
  };

  den.aspects.merry = {
    provides.to-users = { user, ... }: {
      includes = [
        (den.aspects.merry-deepseek-apikey user.userName)
        (den.aspects.merry-opencode-go-apikey user.userName)
      ];

      nixos = {
        preservation.preserveAt."/persist" = {
          users."${user.userName}" = {
            directories = [
              ".local/share/merry"
            ];
          };
        };
      };

      homeManager = { osConfig, pkgs, ... }: {
        imports = [ inputs.merry.homeManagerModules.default ];

        programs.merry = {
          enable = true;
          package = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.merry;

          instructions = ''
            # Global environment and working conventions

            ${builtins.readFile ../opencode/context.md}
          '';

          settings = {
            cli = {
              permission_mode = "auto";
              auto_fallback = "ask";
            };
            skills.roots = [ "skills" ];
            tui.theme.preset = "everforest";
            providers.default = {
              provider = "opencode-go";
              model = "deepseek-v4.1-flash";
            };
          };

          providers.deepseek = {
            displayName = "DeepSeek";
            defaultModel = "deepseek-flash";
            baseUrl = "https://api.deepseek.com/";
            protocol = "chat_completions";
            apiKeyFile = osConfig.vaultix.secrets."merry-deepseek-apikey-${user.userName}".path;
          };
          providers.opencode-go = {
            displayName = "Opencode Go";
            defaultModel = "deepseek-v4.1-flash";
            baseUrl = "https://opencode.ai/inference/go/openai/v1";
            protocol = "chat_completions";
            apiKeyFile = osConfig.vaultix.secrets."merry-opencode-go-apikey-${user.userName}".path;
            # OpenCode inference rejects requests without this routing header.
            # Upstream now supports it natively, so no local patch is needed.
            headers.x-opencode-session = "\${session_id}";
          };
        };
      };
    };
  };
}
