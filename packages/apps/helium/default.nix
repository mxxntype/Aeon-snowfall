# NOTE: Some info about wrapping AppImages can be found here:
# https://aux-docs.pyrox.pages.gay/Nixpkgs/Build-Helpers/images/appimagetools.section

{ pkgs, ... }: let

tag = "0.22.7.1";

in pkgs.appimageTools.wrapType2 {
    pname = "helium";
    version = "git-${tag}";
    src = pkgs.fetchurl {
        url = "https://github.com/imputnet/helium-linux/releases/download/${tag}/helium-${tag}-x86_64.AppImage";
        hash = "sha256-3j75w3LG5p3eQM7SW8eG/z0/HmMDjElBF4wHDYqscD8=";
    };
}
