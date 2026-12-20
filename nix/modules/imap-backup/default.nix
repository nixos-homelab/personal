{ inputs, ... }:
{
  homelab.features.imap-backup =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      images = inputs.homelab-shared.lib.images.pinned pkgs ./Dockerfile;
      cfg = config.homelab.imap-backup;
      hllib = inputs.homelab-shared.lib;
      container-utils = inputs.homelab-shared.packages.${pkgs.stdenv.hostPlatform.system}.container-utils;
      envVarName =
        name:
        "IMAP_BACKUP_${
          hllib.k8s.replaceInvalidCharacters "(^[A-Z]|[A-Z0-9])" "_" (lib.strings.toUpper name)
        }";
    in
    {
      imports = [
        inputs.homelab-shared.nixosModules.cluster
        inputs.homelab-monitoring.nixosModules.alloy-contract
        inputs.homelab-monitoring.nixosModules.grafana-contract
        inputs.setup-secrets.nixosModules.default
      ];
      options.homelab.imap-backup = {
        enable = lib.mkEnableOption "imap-backup" // {
          default = true;
        };
        accounts = lib.mkOption {
          description = "Attrset of named accounts to back up";
          type = lib.types.attrsOf (
            lib.types.submodule (
              { name, ... }: {
                options = {
                  username = lib.mkOption {
                    description = "The username of the account";
                    type = lib.types.str;
                    default = name;
                  };
                  localPath = lib.mkOption {
                    description = "Relative path where backups will be saved";
                    type = lib.types.str;
                    default = name;
                  };
                  folders = lib.mkOption {
                    description = "List of folders that have been configured for the Account";
                    type = lib.types.listOf lib.types.str;
                    default = [ ];
                  };
                  mirrorMode = lib.mkEnableOption "mirror mode";
                  server = lib.mkOption {
                    description = "Address of the IMAP server";
                    type = lib.types.str;
                  };
                  multiFetchSize = lib.mkOption {
                    description = "Number of emails to fetch from the IMAP server at a time";
                    type = lib.types.int;
                    default = 1;
                  };
                  status = lib.mkOption {
                    description = "Status of the account";
                    type = lib.types.enum [
                      "active"
                      "archived"
                      "offline"
                    ];
                    default = "active";
                  };
                  extraSettings = lib.mkOption {
                    description = "Additional settings not covered by the current options";
                    type = lib.types.attrsOf lib.types.anything;
                    default = { };
                  };
                };
              }
            )
          );
        };
      };
      config = lib.mkIf cfg.enable {
        homelab.cluster.images = builtins.attrValues images;
        homelab.cluster.backup.volumes.imap-backup.imap-backup = [ "/" ];
        setup-secrets = {
          sources = lib.mapAttrs' (name: _spec: {
            name = (envVarName name);
            value = hllib.setup-secrets.kubeSecretSource pkgs {
              description = "IMAP Password for ${name}";
              namespace = "imap-backup";
              name = "passwords";
              field = envVarName name;
              # The mail account's, typed in on a real machine
              test = "echo test-imap-password";
            };
          }) cfg.accounts;
          # One destination for all accounts: each apply replaces the keys of the one before it
          destinations = [
            (hllib.setup-secrets.kubeSecretDestination pkgs {
              logPrefix = "imap-backup passwords";
              namespace = "imap-backup";
              name = "passwords";
              data = lib.mapAttrs' (
                name: _spec: lib.nameValuePair (envVarName name) (envVarName name)
              ) cfg.accounts;
            })
          ];
        };
        homelab.kubernetes.submodules.instances.imap-backup = {
          submodule = "manifest";
          config = {
            kubernetes.resources = {
              namespaces.imap-backup.metadata.namespace = null;
              persistentVolumeClaims.imap-backup.spec = {
                accessModes = [ "ReadWriteOnce" ];
                resources.requests.storage = "1Gi";
                volumeMode = "Filesystem";
              };
              configMaps.imap-backup = {
                metadata.labels."app.kubernetes.io/name" = "imap-backup";
                data."config.json" = builtins.toJSON {
                  version = "2.2";
                  accounts = lib.mapAttrsToList (
                    name: spec:
                    {
                      username = spec.username;
                      password = "${envVarName name}";
                      status = spec.status;
                      local_path = "/data/${spec.localPath}";
                      folders = spec.folders;
                      mirror_mode = spec.mirrorMode;
                      server = spec.server;
                      multi_fetch_size = spec.multiFetchSize;
                    }
                    // spec.extraSettings
                  ) cfg.accounts;
                  download_strategy = "delay_metadata";
                };
              };
            };
            submodules.instances.imap-backup = {
              submodule = "cronjob";
              args = {
                schedule = lib.mkDefault "10 3 * * *";
                allowEgress = [ "internet" ];
                container = {
                  image = images."ghcr.io/joeyates/imap-backup".ref;
                  imagePullPolicy = "Never";
                  command = [ "imap-backup" ];
                  args = [ "backup" ];
                  volumeMounts = {
                    "/.imap-backup".name = "config-tmp";
                    "/data".name = "data";
                  };
                };
              };
              config.kubernetes.resources.cronJobs.imap-backup.spec.jobTemplate.spec.template.spec = {
                initContainers.render-config = {
                  image = "${container-utils.buildArgs.name}:${container-utils.imageTag}";
                  imagePullPolicy = "Never";
                  args = [
                    ''
                      touch /config-tmp/config.json
                      chmod 600 /config-tmp/config.json
                      conf=$(cat /config/config.json)
                      jq -r '.accounts[] | .password' <<<"$conf" | {
                        i=0
                        while read -r var; do
                          conf=$(jq --argjson idx "$i" --arg pw "''${!var}" '.accounts[$idx].password=$pw' <<<"$conf")
                          : $((i++))
                        done
                        printf "%s\n" "$conf"
                      } >/config-tmp/config.json
                    ''
                  ];
                  envFrom = [ { secretRef.name = "passwords"; } ];
                  securityContext = {
                    allowPrivilegeEscalation = false;
                    readOnlyRootFilesystem = true;
                    capabilities.drop = [ "ALL" ];
                  };
                  volumeMounts = {
                    "/config".name = "config";
                    "/config-tmp".name = "config-tmp";
                  };
                };
                volumes = {
                  config.configMap.name = "imap-backup";
                  config-tmp.emptyDir.medium = "Memory";
                  data.persistentVolumeClaim.claimName = "imap-backup";
                };
              };
            };
          };
        };
      };
    };
}
