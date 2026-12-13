{
  pkgs,
  ...
}:
{
  _module.args.eacPackages = import ../packages pkgs;

  imports = [
    ./boot.nix
    ./easyanticheat-eos.nix
  ];
}
