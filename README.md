# nixos-homelab-personal

Personal data services on top of [nixos-homelab](https://github.com/nixos-homelab/shared):
photo backup, file sync, and mail backup.

For the full list of module options, see [the documentation](https://nixos-homelab.github.io/personal/), under Options.

## Setup

```nix
{
  inputs = {
    ...
    homelab-personal = {
      url = "github:nixos-homelab/personal";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ...
  };
}
```

A host sets what the [setup of shared](https://github.com/nixos-homelab/shared#setup) names, and the
features of this flake it runs are imported from `inputs.homelab-personal.nixosModules`.

A host that runs immich imports it together with the PostgreSQL and Redis of [storage](https://github.com/nixos-homelab/storage):

```nix
{ inputs, ... }:
{
  imports = [
    inputs.homelab-personal.nixosModules.immich
    inputs.homelab-storage.nixosModules.postgresql
    inputs.homelab-storage.nixosModules.redis
  ];
}
```

- **immich**: asserts that PostgreSQL and Redis are present on the host.

Importing a module turns its workload on; `homelab.<name>.enable = false` turns it off.

## Modules

- **immich**: [Immich](https://immich.app), self-hosted photo and video
  backup.
- **syncthing**: continuous file synchronization between devices.
- **imap-backup**: backs up IMAP mail accounts on a schedule.
- **homepage**: the layout of the Personal section of homepage
  (`homelab.homepage.sections.Personal`), against the homepage contract of
  `homelab-shared`.
