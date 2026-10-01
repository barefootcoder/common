# Building a replacement quin: the manual checklist

Everything here is personal-environment setup that `$CHEOPSROOT/launch-ec2/quin`
does **not** do: that script is work-side only.

## Before you rebuild at all

**Blocker: get `~/local/data/screen-buflog/` archiving to S3 first.** It is
host-local data that a rebuild destroys, and there is currently no off-box
copy. Tracked in [TODO.md](TODO.md).

## The organizing principle

Most of your environment lives in the `~/common` Syncthing share and deploys
itself via `makeln`, so **if a fix can live in the repo, put it there instead of
here.** Tailscale and Syncthing are the exception: they are what that mechanism
runs on, and nothing provisions them.

---

## Phase 1: bootstrap (nothing else works until this is done)

**Use the existing tooling: do not do this from scratch.**
[ec2-sync-bootstrap.sh](ec2-sync-bootstrap.sh) (in this directory) installs and
configures both Tailscale and Syncthing on a new instance, and
[EC2-sync.md](EC2-sync.md) is the reference behind it. Credentials, device IDs
and the Tailscale auth key live in
[private/ec2-sync-credentials.md](private/ec2-sync-credentials.md); update that
file with the new instance's details once it is up.

### 1a. Tailscale

- Target state is SSH over Tailscale on port **8822** as `$CE_REMOTE_USERNAME`
  (currently `bburden`): not port 22, not `ubuntu`. That is what `term-quin`
  expects.
- **Do not advertise an exit node.** quin has been tried as one twice and it is
  settled policy not to: see the resolved 2026-09-03 item in [TODO.md](TODO.md).

### 1b. Syncthing

- Install **v1.30.0 specifically**, not the latest, and **disable auto-upgrade**
  before it checks. The rest of the cluster is on v1.x and cannot talk to v2.
- Accept the folder shares from Avalir. There are six; IDs and quin paths are
  in the [EC2-sync.md](EC2-sync.md) table: `proj-common`, `work-ce`,
  `workproj-ce`, `workproj-cheops`, `workproj-archer-boot`,
  `workproj-archer-docs`.
- **Move provisioning's clone aside before accepting `workproj-archer-docs`**,
  so Avalir's copy lands in an empty directory; two independent `.git/`s
  conflict (e.g. `.git/index`). Likely true of `/var/local/CE-src` too
  (untested).
- `.stignore` never syncs, so create `*.sw?` in each work-repo folder on the
  new quin. archer-docs hides `.stfolder`/`.stignore` from git via Avalir's
  uncommitted `.git/info/exclude` (redo it if that clone is recreated);
  cheops does so in its committed `.gitignore`.
- **Set the rescan interval to 600 on `workproj-ce` and `proj-common`.** It is a
  per-device setting and a fresh install defaults to 3600.

Failure modes for both are in
[syncthing-troubleshooting.md](syncthing-troubleshooting.md). If a box has
already self-upgraded to v2, the rollback procedure is
[quin-syncthing-downgrade.md](quin-syncthing-downgrade.md).

### 1c. Let `~/common` land, then run `makeln`

Once `proj-common` has synced, `makeln` creates the symlinks, installs the
crontab from `conf/crontab/quin.cron` + `default.cron`, and deploys the rc
files. It also runs automatically on every interactive tcsh start, so simply
logging in is usually enough; `~/common/makeln refresh` forces it.

**Verify the crontab took:**

```bash
crontab -l | grep screen-bufsave     # expect: screen-bufsave -ACq
```

---

## Phase 2: host-level state that never syncs

### 2a. Swap (do not skip: a quin with no swap will OOM-kill your screen session)

A fresh quin has **zero swap**, and an 8 GB t3a.large running the usual
workload sits at essentially 100% memory commitment. Background:
[summary:quin-screen-oom-kill.md](summary:quin-screen-oom-kill.md).

```bash
sudo fallocate -l 4G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo '/swapfile	none	swap	sw	0	0' | sudo tee -a /etc/fstab
```

Confirm with `swapon --show` (expect a 4G file entry) and `free -h`.
`findmnt --verify` will emit `[W] non-bind mount source /swapfile is a
directory or regular file`: that advisory is normal for file-backed swap and
is not an error.

### 2b. Cap the journal

journald ships with no `SystemMaxUse`, so it defaults to 10% of the filesystem:
roughly 3.8 GB on a 40 GB root disk that also has to hold the swapfile.

```bash
sudo sed -i.bak-$(date +%Y%m%d) 's/^#SystemMaxUse=$/SystemMaxUse=1G/' /etc/systemd/journald.conf
sudo systemctl restart systemd-journald
journalctl --disk-usage        # expect ~1.0G
```

1G buys about **15 days** of retention at quin's log rate. Do not cap much
tighter: the journal is what made the 2026-09-17 OOM diagnosable at all.

### 2c. npm global prefix

`~/.npmrc` sets `prefix=/var/npm`, but provisioning leaves `/var/npm` empty, so
npm ENOENTs on `/var/npm/lib` and `npx`/`ccusage` fail:

```bash
mkdir -p /var/npm/lib/node_modules /var/npm/bin
```

## Notes and corrections

- **Passwordless sudo works on quin, and a rebuild inherits it.** There is
  **no `NOPASSWD` line for `bburden`**: it comes from
  `%admin ALL=(ALL) NOPASSWD: ALL` in `/etc/sudoers.d/01-ce` combined with
  `bburden` being in group `admin` (505), both of them CE provisioning's doing.
  Confirm with `id` and a read of that sudoers file, not with a bare
  `sudo -n true`, which a cached sudo timestamp will fake.
- quin's perlbrew environment is reproduced by provisioning, so `launch-perl`
  finds it with no setup of your own.
- **`archer-docs:` comes from provisioning**: the cheops build clones it to
  `/var/local/archer-docs` on every sandbox (since 2026-09-30). Only the
  Syncthing share (1b) is yours to do.

## Candidates to push into cheops provisioning

Swap (2a), the journal cap (2b), and the `/var/npm` substructure (2c) are
mechanical enough to belong in `$CHEOPSROOT/launch-ec2/control-instance/build`
rather than in a human's hands.
