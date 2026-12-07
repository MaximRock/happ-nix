Happ __VERSION__ packaged for NixOS as a standalone flake.

## Included

- Official Happ Linux x86_64 `.deb` repacked with its bundled Qt libraries.
- `nixosModules.default`: installs Happ, the root `happd` service and the
  `/var/lib/dbus/machine-id` symlink required for HWID.
- Optional TUN mode: `services.happ.tunMode.enable` (TUN module, loose
  reverse-path filter, trusted interface).
- `forceXwayland` and `forceSoftwareRendering` options for wlroots and VM
  setups.
- Flake outputs `packages`, `overlay`, `checks`, GitHub Actions CI and a weekly
  stable update workflow.

## Install as a NixOS module

Add the flake input:

```nix
{
  inputs.happ-nix.url = "github:__REPO__/happ-__VERSION__";
  inputs.happ-nix.inputs.nixpkgs.follows = "nixpkgs";
}
```

Import `happ-nix.nixosModules.default` and enable the service:

```nix
services.happ.enable = true;
services.happ.tunMode.enable = true;
services.happ.forceXwayland = true;
```

See the README for full flake wiring and options.

## Package only

```sh
nix build github:__REPO__/happ-__VERSION__
./result/bin/happ
```

## Verified

- `nix build .#happ --no-link` passes for commit `__COMMIT__`.
- CI: https://github.com/__REPO__/actions

## Notes

- Unofficial packaging; not affiliated with the Happ project.
- Bundled Happ binaries are proprietary; the packaging code and module are
  GPL-3.0.
- `x86_64-linux` only.
- Only one `happd` can run at a time (`/tmp/happd.sock` and the TUN interface).

## Links

- Repository and README: https://github.com/__REPO__#readme
- All releases: https://github.com/__REPO__/releases
- Upstream Happ __VERSION__: https://github.com/Happ-proxy/happ-desktop/releases/tag/__VERSION__
