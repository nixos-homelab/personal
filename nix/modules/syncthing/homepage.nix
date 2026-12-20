{
  homelab.features.syncthing =
    {
      lib,
      config,
      ...
    }:
    {
      config = lib.mkIf config.homelab.syncthing.enable {
        homelab.homepage = {
          sections.Personal.enable = lib.mkDefault true;
          services.Personal.Syncthing = {
            enable = lib.mkDefault true;
            icon = "syncthing.png";
            href = "https://syncthing.${config.homelab.workloads.domain}";
            description = "Continuous file synchronization";
          };
        };
      };
    };
}
