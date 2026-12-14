# EAC Flake

Provides [NixOS](https://nixos.org) options to play [Easy Anti-Cheat Linux v2](https://onlineservices.epicgames.com/news/introducing-easy-anti-cheat-linux-v2) games using [CachyOS](https://cachyos.org)'s signed kernel and bootloader.

## Usage

1. Add this flake to your `inputs`:

   ```nix
   eac-flake = {
     url = "git+https://codeberg.org/bogusz/eac-flake?shallow=1";
     inputs.nixpkgs.follows = "nixpkgs";
   };
   ```

   > [!WARNING]
   > The official Nix package doesn't support Git's SHA-256 object format yet ([#9980](https://github.com/NixOS/nix/issues/9980)), which this repo uses. Until fixed, either use [Lix](https://lix.systems/install) 2.97+ or fetch a tarball instead of an input:
   >
   > ```nix
   > let
   >   eac-flake = builtins.fetchTarball {
   >     url = "https://codeberg.org/bogusz/eac-flake/archive/<REPLACE_WITH_COMMIT_SHA>.tar.gz";
   >     sha256 = ""; # fill in after first rebuild
   >   };
   > in
   > ```
   >
   > Use the latest commit SHA (get with `git ls-remote https://codeberg.org/bogusz/eac-flake main`) in the URL. Rebuild, and copy the expected hash from the hash mismatch error into `sha256`.

2. Import the module, allow the unfree `easyanticheat-eos` package, and enable the boot entry creation:

   ```nix
   {
     imports = [
       inputs.eac-flake.nixosModules.default # or `"${eac-flake}/modules"` if using tarball
     ];

     # or use `nixpkgs.config.allowUnfree`
     nixpkgs.config.allowUnfreePredicate = pkg: lib.getName pkg == "easyanticheat-eos";

     boot.eac.enable = true;
   }
   ```

   If you're handling the required boot setup yourself and only want the EAC service, use `services.easyanticheat-eos.enable` instead of `boot.eac.enable` and skip the following steps.

   Boot entry generation requires the [Limine](https://github.com/Limine-Bootloader/Limine) bootloader with `boot.loader.limine.secureBoot.enable` set to `true` and no out-of-tree kernel modules while gaming. Any listed in `boot.extraModulePackages` are left out of the EAC entry as they're not CachyOS-signed. This includes NVIDIA's proprietary or open kernel modules, so NVIDIA GPUs won't work.

3. Set up Secure Boot. EAC v2 requires a key Epic trusts (this flake uses CachyOS's) to be enrolled in your firmware. You also need your own `sbctl` keys: Limine's files are signed with them, and they're what allows CachyOS's key to be added. If you don't have any, the module creates them on the first rebuild (it turns on `boot.loader.limine.secureBoot.autoGenerateKeys` for you). Both need to be enrolled:

   - **No `sbctl` keys yet** (`/var/lib/sbctl/keys` doesn't exist): To enroll during the first rebuild, set `boot.loader.limine.secureBoot.autoEnrollKeys.enable = true` and put your firmware into **Setup Mode** before rebuilding. Your keys are enrolled alongside Microsoft's, your hardware maker's, and CachyOS's. This is only tried once and a failure doesn't stop the rebuild, so watch the rebuild output for `sbctl` errors. Then reboot and check that `sbctl status` shows "Setup Mode" as "Disabled". If it didn't work, use the option below.

   - **Otherwise** (you skipped auto-enroll, it failed, or you already have keys): After rebuilding, run `sudo eac-enroll-keys` ([installed by this flake](modules/boot.nix#L117)). If your keys are already enrolled in the firmware, it only adds CachyOS's key. If the first rebuild created your keys and they weren't auto-enrolled, put your firmware into **Setup Mode** before running it.

   Then turn Secure Boot **on** in your firmware settings if it isn't already.

4. Either reboot and pick the "NixOS (EAC)" entry in the boot menu, or run `sudo eac-reboot` ([installed by this flake](modules/boot.nix#L149)) to restart straight into it. This is your same system, but booted with the signed kernel (with the required security settings) and the EAC service enabled.

5. Once in the entry, protected games should launch with a compatible launcher (e.g. using [Heroic Games Launcher](https://search.nixos.org/packages#show=heroic) or [Epic Games Launcher](https://search.nixos.org/packages#show=epic-games-launcher) from Nixpkgs).

> [!NOTE]
>
> - You can't rebuild and switch while booted into the EAC entry. Either boot in your normal entry and rebuild or use `nixos-rebuild boot` within the EAC entry and reboot.
> - The EAC service (`easyanticheat_eos.socket` and `easyanticheat_eos.service`) only runs in the EAC boot entry and not in your regular boot. The service only starts when a game connects. Before starting, it records the uid of users who can run protected games in `/var/lib/easyanticheat_eos/authorizedusers/`.

### How It Boots

EAC v2 checks the entire boot chain, not just the kernel, so the bootloader has to be CachyOS-signed too. CachyOS doesn't sign Limine, but does sign systemd-boot. Chainloading it from Limine doesn't work, since Limine would still be part of the chain. So the EAC boot entry instead restarts your computer straight into systemd-boot (through its own firmware boot entry), which then starts the EAC kernel.

## Options

Under `boot.eac`:

| Option   | What it does                                        | Default  |
| -------- | --------------------------------------------------- | -------- |
| `enable` | Add the EAC boot entry                              | `false`  |
| `kernel` | `x86_64` or `x86_64-v3`                             | `x86_64` |
| `config` | Extra NixOS options that apply only to the EAC boot | `{ }`    |

Under `services.easyanticheat-eos`:

| Option            | What it does                                | Default          |
| ----------------- | ------------------------------------------- | ---------------- |
| `enable`          | Enable the EAC service                      | `false`          |
| `package`         | The `easyanticheat-eos` package to run      | this flake's     |
| `authorizedUsers` | Users allowed to launch EAC-protected games | all normal users |

## Packages

This flake also provides an overlay. If you want the [packaged binaries](packages/default.nix) in your `pkgs` (e.g. `linuxPackages_cachyos-eac` and `linuxPackages_cachyos-eac-x86_64-v3`), add it to your NixOS configuration:

```nix
{
  nixpkgs.overlays = [
    inputs.eac-flake.overlays.default # or `(final: _: import "${eac-flake}/packages" final)` if using tarball
  ];
}
```

The overlay is optional and not needed for the module options to work.

## Uninstalling

1. Remove the module import and its options (`boot.eac`, `services.easyanticheat-eos`), plus the `allowUnfreePredicate` and overlay if you added them only for this flake.
2. Rebuild and switch from your normal entry. If you're in the EAC entry, use `nixos-rebuild boot` and reboot into your normal entry instead.
3. Clean up by hand what the module left behind:
   - Remove `/var/lib/easyanticheat_eos/`.
   - Delete the `NixOS (EAC)` firmware boot entry: find its number with `efibootmgr`, then run `sudo efibootmgr -b XXXX -B` (e.g. `-b 0005`). Or use your firmware settings.
   - Remove `EFI/nixos-eac/` and `loader/entries/eac.conf` from your EFI partition, and `loader/loader.conf` unless you also use systemd-boot.
   - If you enrolled keys, remove `/var/lib/sbctl/keys/custom/db/cachyos-eac-ca.der` so later `sbctl enroll-keys --custom` runs don't enroll it again. This doesn't remove the certificate from your firmware; do that through your firmware's key management if you want. Don't delete your own sbctl keys or clear all Secure Boot keys.

## Updating

All downloads are locked to exact versions and hashes in [`sources.json`](sources.json), and a [daily workflow](.forgejo/workflows/update.yaml#L5) updates them automatically by running [`update.sh`](update.sh). Older CachyOS packages are fetched from [archive.cachyos.org](https://archive.cachyos.org) if they've been removed from the main mirrors. Epic doesn't offer versioned downloads or an archive, so the EAC binary is pinned by hash only: if Epic replaces it and this repo isn't updated yet, builds that need to download it again fail with a hash mismatch until the next update. If a game asks for to set up the service (cancel the prompt) or your rebuild hits that error for `easyanticheat_eos_setup`, update to this flake's latest commit and rebuild. To update by hand:

```sh
nix run .#update
```

## License

Released under the [MIT License](LICENSE).
