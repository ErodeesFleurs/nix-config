{
  description = "Fleurs's NixOS and Home Manager configuration (separated)";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # 传递依赖去重锚点（root 不直接使用，仅供下游 follows 归一；
    # flake-parts 官方支持 nixpkgs-lib 跟随 nixpkgs）
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    systems.url = "github:nix-systems/default";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    linuxqq-wayland-fix = {
      url = "github:SHORiN-KiWATA/linuxqq-wayland-fix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixcord = {
      url = "github:kaylorben/nixcord";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    vicinae = {
      url = "github:vicinaehq/vicinae";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.systems.follows = "systems";
    };

    clice = {
      url = "github:clice-io/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    daeuniverse = {
      url = "github:daeuniverse/flake.nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    uu4nix = {
      url = "github:ForkKILLET/uu4nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    openlogi = {
      # 直接使用正式 packaging flake，避免已弃用的根目录转发入口。
      url = "github:AprilNEA/OpenLogi?dir=packaging";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.inputs.nixpkgs.follows = "nixpkgs";
    };

    niri = {
      url = "github:sodiboo/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nixpkgs-stable.follows = "nixpkgs";
    };

    fleurs-nur = {
      url = "github:ErodeesFleurs/fleurs-nur";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.systems.follows = "systems";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      ...
    }@inputs:
    let
      system = "x86_64-linux";

      fleursLib = import ./lib {
        inherit (nixpkgs) lib;
        inherit inputs;
      };

      pkgs = import nixpkgs {
        inherit system;
        # 非自由包白名单（替代全局 allowUnfree；eval 报错的包按名追加）
        config.allowUnfreePredicate =
          pkg:
          builtins.elem (nixpkgs.lib.getName pkg) [
            # NVIDIA 驱动栈
            "nvidia-x11"
            "nvidia-settings"
            "nvidia-persistenced"
            # 游戏
            "steam"
            "steam-unwrapped"
            "steam-run"
            "steamcmd"
            "proton-ge-bin"
            "uuplugin"
            "asterbound"
            "openstarbound-sdks"
            # IM / 工具
            "qq"
            "wechat"
            "baidupcs-go"
            # 输入法词库（CC BY-NC-SA）
            "fcitx5-pinyin-moegirl"
            "fcitx5-pinyin-zhwiki"
            # 微软核心字体（unfreeRedistributable）
            "corefonts"
            # osu! 官方二进制（CC BY-NC）
            "osu-lazer-bin"
            # RAR 压缩工具（共享软件；users/*/default.nix 显式安装）
            "rar"
          ];
      };

      specialArgs = {
        inherit inputs self fleursLib;
      };

      mkHost =
        hostDir:
        nixpkgs.lib.nixosSystem {
          inherit system specialArgs;
          modules = [
            { nixpkgs.pkgs = pkgs; }
            inputs.daeuniverse.nixosModules.dae
            inputs.daeuniverse.nixosModules.daed
            inputs.niri.nixosModules.niri
            inputs.agenix.nixosModules.default
            ./modules
            hostDir
          ];
        };

      mkHome =
        hostName: userDir:
        home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          # Standalone Home Manager 也按目标主机配置选择硬件相关软件包。
          extraSpecialArgs = specialArgs // {
            osConfig = self.nixosConfigurations.${hostName}.config;
          };
          modules = [
            inputs.nixcord.homeModules.nixcord
            inputs.vicinae.homeManagerModules.default
            inputs.niri.homeModules.niri
            inputs.agenix.homeManagerModules.default
            inputs.fleurs-nur.homeModules.asterbound
            ./home
            userDir
          ];
        };
    in
    {
      nixosConfigurations = {
        spectre = mkHost ./hosts/spectre;
        spectre-surface = mkHost ./hosts/spectre-surface;
        vps = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs; };
          modules = [
            inputs.agenix.nixosModules.default
            ./hosts/vps
          ];
        };
      };

      homeConfigurations = {
        "fleurs@spectre" = mkHome "spectre" ./users/fleurs;
        "fleurs@spectre-surface" = mkHome "spectre-surface" ./users/fleurs-surface;
        "fleurs@vps" = home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          modules = [ ./users/fleurs-vps ];
        };
      };

      packages.${system} = {
        spectre = self.nixosConfigurations.spectre.config.system.build.toplevel;
        spectre-surface = self.nixosConfigurations.spectre-surface.config.system.build.toplevel;
        vps = self.nixosConfigurations.vps.config.system.build.toplevel;
        fleurs = self.homeConfigurations."fleurs@spectre".activationPackage;
        fleurs-surface = self.homeConfigurations."fleurs@spectre-surface".activationPackage;
        fleurs-vps = self.homeConfigurations."fleurs@vps".activationPackage;
      };

      # nix fmt：treefmt 统一入口（nixfmt + deadnix --edit，见 treefmt.toml）
      formatter.${system} = pkgs.writeShellApplication {
        name = "treefmt";
        runtimeInputs = [
          pkgs.treefmt
          pkgs.nixfmt
          pkgs.deadnix
        ];
        text = ''exec treefmt --config-file ${./treefmt.toml} "$@"'';
      };

      # nix flake check 时运行的静态检查
      checks.${system} = {
        # 格式门禁：treefmt 重跑全部 formatter，有任何改动即失败
        treefmt =
          pkgs.runCommand "check-treefmt"
            {
              nativeBuildInputs = [
                pkgs.treefmt
                pkgs.nixfmt
                pkgs.deadnix
              ];
            }
            ''
              cp -r ${self} tree && chmod -R u+w tree && cd tree
              treefmt --fail-on-change --no-cache --config-file ${./treefmt.toml} --tree-root .
              touch $out
            '';
        # 语义门禁：statix/deadnix 中不可自动修复的部分
        lint =
          pkgs.runCommand "check-lint"
            {
              nativeBuildInputs = [
                pkgs.statix
                pkgs.deadnix
              ];
            }
            ''
              cd ${self}
              statix check .
              deadnix --fail .
              touch $out
            '';
      };
    };
}
