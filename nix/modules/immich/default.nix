{ config, inputs, ... }:
let
  inherit (config.homelab.features) homepage;
in
{
  homelab.features.immich =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      images = inputs.homelab-shared.lib.images.pinned pkgs ./Dockerfile;
      cfg = config.homelab.immich;
    in
    {
      imports = [
        inputs.homelab-shared.nixosModules.cluster
        homepage
        inputs.homelab-monitoring.nixosModules.alloy-contract
        inputs.homelab-monitoring.nixosModules.grafana-contract
        inputs.homelab-shared.nixosModules.homepage-contract
        inputs.homelab-storage.nixosModules.postgresql-contract
        inputs.homelab-storage.nixosModules.redis-contract
        inputs.setup-secrets.nixosModules.default
      ];
      options.homelab.immich = {
        enable = lib.mkEnableOption "Immich" // {
          default = true;
        };
      };
      config = lib.mkIf cfg.enable {
        homelab.cluster.images = builtins.attrValues images;
        assertions = [
          {
            assertion = config.homelab.postgresql.present;
            message = "Immich depends on the PostgreSQL service. Import `homelab-storage.nixosModules.postgresql` and enable it with `homelab.postgresql.enable=true`";
          }
          {
            assertion = config.homelab.redis.present;
            message = "Immich depends on the Redis service. Import `homelab-storage.nixosModules.redis` and enable it with `homelab.redis.enable=true`";
          }
        ];
        homelab.postgresql = {
          databases.immich = {
            backup.enable = lib.mkDefault true;
            setupCommands = [
              "CREATE EXTENSION IF NOT EXISTS vchord CASCADE"
              "CREATE EXTENSION IF NOT EXISTS earthdistance CASCADE"
            ];
          };
          extraSettings = "shared_preload_libraries = 'vchord'";
          image.extensions = [
            "pgvector"
            "vectorchord"
          ];
        };
        homelab.cluster.backup.volumes.immich.immich = [ "/library" ];
        homelab.redis.databases.immich.index = lib.mkDefault 1;
        homelab.kubernetes.submodules.instances.immich = {
          submodule = "workload";
          args = {
            dataPath = "/data";
            ingressPort = 2283;
            ports = {
              web = 2283;
            };
            container = {
              image = images."ghcr.io/immich-app/immich-server".ref;
              imagePullPolicy = "Never";
              env = {
                IMMICH_CONFIG_FILE.value = "/etc/immich/immich-config.json";
                IMMICH_VERSION.value = "v3";
                IMMICH_PORT.value = "2283";
                # Defined before DB_URL, which $(…) needs
                DATABASE_PASSWORD.valueFrom.secretKeyRef = {
                  name = "postgresql-password";
                  key = "password";
                };
                DB_URL.value = "postgresql://immich:$(DATABASE_PASSWORD)@postgresql.postgresql:5432/immich";
                REDIS_HOSTNAME.value = "redis.redis";
                REDIS_DBINDEX.value = toString config.homelab.redis.databases.immich.index;
              };
              # A first start migrates the database, which can outlast the liveness probe on a busy node
              startupProbe = {
                httpGet = {
                  path = "/api/server/ping";
                  port = "web";
                };
                failureThreshold = 30;
              };
              livenessProbe.httpGet = {
                path = "/api/server/ping";
                port = "web";
              };
              readinessProbe.httpGet = {
                path = "/api/server/ping";
                port = "web";
              };
              volumeMounts."/etc/immich".name = "config";
            };
          };
          config.kubernetes.resources = {
            configMaps.immich = {
              metadata.labels."app.kubernetes.io/name" = "immich";
              data."immich-config.json" = builtins.toJSON {
                backup.database.enabled = false;
                newVersionCheck.enabled = false;
              };
            };
            deployments.immich.spec.template.spec.volumes.config.configMap.name = "immich";
          };
        };
      };
    };
}
