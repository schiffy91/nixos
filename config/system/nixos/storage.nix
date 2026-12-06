{ config, lib, pkgs, utils, ... }:
let
  volumes = config.settings.disk.storage;
  each = make: lib.mapAttrsToList make volumes;
  container = volume: "/dev/disk/by-label/${volume.label}-crypt";
  mount = volume: "${utils.escapeSystemdPath volume.mountPoint}.mount";
  user = config.users.users.${config.settings.users.admin.username};
  withSteam = lib.optionalAttrs config.programs.steam.enable (lib.filterAttrs (_: volume: volume.steamLibrary) volumes);
  systemdArg = value: "\"${lib.replaceStrings [ "\\" "\"" "%" ] [ "\\\\" "\\\"" "%%" ] value}\"";
  stateDir = "/run/nixos-storage";
  # Non-blocking udev trigger: marks a volume dirty so its PathExists= unit runs
  # (or runs again once its current pass exits).
  trigger = pkgs.writeShellApplication {
    name = "storage-trigger";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      mkdir -p ${stateDir}
      : > "${stateDir}/check-$1"
    '';
  };
  markActive = pkgs.writeShellApplication {
    name = "storage-mark-active";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      mkdir -p ${stateDir}
      : > "${stateDir}/active-$1"
    '';
  };
  # Close the container once its last user lets go, so the same device can be opened again.
  # If a stop finishes after the device has already returned or been repaired, re-arm the
  # reconciler so a delayed stop can never leave a good device closed. Only fires after an
  # active unit stops (not after a failed start, e.g. wrong key).
  postStop = pkgs.writeShellApplication {
    name = "storage-post-stop";
    runtimeInputs = [ pkgs.coreutils pkgs.cryptsetup ];
    text = ''
      name="$1"
      container="/dev/disk/by-label/$2-crypt"
      cryptsetup close --deferred "$name" >/dev/null 2>&1 || true
      if [ -f "${stateDir}/active-$name" ]; then
        rm -f "${stateDir}/active-$name"
        if [ -b "$container" ] && cryptsetup isLuks "$container" 2>/dev/null; then
          mkdir -p ${stateDir}
          : > "${stateDir}/check-$name"
        fi
      fi
    '';
  };
  # Level-triggered convergence for one declared volume: handles events that arrive
  # while a prior stop or unmount is still running (where udev SYSTEMD_WANTS drops
  # start/fail with EDEADLK), stale active(exited) cryptsetup units after a manual
  # close, and reinserts while a pulled device's deferred close is still draining.
  reconcile = pkgs.writeShellApplication {
    name = "storage-reconcile";
    runtimeInputs = [ pkgs.coreutils pkgs.cryptsetup pkgs.gnugrep pkgs.lvm2.bin config.systemd.package ];
    text = ''
      name="$1"
      label="$2"
      mount_point="$3"
      key_file="$4"

      container="/dev/disk/by-label/$label-crypt"
      container_unit="$(systemd-escape --path --suffix=device "$container")"
      mount_unit="$(systemd-escape --path --suffix=mount "$mount_point")"
      mapper="/dev/mapper/$name"
      mapper_unit="$(systemd-escape --path --suffix=device "$mapper")"
      crypt_unit="systemd-cryptsetup@$name.service"
      check_file="${stateDir}/check-$name"
      waiting_file="${stateDir}/waiting-$name"

      # Clear the trigger before inspecting state so any event arriving during this
      # pass recreates $check_file and PathExists= runs another pass once we exit.
      rm -f "$check_file"
      udevadm settle --timeout=10 || true

      # udev runs RUN+= just before broadcasting the netlink event to systemd; wait
      # briefly for systemd to mark the container device plugged.
      ready=0
      for _ in $(seq 1 50); do
        if [ ! -b "$container" ]; then
          rm -f "$waiting_file"
          exit 0
        fi
        if systemctl is-active --quiet "$container_unit"; then
          ready=1
          break
        fi
        sleep 0.05
      done

      if [ "$ready" -ne 1 ] || [ ! -b "$container" ]; then
        rm -f "$waiting_file"
        exit 0
      fi

      if ! cryptsetup isLuks "$container" 2>/dev/null || [ ! -s "$key_file" ]; then
        rm -f "$waiting_file"
        exit 0
      fi

      mapper_matches_container() {
        [ -b "$mapper" ] || return 1
        local dm_info dm_kname want_kname want_sys slave slave_sys
        dm_info="$(dmsetup info "$name" 2>/dev/null)" || return 1
        if printf '%s\n' "$dm_info" | grep -q 'DEFERRED REMOVE'; then
          return 1
        fi
        dm_kname="$(basename "$(readlink -f "$mapper" 2>/dev/null)" 2>/dev/null)" || return 1
        want_kname="$(basename "$(readlink -f "$container" 2>/dev/null)" 2>/dev/null)" || return 1
        want_sys="$(readlink -f "/sys/class/block/$want_kname" 2>/dev/null)" || return 1
        [ -n "$dm_kname" ] && [ -n "$want_sys" ] || return 1
        for slave in "/sys/block/$dm_kname/slaves"/*; do
          [ -e "$slave" ] || continue
          slave_sys="$(readlink -f "$slave" 2>/dev/null)" || continue
          if [ "$slave_sys" = "$want_sys" ]; then
            return 0
          fi
        done
        return 1
      }

      # If $name is still occupied by a stale or deferred-remove mapping from a pulled
      # device, arm $waiting_file so dm remove wakes us the instant it finishes closing.
      wait_if_stale_mapper() {
        if dmsetup info "$name" >/dev/null 2>&1 && ! mapper_matches_container; then
          cryptsetup close --deferred "$name" >/dev/null 2>&1 || true
          mkdir -p ${stateDir}
          : > "$waiting_file"
          if dmsetup info "$name" >/dev/null 2>&1; then
            return 0
          fi
          for _ in $(seq 1 40); do
            [ ! -e "$mapper" ] && break
            sleep 0.05
          done
        fi
        rm -f "$waiting_file"
        return 1
      }

      if wait_if_stale_mapper; then
        exit 0
      fi

      # Use JOB_REPLACE (`systemctl start`/`restart`) so an in-flight stop is waited
      # out or cancelled instead of dropping the start with EDEADLK.
      if mapper_matches_container; then
        systemctl start "$crypt_unit" || true
      fi

      if [ ! -b "$container" ] || ! cryptsetup isLuks "$container" 2>/dev/null; then
        rm -f "$waiting_file"
        exit 0
      fi

      if wait_if_stale_mapper; then
        exit 0
      fi

      if ! mapper_matches_container; then
        if ! systemctl restart "$crypt_unit"; then
          if [ ! -b "$container" ] || ! cryptsetup isLuks "$container" 2>/dev/null; then
            rm -f "$waiting_file"
            exit 0
          fi
          wait_if_stale_mapper || true
          exit 0
        fi
      fi

      if [ ! -b "$container" ] || ! mapper_matches_container; then
        exit 0
      fi

      for _ in $(seq 1 40); do
        [ -b "$container" ] && [ -b "$mapper" ] || exit 0
        if systemctl is-active --quiet "$mapper_unit"; then
          break
        fi
        sleep 0.05
      done

      if [ -b "$container" ] && mapper_matches_container; then
        systemctl start "$mount_unit" || true
      fi
    '';
  };
in {
  config = lib.mkIf (volumes != { }) {
    environment.systemPackages = [ pkgs.cryptsetup pkgs.e2fsprogs ];  # preparing a volume makes its filesystem; a machine with no ext4 of its own has no mkfs.ext4
    # What `nixosctl storage` needs to know, a line for each volume: its name, the labels and paths above, the
    # one folder a device may hold and still be formatted with where that folder is on the Drive, and its owner.
    environment.etc."nixos-storage".text = lib.concatStrings (each (name: volume:
      lib.concatStringsSep "\t" [ name volume.label volume.mountPoint volume.keyFile volume.library volume.driveFolder user.name ] + "\n"));
    # Opened with the key file and never at boot's request: a volume that is not there costs
    # boot nothing. The rules below wake the reconciler whenever the device appears or changes.
    environment.etc.crypttab.text = lib.concatStrings (each (name: volume: "${name} ${container volume} ${volume.keyFile} luks,noauto,nofail\n"));
    services.udev.extraRules = lib.concatStrings (each (name: volume: ''
      ACTION!="remove", SUBSYSTEM=="block", ENV{ID_FS_TYPE}=="crypto_LUKS", ENV{ID_FS_LABEL}=="${volume.label}-crypt", TAG+="systemd", RUN+="${trigger}/bin/storage-trigger ${name}"
      ACTION=="remove", SUBSYSTEM=="block", KERNEL=="dm-[0-9]*", ENV{DM_NAME}=="${name}", TEST=="${stateDir}/waiting-${name}", RUN+="${trigger}/bin/storage-trigger ${name}"
    ''));
    # Mount units rather than fstab lines, for the lazy unmount: a pulled device must come
    # off its mount point at once even while something still holds a file on it.
    systemd.mounts = each (name: volume: {
      what = "/dev/mapper/${name}";
      where = volume.mountPoint;
      type = "ext4";
      options = "noatime";
      wantedBy = [ "dev-mapper-${name}.device" ];
      # Bound to the device itself as well as the opened container: the container outlives a
      # pulled device for as long as it is mounted, the device does not. Ordered after the
      # cryptsetup unit so stop unmounts lazily before detach runs, without binding to it so
      # a volume opened by hand with the password mounts too.
      bindsTo = [ "dev-mapper-${name}.device" "${utils.escapeSystemdPath (container volume)}.device" ];
      after = [ "dev-mapper-${name}.device" "${utils.escapeSystemdPath (container volume)}.device" "systemd-cryptsetup@${name}.service" ];
      unitConfig.StartLimitIntervalSec = 0;
      mountConfig.LazyUnmount = true;
    });
    systemd.paths = lib.mapAttrs' (name: _: lib.nameValuePair "storage-reconcile-${name}" {
      description = "Watch external storage trigger for ${name}";
      wantedBy = [ "sysinit.target" ];
      before = [ "systemd-udev-trigger.service" "sysinit.target" "shutdown.target" "umount.target" ];
      conflicts = [ "shutdown.target" "umount.target" ];
      unitConfig.DefaultDependencies = false;
      pathConfig = {
        PathExists = "${stateDir}/check-${name}";
        Unit = "storage-reconcile-${name}.service";
        TriggerLimitIntervalSec = 0;
      };
    }) volumes;
    systemd.services = lib.mkMerge [
      (lib.mapAttrs' (name: volume: lib.nameValuePair "storage-reconcile-${name}" {
        description = "Converge external storage ${name}";
        before = [ "shutdown.target" "umount.target" ];
        conflicts = [ "shutdown.target" "umount.target" ];
        unitConfig = {
          DefaultDependencies = false;
          StartLimitIntervalSec = 0;
        };
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${reconcile}/bin/storage-reconcile ${systemdArg name} ${systemdArg volume.label} ${systemdArg volume.mountPoint} ${systemdArg volume.keyFile}";
        };
      }) volumes)
      (lib.mapAttrs' (name: volume: lib.nameValuePair "systemd-cryptsetup@${name}" {
        overrideStrategy = "asDropin";
        unitConfig.StartLimitIntervalSec = 0;
        serviceConfig = {
          # Never hang on an interactive console prompt if the key file does not match:
          # manual unlock uses `nixosctl storage open`, and the reconciler must not block.
          ExecStart = [
            ""
            "${config.systemd.package}/bin/systemd-cryptsetup attach ${systemdArg name} ${systemdArg (container volume)} ${systemdArg volume.keyFile} luks,noauto,nofail,headless=1"
          ];
          ExecStartPost = "${markActive}/bin/storage-mark-active ${systemdArg name}";
          ExecStopPost = "-${postStop}/bin/storage-post-stop ${systemdArg name} ${systemdArg volume.label}";
        };
      }) volumes)
      # The boot password also opens a volume (so any machine can, by hand). Let the key files go first.
      { nixos-opportunistic-unlock.after = lib.mkIf config.settings.disk.encryption.opportunisticUnlock.enable (lib.concatMap (name: [ "storage-reconcile-${name}.service" "systemd-cryptsetup@${name}.service" ]) (lib.attrNames volumes)); }
      # Steam keeps its library in a folder of its own on the volume, and a running Steam is told when the
      # volume arrives, as SteamOS tells it about a card it mounts itself. Steam then lists the volume under
      # Storage and remembers it; it is not told when the volume goes, so a restart does not make it forget.
      (lib.mapAttrs' (name: volume: lib.nameValuePair "storage-steam-library-${name}" {
        description = "Steam's library on ${volume.mountPoint}";
        wantedBy = [ (mount volume) ];
        bindsTo = [ (mount volume) ];
        after = [ (mount volume) ];
        environment.XDG_RUNTIME_DIR = "/run/user/${toString user.uid}";
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          User = user.name;
          TimeoutSec = 60;
          ExecStartPre = "+${pkgs.coreutils}/bin/install -d -o ${user.name} -g ${user.group} -m 0755 ${volume.mountPoint}/steam";  # as root: the volume's top folder is root's
          # A Steam that is not running reads its own list when it starts. Each % is doubled: systemd reads one as a specifier.
          ExecStart = "-${config.programs.steam.package}/bin/steam -ifrunning steam://addlibraryfolder/${lib.replaceStrings [ "%" ] [ "%%" ] (lib.strings.escapeURL "${volume.mountPoint}/steam")}";
        };
      }) withSteam)
    ];
    systemd.tmpfiles.rules = [ "d ${stateDir} 0755 root root -" ] ++ each (_: volume: "d ${volume.mountPoint} 0755 root root -");
    settings.apps.utils.nixosctl.tray.status = lib.mapAttrs' (name: _: lib.nameValuePair "Storage ${name}" {
      run = "nixosctl storage state ${name}";
      attention = "nixosctl storage is ${name} locked";  # attached and not opened: it waits for its password
    }) volumes;
  };
}
