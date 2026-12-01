{
  # OpenCode V2 always requires server auth, so pin the password instead of
  # letting each `opencode serve` start generate a new one. The template renders
  # a systemd EnvironmentFile (`OPENCODE_PASSWORD=...`) without putting the
  # secret in the Nix store.
  den.aspects.opencode-server-password = user: {
    provides.to-hosts = {
      nixos = { config, ... }: {
        vaultix.secrets."opencode-server-password-${user}" = {
          file = ./opencode-server-password.age;
          owner = user;
          mode = "0400";
        };

        vaultix.templates."opencode-web-env-${user}" = {
          name = "opencode-web-${user}.env";
          # The consumer is a systemd user unit, which loads the file as the
          # user; the root:root default would make systemd fail the unit with
          # `Result: resources`.
          owner = user;
          content = "OPENCODE_PASSWORD=${config.vaultix.placeholder."opencode-server-password-${user}"}";
        };
      };
    };
  };
}
