# EC2 sandbox sync: Tailscale + Syncthing

**Building a new quin? Use
[quin-rebuild-checklist.md](quin-rebuild-checklist.md)**, the operational path;
this doc is the reference behind it.

---

## Trust model

**Avalir is the central, trusted node.** Quins are ephemeral, there may be
more than one at a time, and they are semi-public (other devs may have
`sudo` there). Secrets must not land on a quin.

## Current working setup (folder IDs verified live on quin, 2026-09-18; archer-docs added 2026-09-30)

| Folder ID | Label | Path on quin |
|---|---|---|
| `proj-common` | repo-common | `~/common` |
| `work-ce` | work-ce | `~/work` |
| `workproj-ce` | repo-CE | `/var/local/CE-src` |
| `workproj-cheops` | repo-cheops | `/var/local/cheops` |
| `workproj-archer-boot` | repo-archer-boot | `/var/local/archer-boot` |
| `workproj-archer-docs` | repo-archer-docs | `/var/local/archer-docs` |

Syncthing on the quin binds **localhost only** (`127.0.0.1:8384`); the UI is
reached from Avalir over an SSH tunnel on port 8388. No Syncthing password is
set, so it must not be bound off-box.

**Tunnel over plain `ssh` via Tailscale.** `cessh` (at
`/var/local/CE-src/devtools/cessh`) also works from Avalir, but **only when the
AWS credentials have been refreshed**: treat it as the fallback for exigent
circumstances, e.g. when Tailscale itself is the thing that is broken.

## Installation

**Use [ec2-sync-bootstrap.sh](ec2-sync-bootstrap.sh).** It installs and
configures both Tailscale and Syncthing, and as of 2026-09-18 pins
`SYNCTHING_VERSION=v1.30.0`.

> **Never install Syncthing v2, and never restore the "latest release" GitHub
> lookup that used to select it.** The cluster (Avalir, Haven, Zadash) is
> aligned on the v1.x series and cannot talk to v2; a v2 quin splits the
> cluster. See
> [quin-syncthing-downgrade.md](quin-syncthing-downgrade.md) for the rollback
> and [syncthing-troubleshooting.md](syncthing-troubleshooting.md) for the
> cluster baseline. **Disable auto-upgrade**, or it silently rolls forward
> again.

- `loginctl enable-linger $USER` is required, or the Syncthing user service
  will not run without an active login session.
- The service unit lives at `~/.config/systemd/user/syncthing.service`.
- After the folder shares are accepted, **set the rescan interval to 600** on
  `workproj-ce` and `proj-common`. It is a per-device setting and a fresh
  install defaults to 3600.

## Device pairing

Deliberately semi-automated: the quin's bootstrap installs and starts the
services, then a human approves the new device on Avalir and shares the folders
with it. Manual approval keeps unapproved devices out of the mesh.

## Secrets

**Credentials live in `private/` files**, which are kept out of the public
`barefootcoder/common` repo. See
[private/ec2-sync-credentials.md](private/ec2-sync-credentials.md) for the
Tailscale auth key, instance ID and device IDs, and `private/api-keys.md` for
Syncthing API keys. Placeholders in the bootstrap script
(`<AVALIR_DEVICE_ID>`, `<TAILSCALE_IP>`) resolve from there.

Note that the Tailscale auth key **expires every 90 days**.

Don't go looking for the GPG files an earlier design called for
(`bootstrap/secrets.env.gpg`, `keys/`, `sync-approve.sh`): never built,
replaced by `private/`.

## Known gap: `.stignore` was never created

There is no `~/common/.stignore` as of 2026-09-18, so `.swp` files and
Syncthing sync-conflict copies of them sync. Tracked in [TODO.md](TODO.md).

## Automation roadmap (designed, not built)

- **Auto-accept folders**: set `autoAcceptFolders` on the quin's device entry in
  Avalir's Syncthing config, so shares land without a second manual step.
- **API-based device addition**: the quin `PUT`s its own device ID to Avalir's
  REST API (`/rest/config/devices`). Needs an API key on the quin, which
  conflicts with "secrets must not land on a quin".
- **Cleanup on termination**: a shutdown-ordered systemd unit that `DELETE`s the
  device from Avalir. Ephemeral Tailscale keys already self-clean; Syncthing has
  no built-in device expiry.
