{ config, lib, ... }:
{
  system.activationScripts.power.text = lib.mkIf config.settings.macos.power.wakeOnLan (lib.mkAfter ''
    /usr/bin/pmset -c womp 1
  '');
}
