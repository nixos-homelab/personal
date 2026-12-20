{ inputs, ... }:
{
  imports = [
    inputs.homelab-personal.nixosModules.immich
    inputs.homelab-storage.nixosModules.postgresql
    inputs.homelab-storage.nixosModules.redis
  ];
}
