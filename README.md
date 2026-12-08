# linux-hosting-lab

![CI](https://github.com/harisasghar63/linux-hosting-lab/actions/workflows/ci.yml/badge.svg)

Operational tooling, runbooks and incident drills for Linux web and mail
hosting, built and tested on a two-VM Ubuntu lab.

Problems covered: disk and inode exhaustion, mail queue abuse, HTTP floods,
failed services, hung I/O, kernel changes and filesystem repair.

## Why this exists

Hosting incidents are usually solved with one-liners typed under pressure.
This repo turns those one-liners into **safe, tested, documented tools**:
read-only by default, dry-run before delete, confirmation prompts, and an
audit trail for firewall changes.

## Lab

```
┌──────────────┐   HTTP flood / tests   ┌──────────────────────────────┐
│ ops01 (VM2)  │ ─────────────────────▶ │ web01 (VM1)                  │
│ ab, scripts  │                        │ Apache+PHP, Postfix, nftables│
└──────────────┘                        └──────────────────────────────┘
```

Setup: [docs/lab-setup.md](docs/lab-setup.md)

## Tools

| Area   | Script                  | What it does                                                                         |
| ------ | ----------------------- | ------------------------------------------------------------------------------------ |
| Disk   | `disk-triage.sh`        | Read-only report: space, inodes, big dirs/files, journal, deleted-open files         |
| Disk   | `safe-log-truncate.sh`  | Truncate oversized logs in place (threshold, dry-run)                                |
| Disk   | `tmp-cleanup.sh`        | Age-based temp cleanup that skips systemd private dirs                               |
| Mail   | `mailq-top-senders.sh`  | Queue breakdown, top senders/domains/deferral reasons, originating PHP scripts       |
| Mail   | `mailq-purge.sh`        | Targeted purge by sender, bounces, or deferral reason                                |
| Web    | `apache-top-hits.sh`    | Top IPs (with rDNS), vhosts, paths, status codes, WordPress brute-force              |
| Web    | `ip-ban.sh`             | nftables bans with auto-expiry, crawler verification, self-ban protection, audit log |
| System | `d-state-check.sh`      | D-state process check with monitoring-style exit codes                               |
| System | `service-health.sh`     | Check and restart systemd units by pattern, with journal context                     |
| System | `kernel-set-default.sh` | Set GRUB default kernel via drop-in, with verification                               |

Every script supports `-h`. Destructive scripts support `-n` (dry run) and `-y`.

## Quick start

```bash
git clone https://github.com/harisasghar63/linux-hosting-lab.git
cd linux-hosting-lab
sudo ./scripts/disk/disk-triage.sh /var
sudo ./scripts/mail/mailq-purge.sh -n -D      # preview, then drop -n
```

## Runbooks and incidents

- [runbooks/](runbooks/): step-by-step response for each alert type
- [docs/incidents/](docs/incidents/): write-ups of incidents simulated in the lab

## Engineering standards

- `set -euo pipefail`, shared library in `lib/common.sh`
- ShellCheck-clean, unit tests with bats-core
- CI on every push and pull request (GitHub Actions)
- Feature branches + pull requests, conventional commits

## Testing

```bash
sudo apt install shellcheck bats
make check
```

## License

MIT
