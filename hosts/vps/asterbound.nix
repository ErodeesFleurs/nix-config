{ pkgs, ... }:
let
  tools = with pkgs; [
    bash
    coreutils
    util-linux
    git
    systemd
    nix
    python3
    gnugrep
    gawk
    findutils
  ];
  control = pkgs.writeShellScriptBin "asterbound-vps" ''
    export PATH=${pkgs.lib.makeBinPath tools}:"$PATH"
    ${builtins.readFile ./asterbound-control.sh}
  '';
  worker = pkgs.writeShellScript "asterbound-worker" ''
    set -eu
    if [[ -d "$HOME/work/asterbound/assets" ]]; then
      export ASTERBOUND_ASSETS="$HOME/work/asterbound/assets"
    fi
    exec ${control}/bin/asterbound-vps worker
  '';
in
{
  environment.systemPackages = [ control ];
  security.polkit.enable = true;
  # Override the retained /usr/lib/tmpfiles.d file by basename. Its polkitd
  # group differs from the NixOS daemon's primary group (polkituser).
  environment.etc."tmpfiles.d/polkit-tmpfiles.conf".text =
    "d /etc/polkit-1/rules.d 0750 root polkituser - -\n";
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (subject.user == "fleurs" && action.id == "org.freedesktop.systemd1.manage-units" &&
          action.lookup("unit") == "asterbound-build.service" && action.lookup("verb") == "start")
        return polkit.Result.YES;
    });
  '';
  systemd.services.asterbound-build = {
    description = "Run one Asterbound native build request as fleurs";
    path = tools ++ [ pkgs.xorg-server ];
    environment = {
      HOME = "/home/fleurs";
      ASTERBOUND_PIPELINE = "${./asterbound-pipeline.sh}";
    };
    serviceConfig = {
      Type = "oneshot";
      User = "fleurs";
      Slice = "build.slice";
      ExecStart = "${worker}";
      NoNewPrivileges = true;
      UMask = "0077";
      TimeoutStartSec = "6h";
    };
  };
}
