{ self, ... }:
{
  flake.nixosModules.wine =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [
        winetricks
        wineWow64Packages.stagingFull
      ];
    };
}
