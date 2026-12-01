{ inputs, ... }: {
  flake-file.inputs = {
    nixit = {
      url = "github:serephus/nixit";
      inputs = {
        crate2nix.follows = "crate2nix";
        flake-utils.follows = "flake-utils";
        nixpkgs.follows = "nixpkgs";
        rust-overlay.follows = "rust-overlay";
      };
    };
  };

  flake.githubRepositories.nyx = inputs.nixit.lib.githubRepository {
    owner = "serephus";
    name = "nyx";

    description = "My NixOS configs written from scratch with den.";
    homepage = "https://github.com/serephus/nyx";
    topics = [
      "nix"
      "nix-flake"
      "nixos"
      "nixos-config"
      "nixos-configuration"
    ];
    visibility = "public";

    features = {
      wiki.enable = false;
      issues.enable = true;
      projects.enable = false;
      discussions.enable = false;
    };

    is_template = false;
    is_archived = false;

    pull = {
      merge.enable = true;
      squash.enable = false;
      rebase.enable = false;
      auto_merge = true;
      delete_branch_on_merge = true;
      update_branch = true;
    };

    actions = {
      enable = true;
      policy = "all";
      default_token_permissions = "read";
      allow_pr_approval = false;
    };

    rulesets = {
      main = {
        enforcement = "active";
        conditions.ref_name.include = [ "~DEFAULT_BRANCH" ];
        rules = [
          { type = "deletion"; }
          { type = "non_fast_forward"; }
        ];
      };
      pr = {
        enforcement = "active";
        bypass_actors = [
          {
            actor_id = 10562;
            actor_type = "integration";
            bypass_mode = "exempt";
          }
        ];
        conditions.ref_name.include = [ "~DEFAULT_BRANCH" ];
        rules = [
          {
            type = "required_status_checks";
            parameters = {
              # In-place checks rebase the PR branch before merging, so
              # requiring up-to-date branches is compatible and keeps it honest.
              strict_required_status_checks_policy = true;
              required_status_checks = [
                { "context" = "Nix flake check ubuntu-latest"; }
                { "context" = "Mergify Merge Protections"; integration_id = 10562; }
              ];
            };
          }
        ];
      };
    };
  };
}
