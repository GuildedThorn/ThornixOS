{ inputs, ... }:
{
  nixos.modules.services-hydra-forge =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.thorn.forgePromotion;
      hostname = "forge.guildedthorn.arpa";
      stateDirectory = "/var/lib/thornix-promotion";
      inventory = import ../../hosts/inventory.nix;
      inventoryNames = lib.sort builtins.lessThan (builtins.attrNames inventory);
      productionHosts = lib.filter (name: inventory.${name}.production) inventoryNames;
      expectedProductionJobs = map (name: "production.${name}") productionHosts;
      expectedProductionJobsFile = pkgs.writeText "thornix-production-jobs" (
        lib.concatMapStrings (job: "${job}\n") expectedProductionJobs
      );
      # Pin GitHub's published Ed25519 host key rather than trusting DNS or
      # accepting a first-seen key on the machine that controls production.
      githubKnownHosts = pkgs.writeText "thornix-github-known-hosts" ''
        github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
      '';
      promote = pkgs.writeShellApplication {
        name = "thornix-promote-production";
        runtimeInputs = with pkgs; [
          cachix
          coreutils
          curl
          git
          jq
          nix
          openssh
        ];
        text = ''
          set -o errexit -o nounset -o pipefail

          repository=${lib.escapeShellArg "${stateDirectory}/repository"}
          remote=git@github.com:GuildedThorn/ThornixOS.git

          export HOME=${lib.escapeShellArg stateDirectory}
          export XDG_CACHE_HOME="$HOME/.cache"
          export GIT_TERMINAL_PROMPT=0
          export GIT_SSH_COMMAND="${pkgs.openssh}/bin/ssh -F /dev/null -i $CREDENTIALS_DIRECTORY/github-deploy-key -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o GlobalKnownHostsFile=/dev/null -o UserKnownHostsFile=${githubKnownHosts}"

          if [[ ! -d "$repository/.git" ]]; then
            git clone --filter=blob:none --no-checkout "$remote" "$repository"
          fi

          git -C "$repository" remote set-url origin "$remote"
          git -C "$repository" fetch --prune origin \
            '+refs/heads/main:refs/remotes/origin/main'

          if ! git -C "$repository" fetch origin \
            '+refs/heads/production:refs/remotes/origin/production'; then
            echo "production does not exist yet; leave GitHub bootstrap CI enabled" >&2
            exit 0
          fi

          main_commit=$(git -C "$repository" rev-parse refs/remotes/origin/main)
          production_commit=$(git -C "$repository" rev-parse refs/remotes/origin/production)
          if [[ "$main_commit" == "$production_commit" ]]; then
            exit 0
          fi
          if ! git -C "$repository" merge-base --is-ancestor \
            "$production_commit" "$main_commit"; then
            echo "refusing non-fast-forward production history" >&2
            exit 1
          fi

          # Prefer the newest completed main evaluation, but walk back through
          # recent evaluations so frequent pushes cannot starve an earlier
          # known-good revision. Every expected production job must be present,
          # finished, and successful; validation/template jobs do not gate the
          # production fleet.
          hydra_api=http://127.0.0.1:3000
          expected_jobs_file=${lib.escapeShellArg (toString expectedProductionJobsFile)}
          candidate=
          candidate_builds_json=
          for page in 1 2 3; do
            evals_json=$(curl --fail --silent --show-error \
              --connect-timeout 3 --max-time 30 \
              --header 'Accept: application/json' \
              "$hydra_api/jobset/thornixos/main/evals?page=$page")
            eval_count=$(jq --raw-output '.evals | length' <<< "$evals_json")

            while IFS=$'\t' read -r eval_id flake_ref; do
              if [[ ! "$flake_ref" =~ ^github:GuildedThorn/ThornixOS/([0-9a-f]{40})(\?.*)?$ ]]; then
                continue
              fi
              revision=''${BASH_REMATCH[1]}

              if [[ "$revision" == "$production_commit" ]] \
                || ! git -C "$repository" merge-base --is-ancestor \
                  "$production_commit" "$revision" \
                || ! git -C "$repository" merge-base --is-ancestor \
                  "$revision" "$main_commit"; then
                continue
              fi

              builds_json=$(curl --fail --silent --show-error \
                --connect-timeout 3 --max-time 30 \
                --header 'Accept: application/json' \
                "$hydra_api/eval/$eval_id/builds")
              complete=true
              while IFS= read -r expected_job; do
                [[ -n "$expected_job" ]] || continue
                build_state=$(jq --raw-output --arg job "$expected_job" '
                  [.[] | select(.job == $job)] as $matches
                  | if ($matches | length) != 1 then "missing"
                    elif $matches[0].finished != 1 then "unfinished"
                    elif $matches[0].buildstatus != 0 then "failed"
                    elif ([$matches[0].buildoutputs[]?.path] | length) == 0 then "no-output"
                    else "succeeded"
                    end
                ' <<< "$builds_json")
                if [[ "$build_state" != succeeded ]]; then
                  printf 'Hydra evaluation %s job %s is %s\n' \
                    "$eval_id" "$expected_job" "$build_state"
                  complete=false
                  break
                fi
              done < "$expected_jobs_file"

              if [[ "$complete" == true ]]; then
                candidate=$revision
                candidate_builds_json=$builds_json
                break
              fi
            done < <(jq --raw-output '.evals[] | [.id, .flake] | @tsv' <<< "$evals_json")

            if [[ -n "$candidate" ]]; then
              break
            fi
            if ((eval_count < 20)); then
              break
            fi
          done

          if [[ -z "$candidate" ]]; then
            echo "Hydra has not completed every production job for a revision newer than production"
            exit 0
          fi

          mapfile -t output_paths < <(
            jq --raw-output --rawfile expected "$expected_jobs_file" '
              ($expected | split("\n") | map(select(length > 0))) as $jobs
              | .[]
              | select(.job as $job | $jobs | index($job))
              | .buildoutputs[]?.path
            ' <<< "$candidate_builds_json" | sort --unique
          )
          if ((''${#output_paths[@]} == 0)); then
            echo "Hydra reported success without any production output paths" >&2
            exit 1
          fi
          for output_path in "''${output_paths[@]}"; do
            nix-store --check-validity "$output_path"
          done

          # Confirm every production closure is present in Cachix before
          # comin can observe the branch update.
          CACHIX_AUTH_TOKEN="$(<"$CREDENTIALS_DIRECTORY/cachix-token")"
          export CACHIX_AUTH_TOKEN
          cachix push guildedthorn "''${output_paths[@]}"

          git -C "$repository" push origin \
            "$candidate:refs/heads/production"
          printf 'Promoted ThornixOS production to %s\n' "$candidate"
        '';
      };
    in
    {
      options.thorn.forgePromotion = {
        enable = lib.mkEnableOption "Hydra-backed ThornixOS production promotion";
        githubDeployKeyFile = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default = null;
          description = "Repository-scoped GitHub SSH deploy key with write access to ThornixOS.";
        };
        cachixTokenFile = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default = null;
          description = "Cachix auth token used to publish successful production closures.";
        };
      };

      config = lib.mkMerge [
        {
          services.hydra = {
            enable = true;
            hydraURL = "https://${hostname}";
            notificationSender = "hydra@guildedthorn.arpa";
            listenHost = "127.0.0.1";
            port = 3000;
            useSubstitutes = true;
            minimumDiskFree = 20;
            minimumDiskFreeEvaluator = 10;

            # The Rust evaluator reads these only from evaluator.toml; keeping
            # them in hydra.conf silently falls back to one 4096 MiB worker.
            evaluatorPackage = pkgs.hydra-evaluator.overrideAttrs (oldAttrs: {
              # Hydra hard-codes a separate ten-minute limit for helper
              # processes. ThornixOS's flake metadata resolution can exceed
              # that after an input bump, before eval_timeout applies.
              postPatch = (oldAttrs.postPatch or "") + ''
                substituteInPlace subprojects/hydra-evaluator/src/main.rs \
                  --replace-fail \
                    'std::time::Duration::from_mins(10)' \
                    'std::time::Duration::from_mins(30)'
              '';
            });
            evaluatorSettings = {
              allow_import_from_derivation = false;
              evaluator_workers = 4;
              evaluator_max_memory_size = 5000;
              max_concurrent_evals = 1;
              eval_timeout = 7200;
            };

            # Forge runs with IPv6 disabled; the new listeners (gRPC, REST,
            # WebSocket) default to [::1] and fail to bind there.
            queueRunner = {
              grpc.address = "127.0.0.1";
              rest.address = "127.0.0.1";
              settings = {
                # Honour the builder's advertised maxJobs so slots match the
                # builder config below instead of the Static (unlimited) default.
                machineFreeFn = "DynamicWithMaxJobLimit";
              };
            };
            ws.bind.address = "127.0.0.1";
          };

          # gRPC build agent, replacing the removed buildMachinesFiles /
          # nix.buildMachines config. Connects to the queue runner's gRPC
          # endpoint on IPv4 loopback; no auth token needed on a single host.
          services.hydra-builder = {
            enable = true;
            queueRunnerAddr = "http://127.0.0.1:50051";
            settings = {
              maxJobs = 4;
              # Default picks up config.nix.settings.cores (= 4).
              speedFactor = 1;
            };
          };

          # Flake jobsets evaluate in restricted mode. Permit only the URI
          # families used by ThornixOS inputs; local paths remain forbidden.
          #
          # Forge is itself a Proxmox guest with nested VMX passed through
          # (see hosts/forge/proxmox.nix). NixOS tests declare the kvm system
          # feature, so load the guest KVM module and bind its device into
          # the sandbox; without this they silently fall back to slow TCG and
          # the boot-smoke driver times out before the guest shell starts.
          boot.kernelModules = [ "kvm-intel" ];
          nix.settings = {
            # The '?' marks the device optional so unrelated builds still
            # run if nested virtualization is unavailable; the boot-smoke
            # test then falls back to slow TCG and fails loudly instead of
            # every sandboxed build failing on a missing bind mount.
            extra-sandbox-paths = [ "/dev/kvm?" ];
            allowed-uris = [
              "github:"
              "https://github.com/"
              "https://channels.nixos.org/"
              "git+https://github.com/"
              "git+https://codeberg.org/"
              # Aethralis CI: jobsets evaluate flakes from the LAN Forgejo
              # (git+https fetches need the same allowance as evaluation).
              "https://forgejo.guildedthorn.arpa/"
              "git+https://forgejo.guildedthorn.arpa/"
            ];
            # Aethralis plugin CI runs gradle builds that must reach
            # reposilite/papermc/mavenCentral at build time, and their
            # net.aethralis sibling deps are mutable snapshots (no stable
            # hashes to vendor). Sandboxing off is the price of non-hermetic
            # JVM CI on this host; NixOS builds are unaffected (fetchers
            # keep network regardless of the sandbox).
            sandbox = false;
            # Forge runs 12 vCPU and 32 GiB RAM. Four concurrent four-core
            # builds keep the queue moving without starving the evaluator;
            # daily GC bounds the working set on the 250G builder disk.
            max-jobs = 4;
            cores = 4;
            # Hydra's module forces keep-derivations on, which transitively
            # retains the whole build-time .drv/tooling graph and outgrows
            # the builder disk. Keep the outputs promotion needs
            # (keep-outputs) but let GC reclaim the build-only graph.
            keep-derivations = lib.mkForce false;
          };

          # Shared Gradle home for Aethralis CI builds. All gradle derivations
          # (sandbox=false) reuse one module cache + wrapper dists, so maven
          # central is hit once per artifact instead of once per build —
          # central rate-limits this host's egress IP (429s) under load.
          # Owned by the builder user; gradle handles concurrent access.
          systemd.tmpfiles.rules = [
            "d /var/lib/hydra-gradle-home 0755 hydra-builder hydra -"
          ];

          # Hydra maintains GC roots for retained builds. Collect everything
          # else daily so transient source/build paths cannot strand the
          # queue runner at its free-space safety threshold.
          programs.nh.clean.dates = lib.mkForce "*-*-* 04:30:00";
          nix.optimise = {
            automatic = true;
            dates = "Sun *-*-* 05:30:00";
            randomizedDelaySec = "30min";
          };

          # Two complete evaluations preserve a known-good rollback without
          # pinning five copies of every fleet closure. Enforce this in the
          # database before Hydra refreshes its GC roots so the ordinary Nix
          # collector can actually reclaim superseded builds.
          systemd.services = {
            # nixpkgs' check-space unit only ever stops the Hydra services.
            # A manual `systemctl stop` defeats Restart=always, so once the
            # store dipped under 20G the queue runner stayed dead with a full
            # queue and no evaluation could ever produce a promotable
            # revision. Mirror the thresholds with else-branches that start
            # the services again the moment space recovers.
            hydra-check-space = {
              description = "Guard Hydra against a full /nix/store";
              serviceConfig.ExecStart = lib.mkForce (
                pkgs.writeShellScript "hydra-check-space" ''
                  free=$(( $(stat -f -c '%a' /nix/store) * $(stat -f -c '%S' /nix/store) ))

                  if [ "$free" -lt $((20 * 1024**3)) ]; then
                    echo "stopping Hydra queue runner due to lack of free space..."
                    systemctl stop hydra-queue-runner.service || true
                  else
                    echo "starting Hydra queue runner, free space is sufficient..."
                    systemctl start hydra-queue-runner.service || true
                  fi

                  if [ "$free" -lt $((10 * 1024**3)) ]; then
                    echo "stopping Hydra evaluator due to lack of free space..."
                    systemctl stop hydra-evaluator.service || true
                  else
                    echo "starting Hydra evaluator, free space is sufficient..."
                    systemctl start hydra-evaluator.service || true
                  fi
                ''
              );
            };

            hydra-retention-policy = {
              description = "Enforce bounded Hydra evaluation retention";
              wantedBy = [ "multi-user.target" ];
              before = [ "hydra-update-gc-roots.service" ];
              after = [ "hydra-init.service" ];
              requires = [ "hydra-init.service" ];
              serviceConfig = {
                Type = "oneshot";
                User = "hydra";
                Group = "hydra";
                RemainAfterExit = true;
              };
              script = ''
                ${config.services.postgresql.package}/bin/psql \
                  --dbname hydra \
                  --set ON_ERROR_STOP=1 \
                  --command \
                    "UPDATE jobsets SET keepnr = 2 WHERE project = 'thornixos' AND name = 'main' AND keepnr <> 2"
              '';
            };

            hydra-update-gc-roots = {
              after = [ "hydra-retention-policy.service" ];
              requires = [ "hydra-retention-policy.service" ];
            };
          };

          # Logs are shipped to the SOC. Keep only a useful local recovery
          # window on the build node, where closures should own the disk.
          security.auditd.settings = {
            max_log_file = 50;
            num_logs = 6;
          };
          services.journald.settings.Journal = {
            SystemMaxUse = "1G";
            RuntimeMaxUse = "128M";
            MaxRetentionSec = "7day";
          };

          services.postgresqlBackup = {
            enable = true;
            databases = [ "hydra" ];
            startAt = "*-*-* 03:15:00";
            compression = "zstd";
            pgdumpOptions = "";
          };

          thorn.backup = {
            enable = true;
            schedule = "*-*-* 03:40:00";
            paths = [
              "/var/backup/postgresql"
              stateDirectory
            ];
            postgresDumps.hydra = "/var/backup/postgresql/hydra.sql.zstd";
          };

          thorn.acme = {
            enable = true;
            domain = hostname;
            group = config.services.nginx.group;
            reloadServices = [ "nginx.service" ];
          };

          services.nginx = {
            enable = true;
            recommendedProxySettings = true;
            recommendedTlsSettings = true;
            recommendedGzipSettings = true;
            virtualHosts.${hostname} = {
              serverName = hostname;
              forceSSL = true;
              useACMEHost = hostname;
              extraConfig = ''
                add_header X-Content-Type-Options "nosniff" always;
                add_header Referrer-Policy "same-origin" always;
                add_header Permissions-Policy "camera=(), microphone=(), geolocation=()" always;
              '';
              locations."/" = {
                proxyPass = "http://127.0.0.1:3000";
                proxyWebsockets = true;
              };
            };
          };

          environment.systemPackages = [ promote ];
        }

        (lib.mkIf cfg.enable {
          assertions = [
            {
              assertion = cfg.githubDeployKeyFile != null;
              message = "thorn.forgePromotion.githubDeployKeyFile is required";
            }
            {
              assertion = cfg.cachixTokenFile != null;
              message = "thorn.forgePromotion.cachixTokenFile is required";
            }
          ];

          users.groups.thornix-promoter = { };
          users.users.thornix-promoter = {
            isSystemUser = true;
            group = "thornix-promoter";
            home = stateDirectory;
          };

          services.cachix-watch-store = {
            enable = true;
            cacheName = "guildedthorn";
            cachixTokenFile = cfg.cachixTokenFile;
            compressionLevel = 8;
            jobs = 2;
          };

          systemd.services.thornix-promote-production = {
            description = "Promote the newest Hydra-verified ThornixOS production revision";
            wants = [ "network-online.target" ];
            after = [
              "hydra-queue-runner.service"
              "network-online.target"
            ];
            serviceConfig = {
              Type = "oneshot";
              User = "thornix-promoter";
              Group = "thornix-promoter";
              StateDirectory = "thornix-promotion";
              StateDirectoryMode = "0700";
              LoadCredential = [
                "github-deploy-key:${toString cfg.githubDeployKeyFile}"
                "cachix-token:${toString cfg.cachixTokenFile}"
              ];
              CapabilityBoundingSet = "";
              LockPersonality = true;
              NoNewPrivileges = true;
              PrivateDevices = true;
              PrivateTmp = true;
              ProtectClock = true;
              ProtectControlGroups = true;
              ProtectHome = true;
              ProtectHostname = true;
              ProtectKernelLogs = true;
              ProtectKernelModules = true;
              ProtectKernelTunables = true;
              ProtectSystem = "strict";
              ReadWritePaths = [ stateDirectory ];
              RestrictAddressFamilies = [
                "AF_INET"
                "AF_INET6"
                "AF_UNIX"
              ];
              RestrictRealtime = true;
              RestrictSUIDSGID = true;
              SystemCallArchitectures = "native";
              UMask = "0077";
            };
            script = lib.getExe promote;
          };

          systemd.timers.thornix-promote-production = {
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "10m";
              OnUnitInactiveSec = "10m";
              RandomizedDelaySec = "20s";
              Persistent = true;
              Unit = "thornix-promote-production.service";
            };
          };
        })
      ];
    };
}
