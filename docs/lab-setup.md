# Lab setup

| VM  | Hostname | Role                                                             |
| --- | -------- | ---------------------------------------------------------------- |
| VM1 | `web01`  | Apache + PHP, Postfix, nftables, fail2ban: the "production" host |
| VM2 | `ops01`  | Traffic generator / attacker, later the monitoring host          |

Both run Ubuntu Server 24.04 LTS, 2 vCPU / 2 GB RAM / 20 GB disk.

## web01

```bash
sudo apt update
sudo apt install -y apache2 php libapache2-mod-php postfix jq nftables \
  fail2ban xfsprogs lsof shellcheck bats git
# Postfix: choose "Internet Site". For mail-queue drills:
sudo postconf -e 'relayhost = [192.0.2.1]' && sudo systemctl reload postfix
```

Two test vhosts (`site1.lab.test`, `site2.lab.test`) log to
`/var/log/apache2/other_vhosts_access.log` in `vhost_combined` format.

## ops01

```bash
sudo apt install -y apache2-utils   # provides ab
# simulate a flood against web01:
ab -n 20000 -c 50 -H 'Host: site1.lab.test' http://WEB01_IP/xmlrpc.php
```

## Drills

| Drill            | Break it                                           | Fix it with                              |
| ---------------- | -------------------------------------------------- | ---------------------------------------- |
| Disk full        | `lab/simulate/fill-disk.sh -p 99 /mnt/scratch`     | `disk-triage.sh`, `safe-log-truncate.sh` |
| Inodes exhausted | `fill-disk.sh -i 400000 /mnt/scratch`              | `tmp-cleanup.sh`, `df -i`                |
| Deleted-but-open | `fill-disk.sh -o /mnt/scratch`                     | `lsof +L1`, restart/kill holder          |
| Mail queue flood | `flood-mailq.sh -c 500`                            | `mailq-top-senders.sh`, `mailq-purge.sh` |
| HTTP flood       | `ab` from ops01                                    | `apache-top-hits.sh`, `ip-ban.sh`        |
| Service down     | `systemctl kill apache2`                           | `service-health.sh -r 'apache2*'`        |
| XFS repair       | unmount scratch, `xfs_repair -n` then `xfs_repair` | `runbooks/fs-repair-xfs.md`              |
