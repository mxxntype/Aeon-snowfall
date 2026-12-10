# INFO: Hyprland Home-manager module.

{ config, lib, pkgs, inputs, ... }:

with lib; {
    # HACK: Here, because importing in flake.nix does not work.
    imports = with inputs; [
        hyprland.homeManagerModules.default
        noctalia.homeModules.default
    ];

    options.aeon.desktop.hyprland = {
        enable = mkOption {
            description = "Whether to enable and configure Hyprland";
            type = with types; bool;
            default = false;
        };

        # NOTE: Using `"nixpkgs"` will make Nix use the Nixpkgs-provided version of Hyprland.
        # Otherwise, Hyprland will come from flake's inputs (see flake.nix). That might cause
        # some extra building from source, however gives more control over versions of stuff.
        source = mkOption {
            type = with types; enum [ "nixpkgs" "git" ];
            default = "git";
        };
    };

    config = let
        inherit (config.aeon.desktop.hyprland)
            enable
            source
            ;
        inherit (config.aeon.theme)
            colors
            ui
            ;
        inherit (config.aeon) monitors style;
    in mkIf enable {
        home = {
            packages = with pkgs; [
                grim
                grimblast
                hyprcursor
                slurp
                awww
                wl-clipboard-rs
            ];

            pointerCursor = {
                enable = true;
                size = 16;
                package = pkgs.bibata-cursors;
                name = "Bibata-Modern-Classic";
            };
        };

        wayland.windowManager.hyprland = {
            enable = true;
            package = if (source == "nixpkgs")
                      then pkgs.hyprland
                      else inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.default;

            configType = "lua";
            settings = let
                inherit (lib.generators) mkLuaInline;
                toLua = lib.generators.toLua { };
                luaArgs = args: { _args = args; };

                MOD = "SUPER";
                bindKey = keys: dispatcher: luaArgs [ keys (mkLuaInline dispatcher) ];
                bindExec = keys: command: bindKey keys "hl.dsp.exec_cmd(${toLua command})";
                bindMouse = keys: dispatcher: luaArgs [ keys (mkLuaInline dispatcher) { mouse = true; } ];

                notify =
                    message:
                    icon_code:
                    color_code:
                    "${pkgs.hyprland}/bin/hyprctl notify ${toString icon_code} 3000 rgb\\(${color_code}\\) ${message}";

                screenshot = target:
                    "${pkgs.coreutils}/bin/env DEFAULT_TARGET_DIR=${config.home.sessionVariables.XDG_SCREENSHOTS_DIR} ${pkgs.grimblast}/bin/grimblast copysave -n ${target}";

                enabledMonitors = builtins.filter (monitor: monitor.enable) monitors.monitors;

                # Caps to the largest workspace ID from all enabled monitors.
                workspaceCount = foldl' max 0 (concatMap (monitor: monitor.workspaces) enabledMonitors);

                runCommands = indent: commands:
                    concatMapStringsSep "\n" (command: "${indent}hl.exec_cmd(${toLua command})") commands;
            in {
                env = [
                    (luaArgs [ "AWWW_TRANSITION_DURATION" "2" ])
                    (luaArgs [ "AWWW_TRANSITION_FPS" (toString (monitors.maxRefreshRate / 2)) ])
                    (luaArgs [ "AWWW_TRANSITION" "grow" ])
                    (luaArgs [ "NIXOS_OZONE_WL" "1" ])
                    (luaArgs [ "HYPRCURSOR_THEME" (toString config.home.pointerCursor.name) ])
                    (luaArgs [ "HYPRCURSOR_SIZE" (toString config.home.pointerCursor.size) ])
                ];

                config = {
                    input = {
                        kb_layout = "us,ru";
                        kb_options = "grp:win_space_toggle";
                        accel_profile = "flat";
                        sensitivity = -0.75;
                        follow_mouse = 1;
                        repeat_rate = 50;
                        repeat_delay = 250;
                    };

                    general = {
                        border_size = 3;
                        col = {
                            active_border = "rgb(${ui.bg.surface2})";
                            inactive_border = "rgb(${ui.bg.surface0})";
                        };
                    };

                    animations.enabled = true;

                    debug = {
                        disable_logs = false;
                        enable_stdout_logs = true;
                    };

                    misc = {
                        force_default_wallpaper = 0;
                        disable_hyprland_logo = true;
                        background_color = "rgb(${ui.bg.base})";
                    };
                };

                monitor = monitors.monitors
                    |> builtins.map (monitor: let inherit (monitor)
                        port
                        width
                        height
                        refreshRate
                        offsetX
                        offsetY
                        scale
                        ;
                    in if monitor.enable then {
                        output = port;
                        mode = "${toString width}x${toString height}@${toString refreshRate}";
                        position = "${toString offsetX}x${toString offsetY}";
                        scale = toString scale;
                        supports_hdr = -1;
                    } else {
                        output = port;
                        disabled = true;
                    });

                workspace_rule = enabledMonitors
                    |> concatMap (monitor: builtins.map (workspace: {
                        workspace = toString workspace;
                        monitor = monitor.port;
                        persistent = true;
                    }) monitor.workspaces
                );

                bind = [
                    # General binds.
                    (bindKey  "${MOD} + CTRL + SHIFT + E" "hl.dsp.exit()")
                    (bindKey  "${MOD} + F"               ''hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" })'')
                    (bindKey  "${MOD} + T"               ''hl.dsp.window.float({ action = "toggle" })'')
                    (bindKey  "${MOD} + SHIFT + Q"        "hl.dsp.window.close()")
                    (bindKey  "${MOD} + CTRL + SHIFT + Q" "hl.dsp.window.kill()")
                    (bindExec "${MOD} + SHIFT + L"        "${pkgs.hyprlock}/bin/hyprlock")

                    # Screenshotting and other screen manipulations.
                    (bindExec "Print"                     (screenshot "area"))
                    (bindExec "${MOD} + SHIFT + S"        (screenshot "area"))
                    (bindExec "CTRL + Print"              (screenshot "screen"))
                    (bindExec "${MOD} + CTRL + SHIFT + S" (screenshot "screen"))
                    (bindExec "${MOD} + SHIFT + P"        "${pkgs.hyprpicker}/bin/hyprpicker --autocopy")

                    # Applications.
                    (bindExec "${MOD} + Return"           (lib.getExe config.aeon.apps.defaultTerminal))
                    (bindExec "CTRL + SHIFT + 2"          (if config.aeon.apps.gimp.enable then "gimp" else notify "GIMP is not enabled" 3 ui.error))
                    (bindExec "${MOD} + CTRL + SHIFT + 2" (if config.aeon.apps.obsidian.enable then "obsidian" else notify "Obsidian is not enabled" 3 ui.error))
                    (bindExec "CTRL + SHIFT + 3"          (lib.getExe pkgs.aeon.helium))
                    (bindExec "CTRL + SHIFT + 4"          (lib.getExe pkgs.telegram-desktop))
                    (bindExec "CTRL + SHIFT + 5"          (if config.aeon.apps.office.enable then "libreoffice" else notify "Office apps are not enabled" 3 ui.error))
                    (bindExec "${MOD} + CTRL + SHIFT + 5" (if config.aeon.apps.office.enable then "onlyoffice-desktopeditors" else notify "Office apps are not enabled" 3 ui.error))
                    (bindExec "CTRL + SHIFT + 6"          (lib.getExe pkgs.virt-manager))
                    (bindExec "CTRL + SHIFT + 7"          (if config.aeon.games.minecraft.enable then "prismlauncher" else notify "Minecraft is not enabled" 3 ui.error))
                    (bindExec "CTRL + SHIFT + 8"          (lib.getExe pkgs.keepassxc))
                    (bindExec "CTRL + SHIFT + 9"          (if config.aeon.apps.freetube.enable then "freetube" else notify "FreeTube is not enabled" 3 ui.error))
                ]
                # Generate bindings for switching workspaces and moving windows to them.
                ++ builtins.concatLists (builtins.genList (index: let
                    id = toString (index + 1);
                    key = if index == 9 then "0" else id;
                in [
                    (bindKey "${MOD} + ${key}"         "hl.dsp.focus({ workspace = ${id} })")
                    (bindKey "${MOD} + SHIFT + ${key}" "hl.dsp.window.move({ workspace = ${id}, follow = true })")
                ]) workspaceCount)
                ++ [
                    # Brightness controls.
                    (bindExec "XF86MonBrightnessUp"   "${lib.getExe pkgs.brillo} -q -A 10 -u 100000")
                    (bindExec "XF86MonBrightnessDown" "${lib.getExe pkgs.brillo} -q -U 10 -u 100000")

                    # Audio controls.
                    (bindExec "${MOD} + SHIFT + M"   "${pkgs.avizo}/bin/volumectl toggle-mute")
                    (bindExec "XF86AudioMute"        "${pkgs.avizo}/bin/volumectl toggle-mute")
                    (bindExec "XF86AudioMicMute"     "${pkgs.avizo}/bin/volumectl -m toggle-mute")
                    (bindExec "XF86AudioRaiseVolume" "${pkgs.avizo}/bin/volumectl -u up")
                    (bindExec "XF86AudioLowerVolume" "${pkgs.avizo}/bin/volumectl -u down")

                    # Mouse support for grabbing and resizing windows.
                    (bindMouse "${MOD} + mouse:272" "hl.dsp.window.drag()")
                    (bindMouse "${MOD} + mouse:273" "hl.dsp.window.resize()")
                ];

                on = [
                    (luaArgs [
                        "hyprland.start"
                        (mkLuaInline ''
                            function()
                            ${runCommands "    " [
                                "noctalia"
                                "${pkgs.awww}/bin/awww-daemon"
                                (lib.getExe pkgs.aeon.helium)
                                (lib.getExe pkgs.telegram-desktop)
                                "${pkgs.avizo}/bin/avizo-service"
                            ]}
                            end
                        '')
                    ])
                    (luaArgs [
                        "config.reloaded"
                        # Run after the event loop starts so hyprctl can connect on initial load.
                        (mkLuaInline ''
                            function()
                                hl.timer(function()
                            ${runCommands "        " [
                                "${pkgs.hyprland}/bin/hyprctl setcursor ${config.home.pointerCursor.name} ${toString config.home.pointerCursor.size}"
                                "sleep 0.5 && ${pkgs.awww}/bin/awww img ~/.wallpaper"
                            ]}
                                end, { timeout = 1, type = "oneshot" })
                            end
                        '')
                    ])
                ];

                curve = mapAttrsToList (name: points: luaArgs [ name { type = "bezier"; inherit points; } ]) {
                    cubic = [ [ 0.65 0 ] [ 0.35 1 ] ];
                    sine  = [ [ 0.37 0 ] [ 0.63 1 ] ];
                    quad  = [ [ 0.45 0 ] [ 0.55 1 ] ];
                    expo  = [ [ 0.22 1 ] [ 0.36 1 ] ];
                };

                animation = [
                    { leaf = "windows";    enabled = true; speed = 3; bezier = "expo"; style = "slide"; }
                    { leaf = "fade";       enabled = true; speed = 3; bezier = "expo"; }
                    { leaf = "workspaces"; enabled = true; speed = 4; bezier = "expo"; style = "slide"; }
                    { leaf = "border";     enabled = true; speed = 8; bezier = "default"; }
                ];

                window_rule = [
                    {
                        match.title = "bevy-rsensor";
                        float = true;
                        size = [ 640 384 ];
                        move = [ "(monitor_w-window_w)*2-26" 58 ];
                        border_color = "rgb(${colors.peach})";
                        no_initial_focus = true;
                    }
                    { match.class = "firefox"; workspace = "3 silent"; }
                    { match.class = "org.telegram.desktop"; workspace = "4 silent"; }
                    { match.class = "FreeTube"; fullscreen = true; }
                ];
            };

            plugins = if (source == "nixpkgs") then [
                pkgs.hyprlandPlugins.hy3
                pkgs.hyprlandPlugins.borders-plus-plus
            ] else [
                inputs.hyprland-hy3.packages.${pkgs.stdenv.hostPlatform.system}.hy3
                inputs.hyprland-plugins.packages.${pkgs.stdenv.hostPlatform.system}.borders-plus-plus
            ];
        };

        programs.hyprlock = {
            enable = true;
            settings = let font = style.fonts.decoration;
            in {
                general = {
                    hide_cursor = true;
                    ignore_empty_input = true;
                };

                animations = {
                    enabled = true;
                    bezier = [ "expo, 0.22, 1, 0.36, 1" ];
                    animation = [
                        "fadeIn, 1, 5, expo" 
                        "fadeOut, 1, 5, expo" 
                        "inputFieldDots, 1, 2, expo"
                    ];
                };

                background = {
                    monitor = "";
                    path = "/home/${lib.aeon.user}/.wallpaper";
                    blur_passes = 0;
                };

                input-field = {
                    monitor = "";
                    size = "16%, 4%";
                    outline_thickness = 2;
                    inner_color = "rgb(${ui.bg.base})";

                    outer_color = "rgb(${ui.accent})";
                    check_color = "rgb(${ui.warn})";
                    fail_color = "rgb(${ui.error})";

                    font_color = "rgb(${ui.fg.text})";
                    fade_on_empty = true;
                    rounding = 0;

                    font_family = "${font}";
                    placeholder_text = "󱕁 _";
                    fail_text = "<b>[!]</b> 401-DEMONIC-INTERVENTION";

                    dots_text_format = "*";
                    dots_size = 0.4;
                    dots_spacing = 0.3;
                    hide_input = true;

                    position = "0, 0";
                    halign = "center";
                    valign = "center";
                };

                label = [
                    {
                        monitor = "";
                        text = "$TIME"; # ref. https://wiki.hyprland.org/Hypr-Ecosystem/hyprlock/#variable-substitution
                        font_size = 90;
                        font_family = "${font}";

                        position = "30, 0";
                        halign = "left";
                        valign = "bottom";
                    }

                    {
                        monitor = "";
                        text = "cmd[update:60000] date +\"%A, %d %B %Y\"";
                        font_size = 25;
                        font_family = "${font}";

                        position = "30, 140";
                        halign = "left";
                        valign = "bottom";
                    }

                    {
                        monitor = "";
                        text = "󰌓 $LAYOUT[EN,RU]";
                        font_size = 64;
                        font_family = "${font}";
                        onclick = "hyprctl switchxkblayout all next";
                        color = "rgb(${ui.fg.text})";

                        position = "-16, 0";
                        halign = "right";
                        valign = "bottom";
                    }

                    # {
                    #     monitor = "";
                    #     text = "subterranean_glass_room";
                    #     font_size = 24;
                    #     font_family = "${font}";

                    #     position = "0, 80";
                    #     halign = "center";
                    #     valign = "center";
                    # }
                ];
            };
        };

        services.hypridle = {
            enable = true;
            settings = {
                general = {
                    lock_cmd = "hyprlock";
                    # unlock_cmd = null;
                    # before_sleep_cmd = null;
                    # after_sleep_cmd = null;
                    
                    ignore_dbus_inhibit = false;
                    ignore_systemd_inhibit = false;
                };

                listener = [
                    {
                        timeout = 300;
                        on-timeout = "hyprlock";
                    }
                    {
                        timeout = 600;
                        on-timeout = "hyprctl dispatch dpms off";
                        on-resume = "hyprctl dispatch dpms on";
                    }
                ];
            };
        };

        services.dunst = {
            enable = true;
            settings = {
                global = {
                    origin = "top-right";
                    font = style.fonts.code;
                };

                urgency_low = {
                    background = "#${ui.bg.base}";
                    foreground = "#${ui.fg.text}";
                    frame_color = "#${ui.subtle}";
                    timeout = 10;
                };

                urgency_normal = {
                    background = "#${ui.bg.base}";
                    foreground = "#${ui.fg.text}";
                    frame_color = "#${ui.info}";
                    timeout = 10;
                };

                urgency_critical = {
                    background = "#${ui.bg.base}";
                    foreground = "#${ui.fg.text}";
                    frame_color = "#${ui.warn}";
                    timeout = 10;
                };
            };
        };

        # Audio OSD.
        services.avizo = {
            enable = true;
            settings = {
                default = {
                    time = 1.0;
                    fade-in = 0.2;
                    fade-out = 0.2;
                    padding = 24;
                };
            };
        };

        programs.noctalia = {
            enable = true;

            settings = {
                theme = {
                    mode = "dark";
                    source = "custom";
                    custom_palette = "nix";
                };
            };
        };

        xdg.configFile."noctalia/palettes/nix.json".text = builtins.toJSON {
            dark = let inherit (config.aeon.theme) colors ui;
            in {
                mPrimary          = "#${ui.fg.text}";
                mOnPrimary        = "#${ui.bg.surface0}";
                mSecondary        = "#${ui.fg.subtext1}";
                mOnSecondary      = "#${ui.bg.surface0}";
                mTertiary         = "#${colors.mauve}";
                mOnTertiary       = "#${ui.bg.surface0}";
                mError            = "#${colors.red}";
                mOnError          = "#${ui.bg.surface0}";
                mSurface          = "#${ui.bg.base}";
                mOnSurface        = "#${ui.fg.text}";
                mSurfaceVariant   = "#${ui.bg.surface0}";
                mOnSurfaceVariant = "#${ui.fg.subtext1}";
                mOutline          = "#${ui.bg.overlay1}";
                mShadow           = "#${ui.bg.surface0}";
                mHover            = "#${ui.bg.surface1}";
                mOnHover          = "#${ui.fg.text}";

                terminal = {
                    background  = "#${ui.bg.base}";
                    foreground  = "#${ui.fg.text}";
                    cursor      = "#${ui.fg.subtext0}";
                    cursorText  = "#${ui.bg.surface0}";
                    selectionBg = "#${ui.fg.subtext0}";
                    selectionFg = "#${ui.bg.surface0}";

                    normal = {
                        black   = "#${ui.bg.crust}";
                        red     = "#${colors.red}";
                        green   = "#${colors.green}";
                        yellow  = "#${colors.yellow}";
                        blue    = "#${colors.blue}";
                        magenta = "#${colors.mauve}";
                        cyan    = "#${colors.cyan}";
                        white   = "#${ui.fg.subtext1}";
                    };

                    bright = {
                        black   = "#${ui.bg.overlay1}";
                        red     = "#${colors.red}";
                        green   = "#${colors.green}";
                        yellow  = "#${colors.yellow}";
                        blue    = "#${colors.blue}";
                        magenta = "#${colors.mauve}";
                        cyan    = "#${colors.cyan}";
                        white   = "#${ui.fg.text}";
                    };
                };
            };
        };
    };
}
