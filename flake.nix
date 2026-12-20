{
  description = "NixOS Homelab Personal Data Workloads";
  inputs = {
    systems.url = "github:nix-systems/default-linux";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:denful/import-tree";
    kube-generators.url = "github:farcaller/nix-kube-generators";
    setup-secrets = {
      url = "github:andsens/nixos-setup-secrets";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    homelab-shared = {
      url = "github:nixos-homelab/shared";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-monitoring.follows = "homelab-monitoring";
      inputs.import-tree.follows = "import-tree";
    };
    homelab-storage = {
      url = "github:nixos-homelab/storage";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-shared.follows = "homelab-shared";
      inputs.homelab-monitoring.follows = "homelab-monitoring";
      inputs.docs.follows = "docs";
      inputs.import-tree.follows = "import-tree";
    };
    homelab-monitoring = {
      url = "github:nixos-homelab/monitoring";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.setup-secrets.follows = "setup-secrets";
      inputs.kube-generators.follows = "kube-generators";
      inputs.homelab-shared.follows = "homelab-shared";
      inputs.homelab-storage.follows = "homelab-storage";
      inputs.docs.follows = "docs";
      inputs.import-tree.follows = "import-tree";
    };
    docs = {
      url = "github:andsens/nix-docs";
      inputs.systems.follows = "systems";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
  };
  outputs =
    {
      systems,
      flake-parts,
      nixpkgs,
      ...
    }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } (
      {
        config,
        self,
        inputs,
        lib,
        ...
      }:
      let
        features = lib.attrValues config.homelab.features;
      in
      {
        imports = [
          ./nix/features.nix
          (inputs.import-tree ./nix/modules)
        ];
        systems = import systems;
        perSystem =
          { pkgs, lib, ... }:
          let
            # Every module of this flake on, with the PostgreSQL and Redis that Immich asserts on
            workloads = features ++ [
              inputs.homelab-storage.nixosModules.postgresql
              inputs.homelab-storage.nixosModules.redis
              {
                homelab = {
                  imap-backup.accounts.example = {
                    username = "user@example.org";
                    server = "imap.example.org";
                  };
                };
              }
            ];
            # k3s for the fixture
            shared = [ inputs.homelab-shared.nixosModules.k3s ];
            # The same with Alloy and homepage on
            testModules = workloads ++ [
              inputs.homelab-shared.nixosModules.homepage
              inputs.homelab-monitoring.nixosModules.alloy
              {
                homelab = {
                  # Evaluates the metrics parts of the modules, off with Alloy
                  alloy.enable = true;
                };
              }
            ];
          in
          {
            # One lock node per homelab repo
            checks.flake-lock = inputs.homelab-shared.lib.checks.flakeLock {
              inherit pkgs;
              lockFile = ./flake.lock;
            };
            # Dead Nix code. Pattern names stay: modules take { config, lib, pkgs, ... } whether they use them or not
            checks.deadnix = pkgs.runCommand "deadnix" { nativeBuildInputs = [ pkgs.deadnix ]; } ''
              deadnix --fail --no-lambda-pattern-names ${self}
              touch $out
            '';
            # The PromQL of this flake's alert rules through promtool, with Grafana on to have them
            checks.promql = inputs.homelab-monitoring.lib.alerts.check {
              inherit pkgs;
              config =
                (inputs.nixpkgs.lib.nixosSystem {
                  modules =
                    shared
                    ++ testModules
                    ++ [
                      inputs.homelab-monitoring.nixosModules.grafana
                      inputs.homelab-shared.lib.checks.fixture
                      { nixpkgs.hostPlatform = pkgs.stdenv.hostPlatform.system; }
                      {
                        homelab.alloy.enable = true;
                        homelab.grafana.enable = true;
                      }
                    ];
                }).config;
            };
            # Each workload feature evaluates with k3s and the host modules of shared and of the README, and nothing else
            checks.alone = inputs.homelab-shared.lib.checks.alone {
              inherit pkgs;
              inputs = inputs // {
                homelab-personal = self;
              };
              features = lib.getAttrs [
                "imap-backup"
                "immich"
                "syncthing"
              ] self.nixosModules;
              hosts.immich = ./nix/hosts/immich.nix;
              readme = ./README.md;
            };
            checks.manifests = inputs.homelab-shared.lib.checks.manifests {
              inherit pkgs;
              modules = testModules;
            };
            # The workloads with the contracts of homepage, Alloy, Grafana, Loki and Mimir and none of their implementations
            checks.without-providers = inputs.homelab-monitoring.lib.providers.check {
              inherit pkgs;
              modules = workloads;
            };
            # The parsers of this flake's workloads on their examples, through the pinned Alloy and Loki
            checks.logs = inputs.homelab-monitoring.lib.logs.check {
              inherit pkgs;
              modules = testModules;
            };
            packages = {
              options-docs = inputs.docs.lib.docs.options {
                inherit pkgs;
                modules = features;
                repoPath = toString self;
                repoLinkPrefix = "https://github.com/nixos-homelab/personal/blob/main";
                prefixGroups = {
                  syncthing = [ "homelab.syncthing" ];
                  imap-backup = [ "homelab.imap-backup" ];
                  immich = [ "homelab.immich" ];
                  homepage = [ "homelab.homepage.sections" ];
                };
              };
              manual-docs = inputs.docs.lib.mkdocs.manual {
                inherit pkgs;
                rootDoc = ./README.md;
              };
            };
          };
      }
    );
}
