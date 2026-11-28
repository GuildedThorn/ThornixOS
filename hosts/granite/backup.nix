{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  backupReady = builtins.pathExists "${inputs.self}/hosts/granite/backup-secrets.yaml";
  jellyfinRoot = "/platter/services/jellyfin";
  seaweedRoot = "/.ix-apps/app_mounts/seaweedfs";
in
{
  # The TrueNAS apps now live here. SeaweedFS volume-data contains the fleet's
  # restic repositories, so it is deliberately not part of this snapshot:
  # backing the backup target up into itself would never be a recovery copy.
  # This still proves Jellyfin database and SeaweedFS metadata recovery.
  thorn.backup = lib.mkIf backupReady {
    enable = true;
    schedule = "*-*-* 04:15:00";
    paths = [
      jellyfinRoot
      "${seaweedRoot}/master-data"
      "${seaweedRoot}/filer-data"
      "${seaweedRoot}/admin-data"
      "${seaweedRoot}/worker-data"
    ];
    exclude = [
      "${jellyfinRoot}/cache"
      "${seaweedRoot}/master-data/m30301/m30301/log"
      "${seaweedRoot}/filer-data/filerldb2/07/LOG"
    ];
    # Do not stop SeaweedFS: its S3 gateway is the snapshot destination.
    quiesceServices = [ "jellyfin.service" ];
    restorePaths = [
      "${jellyfinRoot}/data/jellyfin.db"
      "${seaweedRoot}/master-data/m30301/m30301/conf"
    ];
    restoreValidationCommand = ''
      ${pkgs.sqlite}/bin/sqlite3 \
        "$RESTORE_ROOT${jellyfinRoot}/data/jellyfin.db" \
        'PRAGMA integrity_check;' \
        | ${pkgs.gnugrep}/bin/grep --fixed-strings --line-regexp ok >/dev/null
    '';
  };
}
