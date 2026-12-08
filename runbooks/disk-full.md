# Runbook: Filesystem full

|            |                                                                         |
| ---------- | ----------------------------------------------------------------------- |
| **Alert**  | `FilesystemAlmostFull`: usage > 90% (warn) / > 97% (crit)               |
| **Impact** | Writes fail: logs stop, DBs crash, mail queue rejects, sites return 500 |
| **Tools**  | `disk-triage.sh`, `safe-log-truncate.sh`, `tmp-cleanup.sh`              |

## 1. Confirm

```bash
df -h /var ; df -i /var
```

Space and inodes are separate limits; either one at 100% blocks writes.

## 2. Diagnose (read-only)

```bash
sudo scripts/disk/disk-triage.sh -n 20 /var
```

Look for: one huge log, journal growth, container logs, old backups/archives,
and **deleted-but-open files** (space that `du` can't see but `df` counts).

## 3. Fix (least destructive first)

| Cause               | Action                                                      |
| ------------------- | ----------------------------------------------------------- |
| Huge active log     | `safe-log-truncate.sh -n -t 1G /var/log`, then without `-n` |
| Journal             | `journalctl --vacuum-size=500M`                             |
| Deleted-but-open    | `lsof +L1 /var` → restart the owning service                |
| /tmp full / inodes  | `tmp-cleanup.sh -n -a 120 /tmp`, then without `-n`          |
| Old kernels (/boot) | `apt autoremove --purge`                                    |

Never `rm` an active log: the space stays allocated until the process restarts.

## 4. Verify

`df -h /var` is below the warning threshold and the alert clears.

## 5. Prevent

- logrotate with `maxsize` for the offending log
- `SystemMaxUse=` in `/etc/systemd/journald.conf`
- Docker: `log-opts max-size` in `/etc/docker/daemon.json`
