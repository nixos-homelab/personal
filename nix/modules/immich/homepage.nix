{ inputs, ... }:
{
  homelab.features.immich =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      hllib = inputs.homelab-shared.lib;
    in
    {
      config = lib.mkIf config.homelab.immich.enable (
        lib.mkMerge [
          {
            homelab.homepage = {
              sections.Personal.enable = lib.mkDefault true;
              services.Personal.Immich = {
                enable = lib.mkDefault true;
                icon = "immich.png";
                description = "Photos and Videos";
                href = "https://immich.${config.homelab.workloads.domain}";
                widgets = [
                  {
                    type = "immich";
                    url = "http://immich.immich:2283";
                    key = "{{HOMEPAGE_VAR_IMMICH_API_KEY}}";
                    version = 2;
                  }
                ];
                egress = [ "immich" ];
                secrets.immich-api-key.data.HOMEPAGE_VAR_IMMICH_API_KEY = "IMMICH_API_KEY";
              };
            };
          }
          # Only where the tile is on: the value is stored in the Secret of the homepage namespace, which only the tile uses
          (lib.mkIf
            (config.homelab.homepage.present && config.homelab.homepage.services.Personal.Immich.enable)
            {
              setup-secrets.sources.IMMICH_API_KEY = hllib.setup-secrets.kubeSecretSource pkgs {
                description = "Immich API Key";
                namespace = "homepage";
                name = "immich-api-key";
                field = "HOMEPAGE_VAR_IMMICH_API_KEY";
              };
            }
          )
        ]
      );
    };
}
