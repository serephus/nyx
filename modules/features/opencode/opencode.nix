{ den, ... }: {
  den.aspects.opencode =
    {
      baselineBun ? false,
    }:
    {
      provides.to-users = { user, ... }: {
        includes = [
          (den.aspects.opencode-go-apikey user.userName)
          (den.aspects.deepseek-apikey user.userName)
          (den.aspects.opencode-server-password user.userName)
        ];

        nixos = { user, ... }: {
          preservation.preserveAt."/persist" = {
            users."${user.userName}" = {
              directories = [
                ".local/share/opencode"
              ];
            };
          };
        };
        homeManager =
          {
            pkgs,
            osConfig,
            lib,
            ...
          }:
          let
            # Bun >= 1.4.0 ships a single Nehalem/SSE4.2 x86_64 binary. Only older
            # bun has a separate -baseline build that avoids AVX2 and runs on
            # pre-Haswell CPUs (e.g. the i5-3427U in the X1 Carbon).
            useBaselineBun =
              baselineBun
              && pkgs.stdenv.hostPlatform.isLinux
              && pkgs.stdenv.hostPlatform.isx86_64
              && lib.versionOlder pkgs.bun.version "1.4.0";

            bun-baseline = pkgs.bun.overrideAttrs (old: {
              pname = "bun-baseline";
              src = pkgs.fetchurl {
                url = "https://github.com/oven-sh/bun/releases/download/bun-v${old.version}/bun-linux-x64-baseline.zip";
                hash = "sha256-nYokKSpwaAkCBdqsCloiP19pc29Sh+N7+I07QDHtx1A=";
              };
              sourceRoot = "bun-linux-x64-baseline";
            });

            opencode-package =
              if useBaselineBun then pkgs.opencode.override { bun = bun-baseline; } else pkgs.opencode;

            # One personal OpenCode API key serves both endpoints: Go requests
            # draw from the subscription allowance, Console requests fall back
            # to the workspace balance at list price.
            opencodeApiKey = "{file:${osConfig.vaultix.secrets."opencode-go-apikey-${user.userName}".path}}";
            deepseekApiKey = "{file:${osConfig.vaultix.secrets."deepseek-apikey-${user.userName}".path}}";

            # OpenCode V2 has no model whitelist, so every catalog model that
            # should not appear in /models is disabled explicitly. Models added
            # to the catalog later are not listed here and will show up until
            # they are added to the matching hidden list.
            curatedConsoleModels = [
              "claude-opus-5-5"
              "claude-sonnet-5-5"
              "gemini-4-neon"
              "gpt-6.1-sol"
              "gpt-6.3-astra"
              "grok-4.7"
              "kimi-k3"
              "mistral-large-4"
              "qwen3.8-max"
            ];
            hiddenConsoleModels = [
              "amazon-ergo-1.0"
              "big-pickle"
              "claude-fable-5"
              "claude-fable-5-1"
              "claude-fable-5-2"
              "claude-haiku-4-5"
              "claude-haiku-5-5"
              "claude-opus-4-5"
              "claude-opus-4-6"
              "claude-opus-4-7"
              "claude-opus-4-8"
              "claude-opus-5"
              "claude-sonnet-4-6"
              "claude-sonnet-5"
              "deepseek-v4-pro"
              "deepseek-v4.1-flash"
              "deepseek-v4.1-flash-free"
              "deepseek-v4.1-flash-ultra-fast"
              "flint-v1.1-free"
              "gemini-3.5-flash"
              "gemini-3.5-flash-lite"
              "gemini-3.6-flash"
              "gemini-3.7-flash"
              "gemini-3.8-flash"
              "gemini-4-argon"
              "gemini-4-carbon"
              "gemini-4-hydrogen"
              "glm-5.3"
              "glm-5.3-flash"
              "gpt-5"
              "gpt-5-codex"
              "gpt-5-nano"
              "gpt-5.1"
              "gpt-5.1-codex"
              "gpt-5.1-codex-max"
              "gpt-5.1-codex-mini"
              "gpt-5.2"
              "gpt-5.2-codex"
              "gpt-5.3-codex"
              "gpt-5.3-codex-spark"
              "gpt-5.4"
              "gpt-5.4-mini"
              "gpt-5.4-nano"
              "gpt-5.4-pro"
              "gpt-5.5"
              "gpt-5.5-pro"
              "gpt-5.6-luna"
              "gpt-5.6-sol"
              "gpt-5.6-terra"
              "gpt-6-astra"
              "gpt-6-luna"
              "gpt-6-sol"
              "gpt-6.2-astra"
              "gpt-6.2-sol"
              "grok-4.5"
              "grok-4.6"
              "grok-build-0.1"
              "hy4-flash-free"
              "iceman-free"
              "kimi-k3.1-pro"
              "mimo-v2.6-flash-free"
              "minimax-m2.5"
              "minimax-m2.7"
              "minimax-m3"
              "muse-ember-1.0"
              "muse-ember-1.1-free"
              "muse-spark-1.2"
              "muse-spark-1.3"
              "muse-wonder-1.0"
              "nemotron-3.5-lightning-free"
              "nemotron-3.5-super-vl-free"
              "qwen3.5-plus"
              "qwen3.6-plus"
              "qwen3.8-flash"
              "qwen3.8-omni-flash"
              "subq-savant-1.4-free"
              "tidepool-alpha-free"
            ];
            curatedGoModels = [
              "claude-haiku-5-5"
              "deepseek-v4.1-flash"
              "gemini-4-argon"
              "glm-5.4"
              "gpt-6-luna"
              "grok-4.7"
              "kimi-k3.1-pro"
              "minimax-m4"
              "qwen4-max"
            ];
            hiddenGoModels = [
              "beam-contributor"
              "deepseek-v4-pro"
              "glm-5.3"
              "glm-5.3-flash"
              "gpt-5.6-luna"
              "hy4"
              "hy4-flash"
              "iceman-contributor-free"
              "kimi-k3"
              "longcat-2.5"
              "mimo-v2.6-flash"
              "mimo-v2.6-pro"
              "minimax-m3"
              "minimax-m3.1-flash"
              "muse-ember-1.1-free"
              "muse-spark-1.2-contributor"
              "muse-spark-1.3-contributor"
              "qwen3.7-plus"
              "qwen3.8-flash"
              "qwen3.8-max"
              "step-5"
              "subq-savant-1.4-free"
            ];
            modelEntries =
              curated: hidden:
              lib.genAttrs curated (_: { })
              // lib.genAttrs hidden (_: {
                disabled = true;
              });
          in
          {
            programs.opencode = {
              enable = true;
              package = opencode-package;
              extraPackages = [ pkgs.uv ];

              # https://opencode.ai/docs/config/
              settings = {
                shell = "bash";
                update = "disable";
                model = "opencode-go/deepseek-v4.1-flash";

                # Local plugin providing a tool to fork the current session into
                # independently prompted child sessions.
                plugins = [ "${./fork-plugin}" ];

                # https://opencode.ai/docs/providers/
                providers = {
                  # Pay-as-you-go Console endpoint (opencode/<model>). Use for
                  # models the Go plan excludes; billed from workspace balance.
                  opencode = {
                    settings.apiKey = opencodeApiKey;

                    # Common frontier models; everything else is disabled.
                    models = modelEntries curatedConsoleModels hiddenConsoleModels;
                  };

                  # Go subscription endpoint (opencode-go/<model>). Bills the
                  # monthly Go allowance instead of the workspace balance.
                  "opencode-go" = {
                    settings.apiKey = opencodeApiKey;

                    models = modelEntries curatedGoModels hiddenGoModels;
                  };

                  deepseek = {
                    settings.apiKey = deepseekApiKey;
                  };
                };

                # Keep /models and /connect to the endpoints above. The last
                # matching statement wins, so broad denies come first. Model
                # visibility comes from the curated/hidden lists above.
                policies = [
                  {
                    action = "provider.use";
                    resource = "*";
                    effect = "deny";
                  }
                  {
                    action = "provider.use";
                    resource = "opencode";
                    effect = "allow";
                  }
                  {
                    action = "provider.use";
                    resource = "opencode-go";
                    effect = "allow";
                  }
                  {
                    action = "provider.use";
                    resource = "deepseek";
                    effect = "allow";
                  }
                  {
                    action = "integration.connect";
                    resource = "*";
                    effect = "deny";
                  }
                  {
                    action = "integration.connect";
                    resource = "opencode";
                    effect = "allow";
                  }
                ];

                # LSP is disabled when omitted, so keep this enabled explicitly.
                lsp = true;
              };

              # https://opencode.ai/v2/docs/cli/config
              cli.theme = {
                name = "everforest";
                mode = "system";
              };

              context = ''
                # Environment

                This machine runs NixOS. Packages and tools are managed by Nix, not
                installed imperatively.

                ## Running commands

                - Do not search `/nix/store`, `/run/current-system`, or other Nix
                  paths for binaries, and do not invoke store paths directly.
                - If a command is not on `PATH`, run it through Nix instead:
                  - `nix run nixpkgs#<package> -- <args>`
                  - `nix shell nixpkgs#<package> -c <command>`
                - For this repository, prefer its flake outputs:
                  - `nix develop` for the development shell
                  - `nix run .#<app>` for project apps
                  - `nix build .#<package>` to build packages
                - If the project has `.envrc`, use `direnv allow` instead of
                  manually exporting paths.
                - Add missing dependencies to `flake.nix` or the dev shell instead
                  of installing them imperatively.
                - There are several flake templates in my NixOS config repo at
                  https://github.com/serephus/nyx(or flake registry `nyx`, or usually
                  ~/dev/nyx locally), you can utilize them to create new project
                  when needed.

                ## General

                - Use `nix search nixpkgs <term>` or `nix eval` to find packages
                  and versions.
                - Prefer declarative configuration changes over imperative ones.
                - `/nix/store` is read-only; never try to modify it.
                - Usually I'm working on this machine as well, and I may start several
                  agents to build things, here is a general and vague rule you should
                  follow before starting CPU/Memory heavy tasks/commands, measure
                  free/available CPU/MEM, don't use more than 1/3 of currently idle
                  CPU capacity or 1/3 of currently available memory. Use your minimal
                  requirement if 1/3 is not enough. The real rule is: don't interfere
                  my work.

                ## Rust

                - Prefer using a public crate (from crates.io) over writing the
                  functionality from scratch when possible. I have several personal
                  preference: redb over sqlite, palc over clap, toml over json/yaml/...
                - Always run `cargo check`, `cargo clippy`, and `cargo test`
                  before committing.

                ## Git

                - Always commit your work.
                - Commits should be self-contained and atomic.
                - Always format commit messages as `<category>: <short description>`
                  (for example, `kernel: restrict sysrq to safe recovery keys`).
                - Don't push or create PR unless explicit told so, use gh over https
                  for both push, PR creation or anything github operations.
              '';
            };
          };
      };
    };
}
