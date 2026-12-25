{ ... }:
{
  flake.nixosModules.nixLd =
    { pkgs, ... }:
    {
      programs.nix-ld.enable = true;

      programs.nix-ld.libraries = with pkgs; [
        stdenv.cc.cc
        zlib
        glib
        krb5

        # OpenGL / DRM
        libGL
        libglvnd
        mesa
        libdrm

        # Fonts
        freetype
        fontconfig

        # X11
        libx11
        libxext
        libxrender
        libxrandr
        libxcursor
        libxi
        libxfixes
        libxcb
        libsm
        libice

        # Audio
        libpulseaudio

        # D-Bus
        dbus
      ];
    };
}
