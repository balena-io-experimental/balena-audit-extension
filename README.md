# meta-audit

A balenaOS **hostapp extension** that adds the Linux Audit framework to the host OS.

It ships `auditd` and its userspace tools (`auditctl`, `ausearch`, `aureport`,
`autrace`) plus the audisp plugin set, sends audit events to the host journal, and
loads a ruleset at boot.

**Prerequisite:** the host kernel must have `CONFIG_AUDIT=y` and
`CONFIG_AUDITSYSCALL=y`. This extension is userspace only — it ships no kernel and
cannot add audit to a kernel built without it. Check the device type first:

```bash
zcat /proc/config.gz | grep -E 'CONFIG_AUDIT|AUDITSYSCALL'
```

Both symbols are on for `raspberrypi5` (aarch64) and `generic-amd64` (x86_64),
even though meta-balena's `BALENA_CONFIGS[audit]` asks for them to be off —
balena's integrity and LSM config appears to `select` `AUDIT` back on, and
`do_kernel_resin_checkconfig` only warns when an `=n` request fails to stick. That
is not a guarantee for every family, hence the check. On a kernel without them
`auditd` fails to open its netlink socket and exits, visible in
`journalctl -u auditd`.

The layer is device-type generic. It is a staging ground: the classes and recipes
here are laid out to match `meta-balena-common`, and move there once
[meta-balena#3920](https://github.com/balena-os/meta-balena/pull/3920) lands.

For how hostapp extensions are built in general, read
`docs/host-extensions-development.md` in meta-balena rather than this file.

---

## Contents

| Path | What it contributes |
|------|---------------------|
| `classes/balena-audit.bbclass` | The userspace payload: the audit packages, and the `/etc` handling they need |
| `recipes-core/images/balena-audit-extension.bb` | The extension image. Extend-only |
| `recipes-security/audit/audit_%.bbappend` | Configures the meta-oe `audit` recipe: dispatcher on, journal-only, ruleset installed |
| `recipes-security/audit/files/audit.rules` | The ruleset, installed as `/etc/audit/audit.rules` |
| `conf/templates/kirkstone/` | Build configuration, so the extension is not in the base OS image signature |

Depends on `meta-balena` (the extension classes) and
`meta-openembedded/meta-oe` (the `audit` recipe).

## Building

```bash
./balena-yocto-scripts/build/balena-build.sh -d raspberrypi5 -i balena-audit-extension \
    -g "-t layers/meta-audit/conf/templates/kirkstone"
```

Outputs `balena-audit-extension-<machine>.{tar.gz,docker}` under
`build/tmp/deploy/images/<machine>/`. Load the `.docker`, not the `.tar.gz`.

Before sideloading, check the labels: `io.balena.image.override` must be **absent
entirely** (its presence, at any value, is what makes an extension shadow host
files), and `io.balena.image.kernel-version` / `kernel-abi-id` must not appear on
the userspace extension. Then check the tarball contains `./etc/audit` and
nothing else under `./etc`, and no `./var` or `./run`.

## How it behaves on a device

`auditd` starts from the stock systemd unit; this layer adds no unit and no
drop-in.

Events reach the host journal through the dispatcher chain
`auditd → audisp-syslog → syslog(3) → /dev/log → systemd-journald`, so records
show up in `journalctl` and can be filtered by their rule key. There is no
`/var/log/audit/audit.log`: `write_logs` is off, because the extension ships no
`/var` and the journal is the only sink. Audit records do **not** reach the cloud
dashboard — the supervisor streams container stdout and managed-service logs, not
the host journal.

The ruleset loads from `/etc/audit/audit.rules` via the vendor unit's
`ExecStartPost`, and stays **mutable** (no `-e 2`): a container with
`cap_add: [AUDIT_CONTROL]` **and** `pid: host` can layer more rules at runtime
over `NETLINK_AUDIT`. `pid: host` is not optional — `audit_netlink_ok()` checks
the caller's PID namespace before it checks the capability. Path-based rules
(`-w`, `-F path=`) cannot be added that way: the kernel resolves the path in the
caller's mount namespace at insert time.

## The ruleset

Rules are cleared at load (`-D`), the backlog buffer is 8192, and overflow
triggers `printk` rather than a kernel panic (`-f 1`).

One watch, for now: `/mnt/boot/system-connections` (`-p wa`, key
`system_connections`) — NetworkManager profiles, so Wi-Fi credentials and
connectivity config, on the boot partition on every device type. A watch on a
directory covers its subtree.

Deliberately **no `-F arch=` syscall rules**. They are noisy — every syscall rule
is evaluated on every syscall of every process — and they are not portable:
syscall names differ per architecture (aarch64 has no `chown`; 32-bit arm does),
and `auditctl -R` stops at the first line it cannot parse, so one arch-wrong line
silently drops every rule after it. Keep that constraint when the ruleset grows,
and add new lines *after* the watches.

## Status

- **Verified:** on Raspberry Pi 5 (aarch64), through v2.
- The kernel prerequisite is **not** solved here, by choice. If a device type
  turns up with audit off, the fix is a config fragment merged through
  `kernel-balena-override` — which runs after meta-balena's config pass and
  hard-fails if a requested symbol does not land — carried by that BSP's
  extension kernel. `CONFIG_AUDITSYSCALL` would be needed even for a
  watches-only ruleset, because `-w` compiles down to an exit-filter path rule.
- Hostapp extensions are **experimental and sideload-only**. Label and removal
  semantics may still change; re-verify against upstream.
- There is **no clean development-time unload** of a sideloaded extension.
