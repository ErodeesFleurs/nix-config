# Fleurs 用户共享配置（各用户文件仅保留差异项）
{
  config,
  inputs,
  lib,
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
            let
              package = pkgs.callPackage file args;
            in
            if toString file != "${dir}/game.nix" then
              package
            else
              package.overrideAttrs (old: {
                # CMake 4.5 的 Ninja 模块扫描也需要项目使用的 xclang 清单。
                cmakeFlags = old.cmakeFlags ++ [
                  (lib.cmakeFeature "CMAKE_CXX_STDLIB_MODULES_JSON"
                    "${old.env.XCLANG_ROOT}/${pkgs.stdenv.hostPlatform.config}/usr/lib/libc++.modules.json"
                  )
                ];
                # CMake 合成的 BMI 不继承目标的 include 目录；沿用项目的 glibc 兼容头。
                preConfigure = (old.preConfigure or "") + ''
                  export CXXFLAGS="''${CXXFLAGS-} -isystem $PWD/cmake/standard_headers"
                '';
                # std 由 CMake 生成；保留导入方的 ABI 选项，不再重复编译 std.cppm。
                postPatch = old.postPatch + ''
                  substituteInPlace source/CMakeLists.txt \
                    --replace-fail 'include(StarStd)' 'add_library(star_std INTERFACE)
                  target_compile_options(star_std INTERFACE "$<$<COMPILE_LANGUAGE:CXX>:-fno-rtti;-fno-exceptions>")'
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
