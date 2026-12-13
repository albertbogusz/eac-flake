{
  config,
  lib,
  eacPackages,
  pkgs,
  ...
}:
let
  cfg = config.services.easyanticheat-eos;
in
{
  options.services.easyanticheat-eos = {
    enable = lib.mkEnableOption "the Easy Anti-Cheat (Epic Online Services) service";

    package = lib.mkPackageOption eacPackages "easyanticheat-eos" { };

    authorizedUsers = lib.mkOption {
      type = with lib.types; listOf str;
      default = lib.attrNames (lib.filterAttrs (_: user: user.isNormalUser) config.users.users);
      defaultText = lib.literalMD "all normal users";
      description = "Users allowed to launch protected games.";
    };
  };

  config = lib.mkIf cfg.enable {
    # derived from units embedded in binary from `strings`
    systemd.sockets.easyanticheat_eos = {
      description = "Easy Anti-Cheat (Epic Online Services) - starts the anti-cheat service when a protected game launches";
      documentation = [ "https://easy.ac" ];
      upheldBy = [ "sockets.target" ];

      socketConfig.ListenSequentialPacket = "@easyanticheat_eos";
    };

    systemd.services.easyanticheat_eos = {
      description = "Easy Anti-Cheat (Epic Online Services)";
      documentation = [ "https://easy.ac" ];
      requires = [ "easyanticheat_eos.socket" ];

      startLimitIntervalSec = 10;
      startLimitBurst = 20;

      environment = {
        EAC_MODE_SERVICE = "1"; # run setup program as the service instead of the installer

        # binary is unpatched
        LD_LIBRARY_PATH =
          with pkgs;
          lib.makeLibraryPath [
            systemd
            libgcc
          ];
      };

      # service rejects users without a file named after their uid
      # looked up at runtime since `users.users.<name>.uid` is null unless set explicitly
      preStart =
        let
          dataDir = "/var/lib/easyanticheat_eos"; # hardcoded by binary
        in
        ''
          rm -f ${dataDir}/authorizedusers/*
          mkdir -p ${dataDir}/authorizedusers
          for user in ${lib.escapeShellArgs cfg.authorizedUsers}; do
            if uid=$(id -u "$user"); then
              touch ${dataDir}/authorizedusers/"$uid"
            fi
          done
        '';

      serviceConfig = {
        ExecStart = lib.getExe cfg.package;
        BindReadOnlyPaths = [ "${pkgs.stdenv.cc.bintools.dynamicLinker}:/lib64/ld-linux-x86-64.so.2" ]; # interpreter of unpatched binary
        Type = "notify";
        NotifyAccess = "main";
        NonBlocking = true;
        TimeoutStartSec = 10;
      };
    };
  };
}
