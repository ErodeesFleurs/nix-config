{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.homeModules.zed;
  theme = config.homeModules.theme;
  clice = inputs.clice.packages.${pkgs.stdenv.hostPlatform.system}.clice;
  cliceZed = pkgs.callPackage ../../../lib/clice-zed.nix { };
in
{
  options.homeModules.zed = {
    enable = lib.mkEnableOption "Zed editor";

    userSettings = lib.mkOption {
      type = lib.types.attrs;
      default = { };
      description = "Additional user settings to merge";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ clice ];
    xdg.dataFile."zed/extensions/installed/clice".source = cliceZed;

    programs.zed-editor = {
      enable = true;
      extraPackages = with pkgs; [
        package-version-server
        vscode-json-languageserver
        glsl_analyzer

        nil
        nixd

        ty
        basedpyright
        ruff
      ];
      extensions = [
        "dockerfile"
        "make"
        "emmylua"
        "git-firefly"
        "html"
        "lua"
        "xmake"
        "neocmake"
        "nix"
        "nu"
        "opencode"
        "toml"
        "zig"
        "ron"
        "hyprlang"
        "glsl"
        "github-actions"
      ];

      userSettings = lib.mkMerge [
        {
          auto_signature_help = false;
          auto_update = false;
          theme = {
            mode = "system";
            light = "Monet MD3 Light";
            dark = "Monet MD3 Dark";
          };
          ui_font_family = theme.fonts.sans-serif.name;
          buffer_font_family = theme.fonts.monospace.name;

          diagnostics = {
            inline = {
              enabled = true;
            };
          };

          inlay_hints = {
            enabled = true;
          };

          agent = {
            inline_assistant_model = {
              provider = "copilot_chat";
              model = "gpt-5-mini";
            };
            default_profile = "write";
            default_model = {
              provider = "copilot_chat";
              model = "claude-sonnet-4.5";
            };
            model_parameters = [ ];
          };

          lsp = with pkgs; {
            clice = {
              binary = {
                path = lib.getExe clice;
                arguments = [ "serve" ];
                env = {
                  LC_ALL = "C";
                  LANGUAGE = "C";
                };
              };
            };
            rust-analyzer = {
              initialization_options = {
                check = {
                  command = "clippy";
                };
              };
            };
            nil = {
              binary = {
                path = lib.getExe nil;
              };
            };
            nixd = {
              binary = {
                path = lib.getExe nixd;
              };
            };
            json-language-server = {
              binary = {
                arguments = [ "--stdio" ];
              };
            };
            ruff = {
              binary = {
                path = lib.getExe ruff;
                arguments = [ "server" ];
              };
            };
            ty = {
              binary = {
                path = lib.getExe ty;
                arguments = [ "server" ];
              };
            };
            basedpyright = {
              binary = {
                path = lib.getExe basedpyright;
              };
            };
            zls = {
              settings = {
                zig_exe_path = lib.getExe zig;
                global_cache_path = "${config.xdg.cacheHome}/zls";
              };
            };
          };

          languages = {
            C.language_servers = [
              "clice"
              "!clangd"
              "..."
            ];
            "C++".language_servers = [
              "clice"
              "!clangd"
              "..."
            ];
            Python = {
              language_servers = [
                "ruff"
                "ty"
                "!basedpyright"
                "..."
              ];
            };
            Zig = {
              format_on_save = "on";
              language_servers = [
                "zls"
                "..."
              ];
            };
            Nix = {
              language_servers = [
                "nixd"
                "!nil"
              ];
            };
          };

          file_types = {
            "C++" = [
              "cppm"
              "ixx"
            ];
            "GitHub Actions"= [
        			".github/workflows/*.yml"
        			".github/workflows/*.yaml"
        		];
          };

        }
        cfg.userSettings
      ];
    };
  };
}
