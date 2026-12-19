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

```nix
{ inputs, ... }:
{
  imports = [ inputs.homelab-personal.nixosModules.immich ];
  config.homelab.immich.enable = true;
}
```

## Modules

- **immich**: [Immich](https://immich.app), self-hosted photo and video
  backup.
- **syncthing**: continuous file synchronization between devices.
- **imap-backup**: backs up IMAP mail accounts on a schedule.
- **homepage**: the layout of the Personal section of homepage
  (`homelab.homepage.sections.Personal`), against the homepage contract of
  `homelab-shared`.
