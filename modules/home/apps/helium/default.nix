{ config, pkgs, lib, ... }:

{
    options.aeon.apps.helium.enable = lib.mkEnableOption "Helium browser";

    config = let mimeTypes = [
        "x-scheme-handler/http"
        "x-scheme-handler/https"
        "text/html"
        "application/xhtml+xml"
    ];
    in lib.mkIf config.aeon.apps.helium.enable {
        home.packages = with pkgs; [
            aeon.helium
            (makeDesktopItem {
                name = "helium";
                desktopName = "Helium";
                genericName = "Web browser";
                exec = "${lib.getExe aeon.helium} %U";
                categories = [ "Network" "WebBrowser" ];
                inherit mimeTypes;
            })
        ];

        xdg.mimeApps.defaultApplications = mimeTypes
            |> map (type: { name = type; value = "helium.desktop"; })
            |> builtins.listToAttrs ;
    };
}
