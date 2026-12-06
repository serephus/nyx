{ den, inputs, ... }: {
  den.aspects.anastome = {
    includes = [
      (den.aspects.cloudflared "anastome.sereph.us" "http://127.0.0.1:8080")
    ];

    nixos = { config, ... }: {
      imports = [ inputs.anastome.nixosModules.default ];

      vaultix.secrets = {
        anastomeAppKey.file = ./anastome-app-key.age;
        anastomeWebhookSecret.file = ./anastome-webhook-secret.age;
      };

      services.anastome = {
        enable = true;
        appId = 6070591;
        privateKeyFile = config.vaultix.secrets.anastomeAppKey.path;
        webhookSecretFile = config.vaultix.secrets.anastomeWebhookSecret.path;
      };
    };
  };
}
