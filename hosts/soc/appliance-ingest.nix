{ ... }:
{
  # Syslog → Loki ingest for the Pineapple, the remaining appliance that
  # cannot run Alloy. Its FreeBSD syslogd emits a non-standard RFC3164
  # without a hostname field (`<pri>TIMESTAMP tag: msg`), which Alloy's
  # strict syslog parser rejects. rsyslog fronts it: it accepts the TCP
  # datagrams on 5514, writes one file per source under /var/log/remote,
  # and Alloy tails those into Loki via the local write receiver.
  #
  # NixOS fleet hosts, including the firewall, ship journal and Suricata
  # events through their own Alloy configurations. hosts/soc/networking.nix
  # admits port 5514 only from the Pineapple address.
  services.rsyslogd = {
    enable = true;
    # Avoid duplicating all local journal and appliance events in
    # /var/log/messages; Loki is the durable searchable store.
    defaultConfig = "";
    extraConfig = ''
      module(load="imtcp")
      input(type="imtcp" port="5514")
      template(name="remotefile" type="string"
               string="/var/log/remote/%FROMHOST-IP%.log")
      if ($fromhost-ip != "127.0.0.1") then {
        action(type="omfile" dynaFile="remotefile"
               fileCreateMode="0644" dirCreateMode="0755")
        stop
      }
    '';
  };

  services.journald.settings.Journal = {
    SystemMaxUse = "2G";
    SystemKeepFree = "5G";
    MaxRetentionSec = "7day";
  };

  # Keep one week of compressed raw appliance files as a short local
  # recovery buffer; Loki is the durable searchable copy. HUP makes rsyslog
  # reopen each file after logrotate renames it.
  services.logrotate.settings."remote-appliance-syslog" = {
    files = "/var/log/remote/*.log";
    frequency = "daily";
    rotate = 7;
    compress = true;
    delaycompress = true;
    dateext = true;
    missingok = true;
    notifempty = true;
    create = "0644 root root";
    postrotate = "systemctl kill --signal=HUP syslog.service >/dev/null 2>&1 || true";
  };

  environment.etc."alloy/syslog.alloy".text = ''
    // Keep the appliance identity bounded while rsyslog writes one file
    // per source address.
    local.file_match "remote_syslog" {
      path_targets = [
        {
          "__path__" = "/var/log/remote/192.168.1.31.log",
          job        = "syslog",
          host       = "pineapple",
        },
      ]
    }

    loki.source.file "remote_syslog" {
      targets    = local.file_match.remote_syslog.targets
      forward_to = [loki.process.remote_syslog.receiver]
    }

    loki.process "remote_syslog" {
      // Use the event time preserved by rsyslog. If parsing ever fails,
      // keep the entry and fall back to its file-read time.
      stage.regex {
        expression = "^(?P<appliance_event_ts>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]+(?:\\.[0-9]+)?[+-][0-9]{2}:[0-9]{2})"
      }

      stage.timestamp {
        source            = "appliance_event_ts"
        format            = "RFC3339Nano"
        action_on_failure = "skip"
      }

      forward_to = [loki.write.soc.receiver]
    }
  '';
}
