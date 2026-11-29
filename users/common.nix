# Fleurs 用户共享配置（各用户文件仅保留差异项）
{
  config,
  inputs,
  pkgs,
  ...
}:

{
  home = {
    username = "fleurs";
    homeDirectory = "/home/fleurs";
    stateVersion = "26.05";
    packages = with pkgs; [
      papers
      loupe
    ];
  };

  # Asterbound 使用独立的 $XDG_DATA_HOME/asterbound；旧 OpenStarbound 数据需显式导入。
  home.programs.asterbound = {
    enable = true;
    package =
      let
        dir = inputs.fleurs-nur + "/pkgs/asterbound";
        wrapper = import (dir + "/wrapper.nix");
        options = builtins.intersectAttrs (builtins.functionArgs wrapper) config.home.programs.asterbound;
      in
      pkgs.callPackage wrapper (
        options
        // {
          callPackage =
            file: args:
            if toString file != "${dir}/game.nix" then
              pkgs.callPackage file args
            else
              # Override the upstream package arguments, keeping NUR's build fixes.
              let
                game = import file ({ inherit pkgs; inherit (pkgs) fetchFromGitHub; } // args);
              in
              (game.override {
                discordSupport = pkgs.stdenv.hostPlatform.isx86_64;
                discordApplicationId = "1576534927644557322";
              }).overrideAttrs (old: {
                # 0.1.5.1 configures frontend_tests before the Discord wrapper target exists.
                postPatch = old.postPatch + ''
                  substituteInPlace source/test/CMakeLists.txt \
                    --replace-fail 'if(TARGET star_application)' 'if(STAR_ENABLE_DISCORD_INTEGRATION)'
                '';
              });
        }
      );
  };

  homeModules = {
    terminal = {
      shell.nushell = {
        enable = true;
        show-banner = false;
        enable-carapace-integration = true;
      };
      yazi = {
        enable = true;
        enableNushellIntegration = true;
      };
      btop.enable = true;
    };

    helix = {
      enable = true;
      default-editor = true;
    };
    zed.enable = true;
    direnv = {
      enable = true;
      enable-nushell-integration = true;
    };

    desktop = {
      awww.enable = true;
      quickshell.enable = true;
      darkman = {
        enable = true;
        # geoclue 自动定位（替代硬编码经纬度）
        useGeoclue = true;
        # builtins.path 单独拷贝入 store（按内容寻址），避免仓库改动触发主题重建
        light.wallpaper = builtins.path {
          path = ../assets/wallpaper.jpg;
          name = "wallpaper.jpg";
        };
        dark.wallpaper = builtins.path {
          path = ../assets/wallpaper.jpg;
          name = "wallpaper.jpg";
        };
      };
    };

    application.playerctl.enable = true;

    firefox = {
      enable = true;
      profile-name = "fleurs";
      force-extensions = true;
    };
    nautilus.enable = true;
    libreoffice.enable = true;
    mpv.enable = true;
    obs.enable = true;
    mycard.enable = false;
    discord = {
      enable = true;
      vesktop.enable = true;
    };

    mako.enable = true;
    easyeffects.enable = true;
    keyring.enable = true;
    vicinae.enable = true;
    packages.enable = true;
  };

  xdg = {
    enable = true;
    userDirs.enable = true;
    mimeApps = {
      enable = true;
      defaultApplications = {
        "application/pdf" = "org.gnome.Papers.desktop";
      };
    };
  };

  # 启用 Home Manager 自管理
  programs.home-manager.enable = true;

  # 锁屏（monet 主题由主题系统链接到 ~/.config/hypr/hyprlock.conf）
  programs.hyprlock.enable = true;

  # 空闲管理：5 分钟锁屏，10 分钟关屏
  services.hypridle = {
    enable = true;
    settings = {
      general = {
        lock_cmd = "pidof hyprlock || ${pkgs.hyprlock}/bin/hyprlock";
        before_sleep_cmd = "loginctl lock-session";
        after_sleep_cmd = "niri msg action power-on-monitors";
      };
      listeners = [
        {
          timeout = 300;
          on-timeout = "loginctl lock-session";
        }
        {
          timeout = 600;
          on-timeout = "niri msg action power-off-monitors";
          on-resume = "niri msg action power-on-monitors";
        }
      ];
    };
  };
}
