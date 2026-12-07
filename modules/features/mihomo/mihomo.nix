{
  den.aspects.mihomo = {
    nixos = { config, ... }: {
      vaultix = {
        secrets = {
          kittyUrl.file = ./kitty-url.age;
          sttUrl.file = ./stt-url.age;
          pqjcUrl.file = ./pqjc-url.age;
        };
        templates.mihomoConfig = {
          mode = "0644";
          content =
            let
              mihomoConfig = {
                mixed-port = 7890;
                allow-lan = false;
                bind-address = "127.0.0.1";
                ipv6 = false;
                log-level = "info";
                external-controller = "127.0.0.1:9090";
                mode = "rule";

                dns = {
                  enable = true;
                  ipv6 = false;
                  default-nameserver = [
                    "223.5.5.5"
                    "119.29.29.29"
                  ];
                  nameserver = [
                    "https://223.5.5.5/dns-query"
                    "https://1.12.12.12/dns-query"
                  ];
                };

                geodata-mode = true;
                geo-auto-update = true;
                geo-update-interval = 24;
                geox-url = {
                  geoip = "https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release/geoip.dat";
                  geosite = "https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release/geosite.dat";
                  mmdb = "https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release/country.mmdb";
                };

                proxy-providers = {
                  pqjc = {
                    type = "http";
                    url = config.vaultix.placeholder.pqjcUrl;
                    interval = 7200;
                    path = "./pqjc-nodes.yaml";
                    override.additional-prefix = "[pqjc] ";
                    health-check = {
                      enable = true;
                      url = "https://www.gstatic.com/generate_204";
                      interval = 120;
                      timeout = 5000;
                      lazy = false;
                      expected-status = 204;
                    };
                  };
                  # Telegram-only view of pqjc: the hy2 nodes are fast but hit
                  # "too many open streams" under Telegram's concurrency.
                  pqjc-tg = {
                    type = "http";
                    url = config.vaultix.placeholder.pqjcUrl;
                    interval = 7200;
                    path = "./pqjc-tg-nodes.yaml";
                    override.additional-prefix = "[pqjc-tg] ";
                    exclude-filter = "(?i)hy2";
                    health-check = {
                      enable = true;
                      url = "https://web.telegram.org/";
                      interval = 120;
                      timeout = 5000;
                      lazy = false;
                      expected-status = 200;
                    };
                  };
                  kitty = {
                    type = "http";
                    url = config.vaultix.placeholder.kittyUrl;
                    interval = 7200;
                    path = "./kitty-nodes.yaml";
                    override.additional-prefix = "[kitty] ";
                    health-check = {
                      enable = true;
                      url = "https://www.gstatic.com/generate_204";
                      interval = 120;
                      timeout = 5000;
                      lazy = false;
                      expected-status = 204;
                    };
                  };
                  stt = {
                    type = "http";
                    url = config.vaultix.placeholder.sttUrl;
                    interval = 7200;
                    path = "./stt-nodes.yaml";
                    override.additional-prefix = "[stt] ";
                    health-check = {
                      enable = true;
                      url = "https://www.gstatic.com/generate_204";
                      interval = 120;
                      timeout = 5000;
                      lazy = false;
                      expected-status = 204;
                    };
                  };
                };

                proxy-groups = [
                  {
                    name = "PROXY";
                    type = "select";
                    proxies = [
                      "AUTO"
                      "FALLBACK"
                      "TELEGRAM"
                      "DIRECT"
                    ];
                    use = [
                      "pqjc"
                      "kitty"
                      "stt"
                    ];
                  }
                  {
                    name = "AUTO";
                    type = "url-test";
                    use = [
                      "pqjc"
                      "kitty"
                      "stt"
                    ];
                    url = "https://www.gstatic.com/generate_204";
                    interval = 300;
                    timeout = 5000;
                    tolerance = 100;
                    lazy = false;
                    max-failed-times = 3;
                    expected-status = 204;
                  }
                  {
                    name = "FALLBACK";
                    type = "fallback";
                    use = [
                      "pqjc"
                      "kitty"
                      "stt"
                    ];
                    url = "https://www.gstatic.com/generate_204";
                    interval = 180;
                    timeout = 5000;
                    lazy = false;
                    max-failed-times = 3;
                    expected-status = 204;
                  }
                  {
                    name = "TELEGRAM";
                    type = "url-test";
                    # Telegram uses the hy2-free pqjc view only for now. Once
                    # kitty's metadata nodes are filtered out, kitty can be
                    # added back here as a fallback.
                    use = [ "pqjc-tg" ];
                    url = "https://web.telegram.org/";
                    interval = 180;
                    timeout = 5000;
                    tolerance = 100;
                    lazy = false;
                    max-failed-times = 3;
                    expected-status = 200;
                  }
                ];

                rules = [
                  "DOMAIN,hif-dliq.deepseek.com,PROXY"
                  "GEOSITE,telegram,TELEGRAM"
                  "GEOSITE,cn,DIRECT"
                  # Telegram DCs are dialed as raw IPs, so domain rules never match.
                  "IP-CIDR,91.105.192.0/23,TELEGRAM,no-resolve"
                  "IP-CIDR,91.108.4.0/22,TELEGRAM,no-resolve"
                  "IP-CIDR,91.108.8.0/22,TELEGRAM,no-resolve"
                  "IP-CIDR,91.108.12.0/22,TELEGRAM,no-resolve"
                  "IP-CIDR,91.108.16.0/22,TELEGRAM,no-resolve"
                  "IP-CIDR,91.108.56.0/22,TELEGRAM,no-resolve"
                  "IP-CIDR,95.161.76.100/32,TELEGRAM,no-resolve"
                  "IP-CIDR,149.154.160.0/20,TELEGRAM,no-resolve"
                  "IP-CIDR,185.76.151.0/24,TELEGRAM,no-resolve"
                  "IP-CIDR6,2001:b28:f23d::/48,TELEGRAM,no-resolve"
                  "IP-CIDR6,2001:b28:f23f::/48,TELEGRAM,no-resolve"
                  "IP-CIDR6,2001:67c:4e8::/48,TELEGRAM,no-resolve"
                  "IP-CIDR,10.0.0.0/8,DIRECT"
                  "IP-CIDR,172.16.0.0/12,DIRECT"
                  "IP-CIDR,192.168.0.0/16,DIRECT"
                  "IP-CIDR,127.0.0.0/8,DIRECT"
                  "IP-CIDR,100.64.0.0/10,DIRECT"
                  "IP-CIDR,169.254.0.0/16,DIRECT"
                  "IP-CIDR6,::1/128,DIRECT"
                  "IP-CIDR6,fc00::/7,DIRECT"
                  "IP-CIDR6,fe80::/10,DIRECT"
                  "GEOIP,CN,DIRECT"
                  "MATCH,PROXY"
                ];
              };
            in
            # toYAML actually convert to a json string since json is a subset of yaml
            builtins.toJSON mihomoConfig;
        };
      };
      services.mihomo = {
        enable = true;
        configFile = config.vaultix.templates.mihomoConfig.path;
      };
      preservation.preserveAt."/persist" = {
        directories = [ "/var/lib/private/mihomo" ];
      };
    };
    provides.to-users.homeManager = {
      programs = {
        qutebrowser = {
          keyBindings.normal = {
            "<Ctrl-l>" = "config-cycle content.proxy http://localhost:7890 none";
            "zz" = "hint links spawn yt-dlp -P ~/res/downloads --proxy http://localhost:7890 {hint-url}";
          };
          settings.content.proxy = "http://localhost:7890";
        };
        fish.shellAbbrs.proxy = "http_proxy=http://localhost:7890 https_proxy=http://localhost:7890";
      };
    };
  };
}
