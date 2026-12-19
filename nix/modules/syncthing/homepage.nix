{ inputs, self, ... }:
{
  lib,
  config,
  ...
}:
{
  imports = [
    inputs.homelab-shared.nixosModules.homepage-contract
    self.nixosModules.homepage
  ];
  config = lib.mkIf config.homelab.syncthing.enable {
    homelab.homepage = {
      sections.Personal.enable = lib.mkDefault true;
      services.Personal.syncthing = {
        enable = lib.mkDefault true;
        icon = "syncthing.png";
        href = "https://syncthing.${config.homelab.workloads.domain}";
        description = "Continuous file synchronization";
      };
    };
  };
}
