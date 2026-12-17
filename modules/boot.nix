{
  config,
  extendModules,
  lib,
  eacPackages,
  options,
  pkgs,
  ...
}:
let
  cfg = config.boot.eac;

  eacSystem = extendModules {
    modules = [
      {
        services.easyanticheat-eos.enable = lib.mkDefault true;

        boot = {
          eac.isEacSystem = true;

          kernelPackages = lib.mkForce (
            with eacPackages;
            {
              x86_64 = linuxPackages_cachyos-eac;
              x86_64-v3 = linuxPackages_cachyos-eac-x86_64-v3;
              x86_64-v4 = linuxPackages_cachyos-eac-x86_64-v4;
              znver4 = linuxPackages_cachyos-eac-znver4;
            }
            .${cfg.kernel}
          );

          kernelParams = lib.mkOverride 0 (
            builtins.filter (
              p:
              !builtins.elem (builtins.head (lib.splitString "=" p)) [
                # inherited params that could override/break EAC requirements
                "lockdown"
                "lsm"
                "iommu"
                "iommu.passthrough"
                "intel_iommu"
                "amd_iommu"
                "module.sig_enforce"
                "sysctl.kernel.kexec_load_disabled"
              ]
            ) (config.boot.kernelParams ++ cfg.kernelParams)
            ++ [
              # normally generated from `security.lsm`, but dropped by the filter along with any user-set `lsm=`
              "lsm=${
                let
                  required = [
                    "lockdown"
                    "bpf" # goes last like Nixpkgs does, since e.g. AppArmor misbehaves after it
                  ];
                in
                lib.concatStringsSep "," (lib.subtractLists required config.security.lsm ++ required)
              }"
            ]
            ++ [
              # checked on game startup
              "intel_iommu=on" # harmless on AMD
              "iommu.passthrough=0"
              "lockdown=integrity"
              "sysctl.kernel.kexec_load_disabled=1"
            ]
          );

          # unsigned, so lockdown refuses to load them
          extraModulePackages = lib.mkForce [ ];
        };
      }
      cfg.config
    ];
  };

  label = "NixOS (EAC)";

  bootNum = ''
    boot_num() {
      efibootmgr | sed -n 's/^Boot\(....\)\*\? ${label}\t.*/\1/p'
    }
  '';

  installCA = ''
    install -Dm644 ${eacPackages.cachyos-eac-signing-key}/cachyos-eac-ca.der /var/lib/sbctl/keys/custom/db/cachyos-eac-ca.der

    # kernel marks these immutable on every boot and sbctl refuses to enroll until they aren't
    # some may not exist (e.g. no PK in Setup Mode), sbctl's own check catches any real failure
    chattr -i /sys/firmware/efi/efivars/{PK,KEK,db}-* 2>/dev/null || true
  '';
in
{
  options.boot.eac = {
    enable = lib.mkEnableOption "a separate boot entry for Easy Anti-Cheat Linux v2: this system on CachyOS's signed EAC kernel, booted through CachyOS's signed systemd-boot, with the service and Epic's kernel parameters";

    kernel = lib.mkOption {
      type = lib.types.enum [
        "x86_64"
        "x86_64-v3"
        "x86_64-v4"
        "znver4"
      ];
      default = "x86_64";
      description = "Which build of CachyOS's EAC kernel to boot. Non-`x86_64` needs a supporting CPU.";
    };

    kernelParams = lib.mkOption {
      type = with lib.types; listOf str;
      default = [ ];
      description = ''
        Extra kernel parameters for the EAC boot entry, on top of this system's `boot.kernelParams`.
        Ones that break EAC's requirements are omitted.
      '';
    };

    config = lib.mkOption {
      type = lib.types.deferredModule;
      default = { };
      example = lib.literalExpression ''
        { services.easyanticheat-eos.authorizedUsers = [ "albert" ]; }
      '';
      description = ''
        Extra configuration for the EAC boot entry. `boot.kernelParams` and `security.lsm` set here
        have no effect; use `boot.eac.kernelParams` for extra kernel parameters.
      '';
    };

    isEacSystem = lib.mkOption {
      type = lib.types.bool;
      default = false;
      internal = true;
      description = "Whether this is the EAC boot's own evaluation.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      system.switch.inhibitors.easyanticheat-eos = lib.boolToString cfg.isEacSystem;

      environment.systemPackages = [
        (pkgs.writeShellApplication {
          name = "eac-reboot";

          runtimeInputs = with pkgs; [
            efibootmgr
            gnused
            systemd
          ];

          text = ''
            ${bootNum}
            num=$(boot_num)
            [ -n "$num" ] || { echo "no '${label}' firmware entry" >&2; exit 1; }
            efibootmgr --quiet --bootnext "$num"
            systemctl reboot
          '';
        })
      ];
    })

    (lib.mkIf (cfg.enable && !cfg.isEacSystem) {
      assertions = [
        {
          assertion = config.boot.loader.limine.enable;
          message = "boot.eac: only Limine is supported, but boot.loader.limine.enable is false.";
        }
        {
          assertion = config.boot.loader.limine.secureBoot.enable;
          message = "boot.eac: EAC requires Secure Boot, so `boot.loader.limine.secureBoot.enable` must be on for Limine to boot with it.";
        }
        {
          assertion = eacSystem.config.boot.initrd.secrets == { };
          # indented so lines up with "- " bullets and closing `''` on same line to avoid a trailing newline in error msg
          message = ''
            boot.eac: the EAC entry can't include `boot.initrd.secrets`, since its initrd is copied from the store as is.
              If it can boot without them, set `boot.eac.config = { boot.initrd.secrets = lib.mkForce { }; };`.'';
        }
      ];

      environment.systemPackages = [
        (pkgs.writeShellApplication {
          name = "eac-enroll-keys";

          runtimeInputs = with pkgs; [
            coreutils
            e2fsprogs
            jq
            sbctl
          ];

          text = ''
            setup_mode=false
            sbctl status --json | jq -e .setup_mode > /dev/null && setup_mode=true

            if ! $setup_mode && [[ $(sbctl list-enrolled-keys) == *'CachyOS EAC CA'* ]]; then
              echo "CachyOS's key is already enrolled"
              exit 0
            fi

            if [ ! -d /var/lib/sbctl/keys ]; then
              if $setup_mode; then
                sbctl create-keys
              else
                # outside Setup Mode, the firmware only takes a db update signed by an enrolled KEK, so sbctl's keys must be already present
                echo "Secure Boot isn't in Setup Mode and there are no sbctl keys; put it into Setup Mode and run this again" >&2
                exit 1
              fi
            fi

            ${installCA}

            if $setup_mode; then
              sbctl enroll-keys --microsoft --firmware-builtin --custom "$@"
            else
              sbctl enroll-keys --append --partial db --custom "$@"
            fi
          '';
        })
      ];

      boot.loader.limine = {
        secureBoot = {
          # bootloader installer fails without keys
          autoGenerateKeys = lib.mkDefault true;

          # Limine only auto-enrolls when it generates the keys, so put the CA in place first
          sbctl = pkgs.writeShellApplication {
            name = "sbctl";

            runtimeInputs = with pkgs; [
              coreutils
              e2fsprogs
              sbctl
            ];

            text = ''
              if [ "''${1:-}" = enroll-keys ]; then
                ${installCA}
              fi
              exec sbctl "$@"
            '';
          };

          autoEnrollKeys.extraArgs =
            options.boot.loader.limine.secureBoot.autoEnrollKeys.extraArgs.default
            ++ [ "--custom" ];

          # already signed by CachyOS, and EAC rejects a second signature
          signAdditionalFiles.skip = [
            "limine/eac/systemd-bootx64.efi"
            "limine/eac/bzImage.efi"
          ];
        };

        additionalFiles =
          let
            toplevel = eacSystem.config.system.build.toplevel;
            entry = "eac.conf";
          in
          {
            # under limine/ so Limine's installer deletes them if module gets dropped
            "limine/eac/bzImage.efi" = "${toplevel}/kernel";
            "limine/eac/initrd.efi" = "${toplevel}/initrd";
            "limine/eac/systemd-bootx64.efi" =
              "${eacPackages.systemd-boot-cachyos-eac-bin}/systemd-bootx64.efi";

            "loader/entries/${entry}" = pkgs.writeText entry ''
              title ${label}
              linux /limine/eac/bzImage.efi
              initrd /limine/eac/initrd.efi
              options init=${toplevel}/init ${toString eacSystem.config.boot.kernelParams}
            '';

            "loader/loader.conf" = pkgs.writeText "loader.conf" ''
              default ${entry}
              timeout 0
              editor no
            '';
          };

        # mirrors the comment Limine's installer writes (minus the generation and build time)
        extraEntries =
          let
            inherit (eacSystem.config.system) nixos;
          in
          ''
            /${label}
              protocol: efi_boot_entry
              entry: ${label}
              comment: ${nixos.distroName} ${nixos.codeName} ${nixos.label} (Linux ${eacSystem.config.boot.kernelPackages.kernel.modDirVersion})
          '';

        extraInstallCommands = lib.getExe (
          pkgs.writeShellApplication {
            name = "install-eac-boot";

            runtimeInputs = with pkgs; [
              efibootmgr
              gnused
              util-linux
            ];

            text = ''
              # no efivars, e.g. nixos-install in a chroot
              [ -d /sys/firmware/efi/efivars ] || exit 0

              ${bootNum}

              if [ -z "$(boot_num)" ]; then
                part=$(findmnt -no SOURCE ${config.boot.loader.efi.efiSysMountPoint})
                efibootmgr --quiet --create-only \
                  --disk "/dev/$(lsblk -no PKNAME "$part")" \
                  --part "$(lsblk -no PARTN "$part")" \
                  --label '${label}' --loader '\limine\eac\systemd-bootx64.efi'
              fi

              # Limine's efi_boot_entry only looks in BootOrder; go last so Limine stays first
              num=$(boot_num)
              order=$(efibootmgr | sed -n 's/^BootOrder: //p')
              if [[ ",$order," != *",$num,"* ]]; then
                efibootmgr --quiet --bootorder "$order,$num"
              fi
            '';
          }
        );
      };
    })
  ];
}
