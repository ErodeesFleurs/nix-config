{
  config,
  inputs,
  lib,
  ...
}:

{
  imports = [ inputs.uu4nix.nixosModules.uuplugin ];

  options.modules.network.uuplugin.enable = lib.mkEnableOption "NetEase UU game acceleration";

  config = lib.mkIf config.modules.network.uuplugin.enable {
    services.uuplugin = {
      enable = true;
      # 保留 dae 分流，不替所有 root 进程添加 IPv4 直连规则。
      bypassSystemTun = false;
    };

    # UU 插件的局域网发现与配对监听在 16363；仅向 Wi-Fi 开放。
    networking.firewall.interfaces.wlan0 = {
      allowedUDPPorts = [ 16363 ];
      allowedTCPPorts = [ 16363 ];
    };
  };
}
