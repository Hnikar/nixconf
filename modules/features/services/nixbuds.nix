{ inputs, ... }:
{
  flake.nixosModules.nixbuds =
    { ... }:
    {
      imports = [ inputs.nixbuds.nixosModules.default ];

      services.omarchpods = {
        enable = true;
        bluetooth.enable = true;
        ui.enable = true;
        webui.enable = true;
      };
    };
}
