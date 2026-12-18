# EAC Flake

Provides [NixOS](https://nixos.org) options to play [Easy Anti-Cheat Linux v2](https://onlineservices.epicgames.com/news/introducing-easy-anti-cheat-linux-v2) games using [CachyOS](https://cachyos.org)'s signed kernel.

## Usage

> [!WARNING]
> The official Nix package doesn't support Git's SHA-256 object format yet ([#9980](https://github.com/NixOS/nix/issues/9980)), which this repo uses. For now, it is easiest to switch to [Lix 2.97-pre](https://search.nixos.org/packages#show=lixPackageSets.git.lix) (where this is fixed) by setting `nix.package = pkgs.lixPackageSets.git.lix;` and rebuilding before continuing.

1. Add this flake to your `inputs`:

   ```nix
   eac-flake = {
     url = "git+https://codeberg.org/bogusz/eac-flake?shallow=1";
     inputs.nixpkgs.follows = "nixpkgs";
   };
   ```

2. Import the module, allow the unfree `easyanticheat-eos` package, and enable the boot entry creation:

   ```nix
   {
     imports = [ inputs.eac-flake.nixosModules.default ];

     nixpkgs.config.allowUnfreePackages = [ "easyanticheat-eos" ];

     boot.eac.enable = true;
   }
   ```

   Boot entry generation requires the [Limine](https://github.com/Limine-Bootloader/Limine) bootloader with `boot.loader.limine.secureBoot.enable` set to `true`. Kernel modules from `boot.extraModulePackages` aren't available in the EAC entry. This includes the NVIDIA driver's proprietary or open kernel modules.

   If you're handling the required boot setup yourself and only want the EAC service, use `services.easyanticheat-eos.enable` instead of `boot.eac.enable` and skip the following steps.

3. Set up Secure Boot. Both CachyOS's key and your own `sbctl` keys need to be enrolled in your firmware. If you don't have `sbctl` keys, the module creates them on the first rebuild.

   - **No `sbctl` keys yet** (`/var/lib/sbctl/keys` doesn't exist): To enroll during the first rebuild, set `boot.loader.limine.secureBoot.autoEnrollKeys.enable = true` and put your firmware into **Setup Mode** before rebuilding. Your keys are enrolled alongside Microsoft's, your hardware maker's, and CachyOS's. This is only tried once and a failure doesn't stop the rebuild, so watch the rebuild output for `sbctl` errors. Then reboot and check that `sbctl status` shows "Setup Mode" as "Disabled". If it didn't work, use the option below.

   - **Otherwise** (you skipped auto-enroll, it failed, or you already have keys): After rebuilding, run `sudo eac-enroll-keys` ([installed by this flake](modules/boot.nix#L183)). If your keys are already enrolled in the firmware, it only adds CachyOS's key. If the first rebuild created your keys and they weren't auto-enrolled, put your firmware into **Setup Mode** before running it.

4. Either reboot and pick the "NixOS (EAC)" entry in the boot menu, or run `sudo eac-reboot` ([installed by this flake](modules/boot.nix#L144)) to restart straight into it.

5. Once in the entry, protected games should launch with a compatible launcher (e.g. using [Heroic Games Launcher](https://search.nixos.org/packages#show=heroic) or [Epic Games Launcher](https://search.nixos.org/packages#show=epic-games-launcher) from Nixpkgs).

> [!NOTE]
>
> - You can't rebuild and switch while booted into the EAC entry. Either boot in your normal entry and rebuild or use `nixos-rebuild boot` within the EAC entry and run `sudo eac-reboot` to come back to the updated EAC entry (a plain reboot goes to Limine).
> - The EAC service (`easyanticheat_eos.socket` and `easyanticheat_eos.service`) only runs in the EAC boot entry and not in your regular boot. The service only starts when a game connects. Before starting, it records the uid of users who can run protected games in `/var/lib/easyanticheat_eos/authorizedusers/`.

## How It Boots

EAC Linux v2 currently only lets games launch if:

1. The kernel and any modules it loads are signed by a key Epic trusts
2. The system has a TPM 2.0
3. Secure Boot is on, with only keys Epic trusts used to boot
4. Every step of the boot is recorded in the TPM (measured boot)
5. The IOMMU is on without passthrough
6. The kernel runs in lockdown integrity mode
7. `kexec` is disabled
8. The BPF LSM is active

The EAC entry is your same system, set up to meet these requirements, with the EAC service enabled. It runs the CachyOS-signed EAC kernel without the inherited out-of-tree kernel modules (`boot.extraModulePackages`). Nixpkgs builds them unsigned, so the EAC kernel couldn't load them anyway, and leaving them out avoids building them again for a kernel they may not support. The required kernel parameters are added, and any of your own that conflict with them (like `iommu=pt`) are omitted.

For Secure Boot to accept the kernel, CachyOS's key has to be enrolled. Your own `sbctl` keys are what allow it to be added, since the firmware only accepts changes to its keys signed by an enrolled key. They also sign the Limine binary on every rebuild (`boot.loader.limine.secureBoot.enable`) so you can keep booting your regular entry with Secure Boot on. If you don't have any keys, the module enables `boot.loader.limine.secureBoot.autoGenerateKeys` to create them.

For the boot to count, every step has to be signed with a key Epic trusts, but Limine is signed with your own `sbctl` key. Chainloading another bootloader from Limine would still leave Limine at the start of the chain, so instead the EAC entry reboots into its own firmware entry, which starts the EAC kernel directly with no bootloader in between. The firmware entry also holds the kernel command line, so the module updates it whenever your kernel parameters change.

## Options

Under `boot.eac`:

| Option         | What it does                                              | Default  |
| -------------- | --------------------------------------------------------- | -------- |
| `enable`       | Add the EAC boot entry                                    | `false`  |
| `kernel`       | `x86_64`, `x86_64-v3`, `x86_64-v4` or `znver4`            | `x86_64` |
| `kernelParams` | Extra kernel parameters for the EAC boot entry            | `[ ]`    |
| `config`       | Extra NixOS options that apply only to the EAC boot entry | `{ }`    |

Under `services.easyanticheat-eos`:

| Option            | What it does                                | Default          |
| ----------------- | ------------------------------------------- | ---------------- |
| `enable`          | Enable the EAC service                      | `false`          |
| `package`         | The `easyanticheat-eos` package to run      | this flake's     |
| `authorizedUsers` | Users allowed to launch EAC-protected games | all normal users |

## Packages

This flake also provides an overlay. If you want the [packaged binaries](packages/default.nix) in your `pkgs` (e.g. `linuxPackages_cachyos-eac` or `linuxPackages_cachyos-eac-x86_64-v3`), add it to your NixOS configuration:

```nix
{
  nixpkgs.overlays = [ inputs.eac-flake.overlays.default ];
}
```

The overlay is optional and not needed for the module options to work.

## Uninstalling

1. Remove the flake input, module import and its options.

2. Rebuild and switch from your normal boot entry. If in the EAC entry, use `nixos-rebuild boot` and reboot into your normal entry instead.

3. Clean up by hand what the module left behind:
   - Remove `/var/lib/easyanticheat_eos/`.
   - If you used boot entry generation:
     - Delete the "NixOS (EAC)" boot entry with `sudo efibootmgr -b XXXX -B` (e.g. from `nix shell nixpkgs#efibootmgr`), where `XXXX` is its number as shown by `efibootmgr`.
     - Optionally, remove the "CachyOS EAC CA" certificate from your firmware, either in its settings if allowed, or with the `sbctl` CLI.

## Updating

All downloads are locked to exact versions and hashes in [`sources.json`](sources.json), and a [daily workflow](.forgejo/workflows/update.yaml#L5) updates them automatically by running [`update.sh`](update.sh). Older CachyOS packages are fetched from [archive.cachyos.org](https://archive.cachyos.org) if they've been removed from the main mirrors. Epic doesn't offer versioned downloads or an archive, so the EAC binary is pinned by hash only: if Epic replaces it and this repo isn't updated yet, builds that need to download it again fail with a hash mismatch until the next update. If a game asks to set up the service (cancel the prompt) or your rebuild hits that error for `easyanticheat_eos_setup`, update to this flake's latest commit and rebuild. To update by hand:

```sh
nix run .#update
```

## License

Released under the [MIT License](LICENSE).
