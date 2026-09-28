# Home Network — Outstanding Tasks

Follow-up work deferred from previous sessions. The `x-aidoc-project`
skill scans this file on load and surfaces due/pending items.

## Outstanding

- **2026-09-29**: **Decide whether to keep Haven's 25W PL2 cap, and how to make
  it permanent.** Set by hand 2026-09-28 after the 2026-09-27 map-site crash
  (README "Current Status"), on **both** RAPL interfaces:
  `echo 25000000 | sudo tee /sys/class/powercap/{intel-rapl:0,intel-rapl-mmio:0}/constraint_1_power_limit_uw`.
  A sysfs write, so **a reboot undoes it**. A detached change-only watcher
  (also gone at reboot) logs all four PL1/PL2 values to
  `~/local/log/rapl-watch.log`.
  **Load-tested: it holds sustained load, with a ~100ms lag.** Two busy
  threads settled at 25 – 27.5W; eight threads spiked to 34W in the first
  100ms. So each sudden load step still overshoots briefly, but the 5 – 7 s
  bursts behind the crash should be held to ~26W. That is judged from four
  runs, not tested against a real map-site load. MSR 0x610 decodes as PL2
  25.0W, enable=1, clamp=1, lock=0. Three checks: (1) the watcher log shows
  neither PL2 reverted from 25W (thermald moved only MMIO PL1, 10 – 15W,
  during the tests); (2) viv-mon's `pkg=` stays at ~27W or below since 00:48,
  where a lone sample above is the expected overshoot but a run of them means
  it is not holding; (3) the user has not found Haven sluggish, map-site loads
  especially. Then persist it: a `termstart` line if nothing reverts it, a
  periodic re-apply if something does.
  _(added 2026-09-28 during the PL2 cap trial)_

- **2026-10-03**: Buy and fit the Internet UPS's replacement battery, an **APC
  RBC17** (12V 9Ah sealed lead-acid, F2 terminals, user-replaceable). Until it
  is replaced the UPS is not really providing protection: a battery that fails
  its self-test is one that drops the load on the next transfer, which is
  precisely the 2026-08-26 incident. Shut Nakama down gracefully before the swap
  (`ssh nakama sudo poweroff`, ~70 s), since killing the UPS takes the router
  and modem with it, then confirm afterwards with `upscmd -u <nut-user> -p <nut-pass>
  qnapups@nakama test.battery.start.quick`, looking for `ups.test.result: Done
  and passed`. Worth deciding rather than defaulting into: a genuine cartridge
  runs $65-85 against roughly $90-130 for a whole new BE850G2, and at 4.5 years
  this unit's electronics are unproven even though the battery is the confirmed
  fault. Background:
  [summary:internet-ups-battery-failure.md](summary:internet-ups-battery-failure.md).
  _(added 2026-09-19 after the fault-siren incident; two-week window set by the user)_

- **anytime (needs a deliberate time window, per the user's own practice)**: Decide
  on the **Vivaldi 7.9 to 8.x upgrade**. Both boxes are `apt-mark hold`ed at
  **7.9.3970.64/.67** (7.9 shipped 2026-03-19); current stable as of 2026-09-21 is
  **8.2.4133.68**, riding Chromium 152 ESR. So we are **three major versions and
  roughly six months behind**. Verdict on the issues in play: **irrelevant to the
  mic fault** (nothing in 8.0 – 8.2 touches capture-device selection; the root
  cause is PulseAudio's, not Vivaldi's), and **ambiguous-to-unhelpful on the video
  freeze**, since 8.2 does carry real Linux media work
  (`[Linux][Media] Open media video formats will not play on modern distros
  VB-131482`, plus an FFmpeg rebase on Chromium 152) but nothing naming the
  freeze/desync signature, and no new Vivaldi-specific GPU flags (the
  finer-grained middle-ground flags are stock Chromium and already available on
  7.9). **The real cost is exactly the thing the user upgrades reluctantly for:**
  8.0 is the "Unified" redesign, the biggest UI overhaul in Vivaldi's history, with
  all toolbars on one edge-to-edge surface and six preset layouts, and forum users
  explicitly report it **breaking custom CSS mods**. The CSS-mod entry point also
  appears to have moved from `chrome://flags/#vivaldi-css-mods` to
  `vivaldi://experiments` plus Settings -> Appearance -> Custom UI Modifications,
  so budget real time to rework `~/common/vivaldi-patch/`. **Recommendation: do
  not upgrade for these issues, since it fixes none of them; upgrade when a layout
  repair window exists, and treat the security currency of Chromium 152 as the
  actual reason to do it.** _(added 2026-09-21 during the Haven mic diagnosis)_

- **2026-12-21 (recurring, quarterly)**: **Vivaldi release watch.** Both boxes are
  `apt-mark hold`ed on **7.9** and that is a deliberate, documented hold, not
  drift: see `summary:vivaldi-7.9-upgrade-and-haven-instability.md`, which pinned
  against **8.0**'s "Unified" UI redesign because it touches the exact tab/chrome
  surface the CSS mods target, and separately notes 8.0's tab-engine rewrite broke
  tab-open positioning in some setting combos. The plan is to stay put and check
  in, not to upgrade on a schedule.

  **THE ONE BLOCKER is a single crisp test: can the release produce the required
  toolbar order natively?** Order, criterion, reference screenshot and why it is
  not negotiable are all in the "layout constraint" section of
  `summary:vivaldi-7.9-upgrade-and-haven-instability.md`. If yes, the blocker is
  gone and upgrading becomes a normal conversation.

  Each check, report three things: (1) has the tab-bar ordering constraint become
  satisfiable natively; (2) has anything shipped that he would actually *want*,
  which is the other trigger for a pros-and-cons conversation; (3) how far behind
  the Chromium base now is, since security currency is the one cost that
  compounds while sitting still.

  **Two things that will eventually force the issue regardless**, so watch for
  them rather than waiting to be surprised: an extension he depends on dropping
  backward compatibility (has not happened in a while, but he expects it), and a
  Chromium vulnerability severe enough that sitting on 7.9 stops being defensible.
  Treat the latter as a circuit breaker that overrides the hold.

  Usage complaints on 7.9 are otherwise minimal. The notable exceptions, MapQuest
  and Here WeGo failing on WebGL, are probably the `--disable-gpu` flag rather
  than the version: see the 2026-09-28 flag-test item, which tests them.
  _(added 2026-09-21 during the Haven mic diagnosis; first check due one quarter
  out, then quarterly)_

- **2026-09-28 (user agreed to run this; PING HIM if it has not happened by then;
  do NOT run it unattended)**: Test whether Vivaldi still needs `--disable-gpu` on
  Haven, then likely drop it while KEEPING `--disable-gpu-compositing`.

  **ON HOLD (2026-09-28): this test's acceptance step is what crashed Haven on
  2026-09-27.** Here WeGo and MapQuest with real WebGL drove pkg power to 50W
  and 42W, and the second was followed by a power-off (README "Current
  Status"). Do not run it without a power mitigation in place, such as the
  PL2 cap on trial in the 2026-09-29 item.

  **The hardware can absolutely do hardware video, which was verified 2026-09-21
  after installing `vainfo`:** Intel iHD driver 22.3.1, VA-API 1.14, 59
  entrypoints, covering **VP9, AV1, H.264 and HEVC decode** (plus H.264/HEVC
  encode). So what blocks hardware decode is Chromium policy (VA-API off by
  default on Linux since v91), not this machine. Test
  `--enable-features=VaapiVideoDecoder` alongside dropping `--disable-gpu`, since
  dropping the flag alone restores compositing (the crash-risk part) while leaving
  decode in software, which is the worst of both.

  **Extra acceptance test, and possibly a win the user actively wants:** MapQuest
  and Here WeGo both refuse to load in Vivaldi, failing with a **WebGL** error,
  while Google Maps works. The user suspects the flags rather than Vivaldi, and
  that is very likely right: with `--disable-gpu` in force, WebGL falls back to
  SwiftShader software rendering and sites that probe for real WebGL reject it.
  `--enable-webgl` is already passed and does not cure this, because it only
  re-enables the API, not hardware backing. So load both sites as part of the test: if
  they come up, the flag change also ends having to switch to Ungoogled for
  directions.

  **The two flags have different histories, and neither one fixed the video
  freeze.** `--disable-gpu-compositing --enable-webgl` came 2025-08-20 for a
  runaway GPU process; full `--disable-gpu` was *rejected* then for breaking WebGL
  (which is why `--enable-webgl` exists at all), and only arrived 2026-05-11 in
  `bin/vivaldi-guard` as crash limp-along. The freeze is documented in
  [summary:haven-kernel-upgrade-and-gpu-fix.md](summary:haven-kernel-upgrade-and-gpu-fix.md),
  root-caused to the i915 driver on kernel 6.1-oem; the **6.1 to 6.8 kernel
  upgrade was the fix**, and that doc already flagged the flags as probably
  removable once it landed.

  **For removal:** the June 4 mechanism was a GPU ramp to 1083MHz and
  `gt_max_freq_mhz`/`gt_boost_freq_mhz` are now pinned at 400, so it cannot
  recur; and the freeze's root cause is gone (kernel `6.8.0-100-generic`, with
  the `arb session failed` signature at zero occurrences).

  **Against, correcting an optimistic earlier read:** dropping the flag probably
  will NOT buy the efficient hardware media engine, because **Chromium has
  disabled VA-API decode on Linux by default since v91**. It restores GPU
  compositing (the crash-risk part) while decode likely stays software unless
  `--enable-features=VaapiVideoDecoder` is added with a working driver, and
  `vainfo` is not installed so this is unverified. Vivaldi-forum reports also put
  this freeze class *on* hardware decode, with disabling it as the cure.

  **Test:** wait for a tapered charge (bulk charge is leg #1 of the June 10
  crash) AND no active NoMachine session (the guard blocks Vivaldi outright).
  Confirm `viv-mon` is running, then launch Vivaldi by hand without the flag on a
  throwaway `--user-data-dir`, NOT by editing `bin/vivaldi-guard`. Play a YouTube
  video, and A/B against the same video with the flag, to tell "fixed" from
  "never happens on this build any more". Change the guard only if it passes; if
  it does, it likely fixes videoconferencing in Vivaldi too.
  _(added 2026-09-21 during the Haven mic diagnosis)_
- **anytime (check after the next video call on Haven)**: Verify Haven's mic
  input port has not re-pinned itself to the empty headset jack. On 2026-09-17 a
  failed Vivaldi meeting pinned `analog-input-headset-mic` on the ALC256 capture
  source and persisted it in PulseAudio's card database, which killed the mic in
  ungoogled-chromium days later; fixed 2026-09-21, but nothing prevents a repeat.
  The failure is silent and surfaces later as a dead mic, so check rather than
  assume: `pactl list sources | awk '/Name: alsa_input/,/Formats/' | grep 'Active
  Port:'` should read `analog-input-internal-mic`, and `pactl get-default-source`
  should be `alsa_input.pci-0000_00_1f.3.analog-stereo` (NOT the `.monitor`).
  **If it has re-pinned, just run `fix-audio --mic`**: as of 2026-09-21
  `root/sbin/fix-audio` detects and repairs this whole fault class (port, default
  source, mute, gain) and deliberately will not bounce pulse to do it.
  **Also worth deciding:**
  whether to stop attempting meetings in Vivaldi on Haven entirely, since they
  never work anyway and now demonstrably break the mic for the other browser.
  Note the GUI cannot fix this—Sound Preferences will not let the connector be
  changed. Background:
  [summary:haven-mic-input-port-pinned.md](summary:haven-mic-input-port-pinned.md).
  _(added 2026-09-21 during the Haven mic diagnosis)_

- **anytime**: Work out why Nakama's `getsysinfo` sensor readings are all null,
  and whether the system fan is actually failing. It reports `sysfan 1: 0 RPM`,
  `systmp: 0 C/32 F`, `cputmp:` empty and `hdtmp 1: 0 C/32 F`, unchanged by a
  full power cycle on 2026-09-19, while `coretemp` reads a flat 41-46 C against
  a 105 C critical point and the user feels air moving, though "very limited".
  Working theory is therefore a broken reporting path with a functioning fan.
  **Not proven, and the cost of being wrong is a cooked NAS.** Two cheap checks:
  whether the QTS GUI dashboard is also blank (which would put the fault in
  QTS's sensor path rather than in `getsysinfo`), and whether the fan audibly
  spins up under sustained load. Meanwhile **trust `hwmon`/`coretemp` over
  `getsysinfo` on this box.** Background:
  [summary:internet-ups-battery-failure.md](summary:internet-ups-battery-failure.md).
  _(added 2026-09-19 while tracing the Internet UPS fault siren)_

- **anytime**: Fix `power-witness` logging nearly every poll as a `[CHANGE]`.
  It compares the whole formatted state line, and `ups.load` on the Internet UPS
  flaps continuously between 7% and 8%, so the "only log on change" design is
  defeated: the log reached **2,578 lines in four days**, and will grow without
  bound. The signal being watched is `ups.status` and up/down transitions, not
  load to the percentage point, so the fix is to drop load (and probably charge)
  out of the change comparison while still recording them in the line, or to
  round them. Cheap, and it makes the log readable during an actual incident,
  which is exactly when it matters.
  _(added 2026-09-19 while tracing the Internet UPS fault siren)_

- **anytime**: Create the `.stignore` that excludes vim swapfiles from Syncthing.
  Both predecessor EC2-sync docs called for one, and the original Action Plan
  listed it as a design decision ("prevents infinite sync loops from vim
  artifacts"), but **it was never actually created**: verified 2026-09-18, there
  is no `~/common/.stignore`. The cost is live and visible in `git status`,
  which carries synced `.swp` files *and* Syncthing sync-conflict copies of
  them, e.g. `bin/.st.swp` and
  `conf/ai/claude/output-styles/.buddy.md.sync-conflict-20260902-170017-5W5TOKX.swp`.
  Suggested minimum (the `(?d)` prefix lets Syncthing delete them rather than
  just ignore them):
  ```
  (?d).*.sw?
  (?d).*~
  ```
  Worth a moment's thought about whether `.git/` belongs in there too, since the
  old design said yes but the repo is genuinely shared as a git checkout.
  Background: [EC2-sync.md](EC2-sync.md).
  _(added 2026-09-18 while consolidating the EC2-sync docs)_

- **anytime**: Automate `screen-bufcmp -Aq` on a daily cron. **It is not
  automated on ANY host** (checked every file in `conf/crontab/` on
  2026-09-18: no host has a `screen-bufcmp` line), which is why quin's
  `~/local/data/screen-buflog/` had grown to **3.2 GB**. A manual run on
  2026-09-18 took it to **843 MB**, reclaiming ~2.4 GB with no data loss,
  since trimming only removes duplicated prefix content. Note
  `screen-buffer-save-system.md` contradicts itself about this: its "Phase 6:
  Automation" section is ticked complete, while its "Next Steps" section at
  the bottom still lists the cron job as a TODO. The cron files settle it:
  never done. Suggested 2am daily so it never races `screen-bufsave` (which
  the script already guards against by skipping today's files). Cheap, and it
  lives in the synced repo so a rebuilt quin inherits it.
  **GATED, do not do this first:** the user wants the `ai-*` collapse problem
  in the item below looked at *before* automating, so automation doesn't lock
  in a trim that is leaving duplicate data behind. Also worth knowing the
  manual habit is uneven rather than absent: the user runs it on Avalir fairly
  often and on quin only sometimes, which is most of why quin had 3.2 GB to
  reclaim and Avalir does not accumulate like that.
  _(added 2026-09-18 during the quin OOM-kill diagnosis)_

- **anytime (MODERATELY HIGH PRIORITY, and a prerequisite for automating the
  trim above)**: Teach `screen-bufcmp` to find the overlap point in **Claude Code
  session buffers**. The 2026-09-18 trim run collapsed most bases well, but the
  `ai-*` bases did noticeably worse (`ai-common` saved only ~54 MB and
  `ai-vctools` ~27 MB, against ~428 MB for `ai-cheops` and ~238 MB for
  `ai-ce`), and the user's read is that the two-step prefix matcher is failing
  to detect overlap points in Claude Code output, leaving duplicate data
  behind. Plausible mechanism worth checking first: Claude Code repaints and
  rewrites lines in place (spinners, progress, streaming output), so the
  "earlier file is a clean prefix of later file" assumption the algorithm
  rests on breaks down in a way it does not for ordinary shell scrollback.
  Explicitly deferred by the user as "a project for another day".
  _(added 2026-09-18 during the quin OOM-kill diagnosis)_

- **anytime (BLOCKER for replacing the quin: do this before any rebuild)**:
  Archive `~/local/data/screen-buflog/` to **S3**, then start pruning the oldest
  local dirs past some cutoff. Right now nothing ages out, so the directory only
  grows and the manual trim is the sole brake. The user wants the S3 side
  working **before** any deletion policy.
  **Why it blocks the rebuild:** the buflog is host-local data that a rebuild
  destroys, and the current quin is already overdue for replacement, so the
  window to get this right is the gap before that happens. The user named this
  explicitly as one of the reasons not to wait for provisioning to solve the
  other quin issues. See [quin-rebuild-checklist.md](quin-rebuild-checklist.md).
  Deferred as "another day", but the rebuild is what sets the clock.
  _(added 2026-09-18 during the quin OOM-kill diagnosis)_

- **anytime**: **Eero cloud API: blocked at auth. Do not hammer the endpoint.**
  `eero-check` (this directory) is written and working; only auth is unresolved.
  `POST /2.2/login` takes an email or a phone. The account email returns
  `401 error.login.unknown` (the account is managed through **Amazon SSO**, and
  the app's Account settings offers no way to add a native login), but the
  account **phone number returns 200 with a `user_token`**, so eero does hold a
  native phone identity. **Yet no verification code ever arrived** on the
  handset, and eero's reply carries no delivery channel and no confirmation, so
  the API cannot tell you whether one was sent.
  Untried: the user's OWN number (only Christy's was used, twice, 2026-09-15),
  whether the code arrives as an eero app push rather than SMS, and the app's
  top-right "..." menu. Retrying is folded into the security sweep item above,
  deliberately, so rate limits have time to reset.
  **The local path is DONE and needs no credentials**: the Eero (`192.168.4.1`)
  answers on TCP 1900 identifying as `eeroOS`, and serves DNS on 53; there is no
  local admin HTTP. UPnP proves the Eero is alive, DNS resolving an external
  name proves it still has WAN, and together they separate "Eero up, Internet
  down" from "Eero down". `power-witness` polls both.
  _(added 2026-09-15)_

- **anytime (HIGH PRIORITY, no deadline)**: **Home network security sweep**,
  offered by the user on 2026-09-15 and explicitly wanted, just not urgent.
  The working assumption to TEST, in the user's words, is "we have a strong WAN
  password, and I don't think anything is getting through the modem, much less
  the router". Scope it as verifying that assumption rather than confirming it.
  Known starting points, none of them yet examined as a whole:
  - **What is actually exposed at the WAN edge**, and whether anything forwards
    through the fiber modem or the Eero. `firewall port details` in
    [private/network-details.md](private/network-details.md) records intent;
    this is about checking reality against it.
  - **Nakama's NUT credentials**: `/etc/config/ups/upsd.users` carries QNAP's
    stock default login (see `private/network-details.md`) with `actions = SET` and `instcmds = ALL`, and as
    of 2026-09-15 the ACL is open to Avalir (see the Internet UPS item). Nothing
    uses that login (Avalir polls read-only, which needs no credentials), so the
    cheap fix is to change or disable it rather than defend the default.
  - **Nakama's exposure generally**: confirmed non-internet-exposed 2026-06-28,
    and the bi-weekly QNAP advisory cadence is explicitly coupled to that
    staying true. Re-confirm, since QTS 5.2.7 carries known pre-auth CVEs.
  - **The stuck QTS firmware update** (its own item below) is a security item
    as much as a maintenance one.
  - The **AWS access key** item below is a separate, already-scoped task; do not
    fold it in, but it is the reason to take key hygiene seriously here.
  - **The Nokia modem's admin password is the factory default AND identical to
    its WiFi key, both printed on the case** (full details, including the creds
    themselves, in [private/network-details.md](private/network-details.md)).
    This is the device at the WAN edge, so it is the sharpest item on this list.
    Log in at `https://192.168.1.254` (443 only), confirm the password really is
    unchanged, and reset it. **Caveat the user raised**: the unit may be **ISP
    (Flume) supplied**, so changing the password might not be permitted, might
    be reverted by a remote management channel (TR-069 and the like, which is
    worth checking for while in there), and might annoy Flume if they ever need
    to log in. Establish ownership before changing anything. Note that an ISP
    box left at factory credentials is itself a finding worth raising with them.
  - **Retry the eero cloud auth from the user's OWN phone number.** Only
    Christy's was tried (2026-09-15, twice, no code arrived); the user's number
    is untried and may be a second identity on the account. Deliberately
    deferred so any rate limiting has time to reset: do NOT retry on the same
    day as a previous batch. Background in the eero dead-end item above.
  **Scheduling**: the user hoped to sit down with this "later this week" as of
  2026-09-15, but asked for it to stay undated. Do not fiddle with any of the
  above piecemeal: it is deliberately batched into one sitting.
  _(added 2026-09-15 while opening Internet UPS monitoring to the LAN)_

- **2026-10-22**: Run the recurring **Timeshift space audit** on Haven and
  Avalir: `sudo ~/common/bin/timeshift-hogs --by-dir`, then triage the
  candidates with the user. Procedure, reasoning and standing per-path
  decisions are in
  [scenario:timeshift-space-audit.md](scenario:timeshift-space-audit.md); read
  it first, because several of its rules are counter-intuitive. **RECURRING,
  re-arm on completion:** move to Done with the completion date AND re-add a
  fresh copy dated +6 weeks (`date -d '+6 weeks' +%F`). The 2026-09-10 first
  run took Haven from 20.4 to 8.4 GB of snapshot weight and Avalir from 32.8
  to 8.7 GB, recovering ~13.6 GB and ~29 GB of root disk.
  _(added 2026-09-10 during the first Timeshift space audit)_

- **anytime (SECURITY)**: Ask **Jennine** whether the AWS access key found on
  Haven 2026-09-10 is still active in IAM, and have it deactivated if so. A
  long-lived `aws_access_key_id` / `aws_secret_access_key` pair under profile
  `[bburden]`, dated **2022-03-08**, was sitting in
  `/var/tmp/sandbox-test-aws/credentials`, next to STS role caches naming work
  accounts (`...<work-acct>_role-admin`, `...<work-acct>_role-developer`).
  Both copies are now gone, live disk and every Timeshift snapshot, so nothing
  more is needed locally. But **deleting a key is not revoking it**, and the
  adjacent role name says admin, so the IAM half is Jennine's.
  _(added 2026-09-10 during the first Timeshift space audit)_

- **2026-09-22**: **Both boxes are ~2 years behind on security updates, and
  nothing is automating it.** No `unattended-upgrades` is installed (the unit
  does not even exist on Avalir) and `apt` history shows only occasional manual
  runs. A curated batch on 2026-09-09 left Haven at **760 upgradable / 515
  security** (from 813/568) and Avalir at **718 / 492** (from 773/547).
  **Mechanism worth knowing:** plain `apt-get upgrade` (NOT `full-upgrade`)
  refuses to install new packages, and a kernel bump arrives as a *new*
  `linux-image-<ver>`, so it holds the kernel back by itself; dry-runs then give
  ~700 packages with 0 new and 0 removed. Also **build any package list from
  what is actually installed**, or `apt-get install` silently adds new packages
  (`imagemagick` is on Haven but not Avalir).
  **What the 2026-09-09 batch already covered** (48 packages on Haven, 50 on
  Avalir, ranked by pending-CVE count): the untrusted-input parsers.
  `libwebkit2gtk-4.0-37` 2.38.6 to 2.50.4 was the big one at hundreds of CVEs,
  and it is not obscure here since zenity, yelp, font-manager and xreader all
  link it; then openssl, curl, ghostscript, openssh, libtiff, libxml2,
  libarchive, poppler, rsync, perl, expat, nss, and the image and font libraries.
  **What remains is the reboot tier**, deliberately untouched: `libc6`,
  `systemd`/`udev`, the X session core (`xserver-xorg-core`, `libgtk-3-0`), and
  the kernel. Keeping the X core out is what made the batch safe to run live.
  Note that libraries only take effect for newly started processes, so
  long-lived ones (the 8-month `screen` session, browsers, `tailscaled`) hold
  stale code until restarted, and a reboot here costs **a LUKS passphrase at the
  console** plus every detached process.
  **Haven's kernel is load-bearing:** the Feb 2026 move from 6.1-oem to
  6.8-generic is what fixed the i915 crashes, and a stale
  `linux-image-6.1.0-1022-oem` still sits alongside the running
  6.8.0-100-generic. Kernel work must stay on the generic/hwe lineage (6.8.0-138
  is available) and must not leave the box booting the oem one. Avalir has the
  same two-lineage mess. Installing `needrestart` (absent on both) would make the
  library tier much easier to judge.
  **NEW 2026-09-21, and arguably the sharpest item here: `google-chrome-stable`
  is installed at 128.0.6613.84 and its repo is BROKEN, so it has been getting no
  updates at all.** `apt update` fails on
  `https://dl.google.com/linux/chrome/deb stable InRelease` with `NO_PUBKEY
  FD533C07C264648F` (repo defined in `/etc/apt/sources.list.d/google-chrome.list`).
  Chrome 128 dates from roughly Aug 2024, and because that index never refreshes
  the package **does not appear in the upgradable count at all**, so no amount of
  `apt upgrade` would have caught it. **Decide which way:** re-import Google's
  signing key so it updates, or **purge it**, which is probably right since
  browsing happens in Vivaldi and ungoogled-chromium and Chrome looks to be here
  only as an OR-alternative satisfying `libreoffice-help` rdeps.
  Also refreshed while checking: Haven is now **771 upgradable** (760 on
  2026-09-09), and `ungoogled-chromium` is actually at **146.0.7680.164**, not the
  145 recorded in the separate upgrade item.
  _(added 2026-09-09 while doing the vim CVE upgrade; curated batch completed the
  same day; Chrome repo breakage found 2026-09-21)_

- **anytime (ONGOING, recurring)**: **Haven's intermittent screen blinking, now
  escalating to full blanks.** Started 2026-09-08, recurring through
  2026-09-14/15. Sub-second loss of the whole image in clusters of 2 – 5, roughly
  15 – 30 s apart, now sometimes a persistent blank instead.
  **The software stack is eliminated, and neither finding that did it came from
  logging.** (1) On the first episode the user hit `Ctrl+Alt+F4`: the VT switch
  happened and **the blank persisted across it**, which is a full kernel modeset,
  ruling out X, MATE, the compositor and NoMachine outright. (2) **Moving the lid
  recovered a blank**, which no graphics-stack fault explains, and which is also
  what excludes FBC. Lesson for the next agent: ask what has already been tried
  before building instrumentation, because two sessions of logging re-derived a
  weaker version of a result that was available on day one.
  **Do not overstate the logging.** A 20 Hz logger found eDP `status`, `dpms`,
  backlight and display-pipe state all unchanged and `dmesg` silent, **but no
  capture is confirmed to overlap an actual blink**, since reporting one means
  typing. An earlier session claimed "75 seconds of active blinking caught
  nothing" and had to retract it. Power source is ruled out separately: one full
  episode on battery, one on AC.
  **Everything that remains is physical** and needs someone at the machine:
  (1) a flashlight at a sharp angle during a full blank, splitting
  backlight-power failure (faint image still visible) from signal loss (nothing
  there); (2) an external monitor on the free `HDMI-1`, where an internal blank
  with the external clean confirms the fault is downstream of the GPU.
  **Fold an eDP inspection into the overdue battery + repaste job** rather than
  opening the machine twice. Either the hinge-side cable run or the connector
  where the cable meets the mainboard; the board end fits the evidence better,
  since typing and pushing in the AC jack both flex the chassis while direct
  hinge pressure did little.
  **Event marker, for correlating the next episode:** **Meta+backtick** marks a
  blink, **Meta+1** a full blank, both timestamping to
  `~/local/log/blink-marks.log` via `local/haven/bin/blink-mark`. Trap:
  `mate-settings-daemon` picks up no keybinding change without
  `mate-settings-daemon --replace`.
  Retired, do not repeat: display power-cycling, since `blank` and `Ctrl+Alt+L`
  both failed to stop an episode. Detail in
  `summary:haven-screen-blink-intermittent.md`.
  _(added 2026-09-08; rewritten 2026-09-15 after the recurrence)_

- **anytime**: Open a Google support ticket to get `youtube-uploader-483105`
  published to Production. The Cloud Console refuses: Branding saves cleanly,
  but Audience still reports "Your app's OAuth configuration is incomplete"
  and **Publish app** stays grayed out. Ruled out on 2026-09-08 as client-side
  (reproduced on two browsers on two machines). Leading suspect is a
  half-migrated brand record from Google's "OAuth consent screen" to "Google
  Auth Platform" migration, since the project was created 2026-01-02, mid-window.
  **Cost of not fixing:** the app stays in Testing, where refresh tokens expire
  after 7 days, so every upload session needs a browser re-auth. Annoying, not
  fatal. Full detail and the re-auth recipe: `aidoc/summary:youtube-upload.md`,
  2026-09-08 section. _(added 2026-09-08 during the OAuth client-deletion scare)_

- **2027-01-08**: Exercise the `youtube-uploader-483105` OAuth client to reset
  Google's inactivity clock, unless a real upload has happened since. Google
  auto-deletes OAuth clients idle 5+ months (30-day restore window after that).
  This bit on 2026-08-05 and again nearly cost the client on 2026-09-04.
  Cheapest reset is a refresh-token exchange against the cached token: HTTP 200
  is all it takes, no upload needed, recipe in
  `aidoc/summary:youtube-upload.md`. **RECURRING, re-arm on completion:** move
  to Done and re-add dated +4 months. _(added 2026-09-08 during the OAuth
  client-deletion scare)_

- **2026-10-01**: **Revisit Haven's 32 GiB `/swapfile` sizing against real data.**
  systemd only hibernates when `Active(anon)` fits in free swap. At 40 minutes'
  uptime that was ~5.1 GiB, but Haven routinely runs 30+ day uptimes and the
  long-uptime high-water mark was never measured, so 32 GiB was a judgement call.
  `system-monitor` now appends `/var/log/memory-trend.tsv` every 15 minutes
  (epoch, date, up_days, active_anon_M, anon_pages_M, shmem_M, swap_used_M,
  swap_total_M, mem_avail_M).

  **Judge headroom by FREE swap.** Since `image_size` was capped at 8 GiB,
  hibernating makes the kernel reclaim by evicting anon pages, so every
  hibernate leaves residual swap in use: 3.7 GiB after the 2026-09-01 cycle.
  A non-zero `swap_used_M` after a hibernate is expected and is NOT evidence of
  memory trouble, but it does consume swap the next image must fit around.
  Headroom is currently vast: 29.3 GiB free against a measured 7.5 GiB image.

  By this date there should be a month of curve: check the `active_anon_M` peak.
  If it is approaching ~28 GiB, grow the swapfile; if it never exceeds ~12 GiB,
  consider shrinking and giving the disk space back. **Resizing is cheap and
  needs no reboot**, but `resume_offset` changes and must be recomputed and
  rewritten into `/etc/default/grub` (see the README's "Haven's battery"
  section).

  If the image will not fit, systemd simply declines to hibernate, and UPower
  then falls back to `PowerOff` **silently**: the original bug resurfacing by a
  different route. Watch for `GetCriticalAction` answering `PowerOff` as the
  tell.

  The one real hibernate wrote a **24.4 GiB** image, but that was mostly page
  cache from that session's own disk churn, with `Active(anon)` only ~4.6 GiB;
  and `termstart` now caps `/sys/power/image_size` at 8 GiB, so future images
  should track anon memory much more closely. **Judge by `active_anon_M` in the
  trend file, not by what a past image happened to weigh.** First nine samples
  (2.3 h, light load) sat flat at 4.5 – 5.2 GiB, which is nowhere near a typical
  long-uptime figure and should not be read as reassuring on its own. _(added
  2026-08-31 during the critical-battery poweroff investigation)_

- **anytime**: `root/sbin/event-correlator` is committed to git as mode **100644**
  and is therefore not executable wherever it gets deployed. This is the exact
  bug that had `system-monitor` silently dead from 2026-05-14 to 2026-08-31
  (`system-monitor.service` failing 203/EXEC every 60 s for 3.5 months); that one
  was fixed 2026-08-31 with `chmod +x` on the repo copy plus a redeploy to
  `/root/common/sbin/`. `event-correlator` has no systemd unit pointing at it, so
  nothing is currently failing, but it will not run if anything ever calls it.
  Worth `chmod +x` plus a check of whether it is supposed to be wired to
  anything. Cheap, but confirm with the user first: it may be deliberately
  parked. _(added 2026-08-31 during the critical-battery poweroff investigation)_

- **2026-09-03 (the "Internet UPS" failed to hold; user is investigating this one
  personally, so do NOT go do it: from 2026-09-03 onward, surface it on every
  project load until it is closed)**: There are **two** UPSes in the house, and
  they need distinguishing by name:
  - **Avalir UPS**: Avalir plus its monitor, hub, etc. An APC Back-UPS ES 650G1
    (mfr 2024/08/20), the only one NUT monitors (`upsc apc` on Avalir).
  - **Internet UPS**: the NAS, the router, and the fiber modem. Its job is keeping
    the Internet up through a power cut. **Unmonitored: nothing logs its state.**

  On **2026-08-26 20:31:46** a utility disturbance hit. The Avalir UPS transferred
  and held. **The Internet UPS did not**, and the Internet went down: exactly the
  thing it exists to prevent.

  Evidence, all from Avalir's journal (it survived, so it is the witness):
  - Avalir UPS logged `on battery` 20:31:47, `on line power` 20:31:52.
  - Eero AP `d4:05:de:4e:b4:88` stopped beaconing **at 20:31:46**; by 20:32:02 NM
    reported `ssid-not-found` (the SSID was gone outright, not just that BSSID);
    `192.168.4.1` went unreachable at 20:32:02; Internet stayed down until
    **20:33:57**. Duration and shape fit an Eero cold boot.
  - Nakama cold-booted, up at **20:35:52**, logging "[Power] The system was not
    shutdown properly last time".
  - **`eno1` never lost carrier**: zero `r8169 eno1: Link is Down` events all day,
    the `<avalir-lan-ip>` lease held throughout, and other wired hosts (`.45`, `.35`)
    were still sending SSDP over it at 20:33:20.

  So two independent loads on the Internet UPS (router, NAS) died in the same
  second as a transfer event, while everything on the Avalir UPS and on the wired
  segment survived. That the Internet UPS failed to carry its load is a strong
  inference. The **mechanism is not established**, and every candidate needs
  someone standing in front of the unit:
  1. **Degraded or dead battery** (most likely; the classic silent failure): passes
     utility through fine for months, then drops the load the instant it must
     transfer. Check for a "Replace Battery" LED, check the battery date, run the
     unit's self-test.
  2. **Both the NAS and the router are in the surge-only outlet bank.** Consumer
     UPSes usually split outlets into "battery backup + surge" and "surge only",
     and this failure looks identical. Read the labels on the back.
  3. **Overload**: NAS plus router plus modem against a small unit's VA rating.
  4. Failing transfer relay or inverter.

  The definitive test is to unplug the Internet UPS from the wall for ~10 seconds
  and watch whether the load stays up. **Shut Nakama down cleanly first**, or the
  test reproduces the exact hard power cut being investigated.

  **Worth doing whatever the mechanism turns out to be**: give the Internet UPS
  monitoring. Its USB into Nakama plus QTS's native support (Control Panel ->
  External Device -> UPS) buys AC-fail events in the QuLog *and* a graceful
  shutdown on low battery, instead of a NAS taking hard power cuts.

  **Two doc gaps to close while the topology is fresh:**
  - [README.md](README.md)'s "Power" section documents only the Avalir UPS. It
    should name both UPSes, say what is on each, and record that Avalir's wired
    switch is on **neither** (it rode the blip out). That last point also
    partially answers the README's own standing question about Avalir's wired-path
    power topology, opened after the 2026-08-16 outage.
  - `/etc/nut/upsmon.conf` has `POLLFREQ 30`, commented "updated (was: 5) as per
    Claude (Sonnet 4)". With `POLLFREQALERT 5`, onset is detected up to 30 s late,
    so a logged `on battery`/`on line power` pair bounds the real outage only
    loosely (this one was somewhere between 5 and 35 seconds, not 5). The README's
    "about ten seconds apart" characterization of the solar switchover is partly
    measuring the poll interval. Either say so there or put `POLLFREQ` back to 5.

  Downstream fallout from this outage, tracked separately in
  [nas-sync/TODO.md](nas-sync/TODO.md): the reboot wiped `/share/homes` on Nakama
  and locked out SSH key auth.

  **NEW EVIDENCE 2026-09-05: a second unclean power loss, and this one narrows the
  suspects.** Nakama booted at **~16:54:24** (`uptime`, plus the 12 boot-stamped
  `/share` symlinks at 16:55:26; QTS logged `[Power] The system was not shutdown
  properly last time` at 16:56:11). The user was unaware of any power event. **On
  2026-08-26 the router and NAS died together; this time the NAS died alone.**

  Weigh the two witnesses differently, and do not repeat this mistake (the user
  had to correct it):
  - **Avalir's UPS staying on line power is only suggestive.** The two UPSes are
    on **separate breakers**, so one circuit can drop without the other, and does.
  - **The Eero staying up IS definitive**, because the **Eero and the QNAP share
    the Internet UPS**. Its UPnP endpoint answered continuously across the whole
    window and neither machine's network path logged an interruption. Same UPS,
    same moment, one load died and the other did not.

  So the Internet UPS did not fail to carry its load this time, which rules out a
  whole-unit transfer failure for this occurrence and points at **Nakama's own
  power path**: its PSU, its cord, or the single outlet it occupies (including the
  surge-only-bank possibility above, which would explain both events). Check that
  one outlet and cord specifically, not just the UPS.

  **2026-09-15, do NOT re-raise this false alarm:** Nakama's `uptime` gives a
  boot of **2026-09-06 00:33:08**, which does *not* match the 2026-09-05 ~16:54
  boot recorded above, and it is tempting to read that as a third power loss. It
  is not. QTS logged `[Power] Restarting NAS` followed by `[Power] The system has
  started` for 2026-09-06, and **no** "was not shutdown properly" for that boot,
  so it was an orderly restart (plausibly the stuck-firmware-update item
  elsewhere in this file). The unclean-loss count stands at **two**: 2026-08-26
  and 2026-09-05.

  **2026-09-15, DONE and it changes the picture: the Internet UPS is now
  monitored.** The user found the unit's captive USB-A data cable dangling
  unused behind it and plugged it into Nakama. QTS auto-detected it with zero
  configuration, starting `usbhid-ups` and `upsd`, and it is now readable from
  Avalir as `upsc qnapups@nakama`. See [README.md](README.md)'s Power section
  for the two-UPS table and setup. What the live data settles:
  - **Model/age**: APC Back-UPS ES **850G2**, manufactured **2022/04/06**, so
    **~4.5 years old**. `battery.date` reads `2001/09/25`, which is APC's
    never-programmed placeholder, so the battery is presumed original and the
    same age. APC's own service life for these is 3-5 years, which keeps
    **hypothesis 1 (degraded battery) alive and now makes it the leading
    candidate on age alone.** By contrast the Avalir unit is only ~2 years old.
  - **Hypothesis 3 (overload) is RULED OUT.** `ups.realpower.nominal` is 450 W
    and `ups.load` sits at **21%** (~95 W) with all three loads attached. The
    unit is not remotely near its rating.
  - **Not obviously flat right now**: `ups.status: OL`, `battery.charge: 100`,
    `battery.runtime: 1500` (25 min). But a Back-UPS computes runtime from load,
    not from measured battery health, so a degraded battery can still report a
    healthy-looking estimate. This does NOT clear hypothesis 1.
  - **`ups.test.result: No test initiated`**: a self-test has never been run on
    this unit. That is now the cheapest decisive check on battery health, and
    thanks to the USB link it can be triggered **in software** (`upscmd`)
    instead of by crawling behind the TV. **Do not fire it unasked**: it
    transfers the load to battery, which on a suspect battery reproduces exactly
    the outage under investigation. Shut Nakama down cleanly first, as above.

  **2026-09-19, RESOLVED: hypothesis 1 confirmed.** The battery failed a
  self-test at 17:09:59 and latched a continuous fault siren that no software
  control could silence. The UPS was identified by elimination: the tone
  continued with Nakama **fully powered off**, and stopped the instant UPS power
  was cut. That power cycle also **wiped the evidence**, leaving `OL CHRG` and
  `ups.test.result: No test initiated`, which is a cleared latch and not a
  repair, so **expect the siren back** at the next self-test. Full account, the
  spurious `OFF` flag, and the NUT beeper traps:
  [summary:internet-ups-battery-failure.md](summary:internet-ups-battery-failure.md).
  Replacement is the dated item at the top of this file.

  Still open: the **2026-09-05 single-NAS event**, where Nakama died alone while
  the Eero stayed up on the same UPS. A failed battery does not explain that
  one, so it still points at Nakama's own outlet, cord or PSU, and **UPS
  monitoring will not catch it** however well configured. Hypotheses 2
  (surge-only outlet bank) and 4 (transfer relay/inverter) are no longer *needed*
  to explain 2026-08-26, now that a dead battery accounts for it, but neither
  has been positively disproven.
  _(added 2026-08-27 while investigating the `purple-snapshot` URGENT popup; dated
  a week out at the user's request; new evidence added 2026-09-05, 2026-09-15,
  2026-09-19)_

- **anytime**: Build a durable isolation platform for Avalir's Logitech Z407
  subwoofer, replacing the interim cardboard box (unstable, and it will compress
  permanently). **Only needed if the box stops sufficing or collapses:** the bass
  complaint itself is already resolved via the dial's bass control. Recommended
  build: a 12x12 concrete paver (~$2 – 4, ~18 lbs) on soft **open-cell** foam (old
  couch cushion / memory-foam bath mat), sub on the paver. The added mass is the
  point: the sub is only ~6 – 8 lbs, so commercial anti-vibration pads (rated for
  150 – 200 lb appliances) barely deflect under it and buy almost nothing. Free
  lever to try first: **placement**, since a cornered sub picks up +6 to +12 dB
  of boundary reinforcement, and contact with a wall or desk leg is a direct
  structural path. The box is also a diagnostic: if raising the sub helps, the
  path is structure-borne and this build is worth it; if not, the rest is
  airborne and only level cuts or relocation will touch it. Alternative builds
  and full reasoning in `summary:avalir-subwoofer-bass.md`.
  _(added 2026-08-30 during the Avalir subwoofer bass investigation)_

- **anytime**: Point the remaining `$SANDBOX` consumers at `bin/sandbox-id` instead
  of `local/vagrant-sandbox/bin/push-machine`, so they too stop needing the Vagrant
  dev sandbox booted. `bin/webcapture-sync` (`get_sandbox`, ~line 95) shells out to
  `push-machine` directly when its own `~/.cache/ec2-sandbox` entry has expired, and
  `bin/sandbox-setup` just takes whatever `$SANDBOX` holds. Neither is broken as of
  2026-08-17: `push-machine` now fails cleanly rather than returning banner text, so
  the worst case is an honest error instead of a garbage id. But both would be a
  ~1.5s Tailscale lookup instead of a Vagrant boot. Offered to the user during the
  `term-quin` work and not taken up then, purely to keep that change scoped.
  Background: the "Vagrant Decoupling" section of `term-quin-logging.md`. _(added
  2026-08-17 during the term-quin/Vagrant decoupling)_

- **anytime**: Decide whether Avalir's wired link should use **jumbo frames**, and
  either make them work end to end or drop the intent. The old ifupdown stanza
  (written **2025-03-15**, backup at `/var/tmp/eno1.ifupdown.bak-20260817`) asked
  for `mtu 9000`, but **it never took effect: the live link has always been 1500**,
  so whatever it was for has not been happening for ~17 months. **Why it was set
  is recorded nowhere**: not in this repo, not in `git log`, not in any aidoc note,
  and the user does not recall (asked 2026-08-17). The obvious motivation, bulk
  traffic to Nakama, does not hold up either: **Nakama's `eth0` is itself at MTU
  1500**, so jumbo frames could not have worked end to end regardless. Current
  state is `802-3-ethernet.mtu auto` on the NM profile, deliberately preserving
  the real 1500. **Recommendation: leave it off.** If jumbo frames are ever
  actually wanted, it is a three-sided change (Avalir, the switch, and the NAS)
  and needs verifying with a DF-bit ping, not a one-line MTU setting. _(added
  2026-08-17 during the eno1 NM migration)_

- **anytime**: Map and record the home network's **physical topology and which
  hop is on which power source**. The 2026-08-16 outage killed Avalir's wired
  segment while the Eero mesh stayed up (Haven, TV, kids' devices all fine, and
  Avalir associated to an Eero over WiFi mid-outage), so something between
  Avalir's NIC and the mesh lost power while keeping `eno1`'s carrier alive.
  Which box that is could not be determined from Avalir's logs, and this project
  records no topology to reason from. Worth an hour with a notepad: what Avalir
  plugs into, what that uplinks to, and which of those sit on the UPS, on solar,
  or on unprotected mains. Pays for itself the next time the power drops, and
  feeds the "Power" section of the README.

  **Partial progress 2026-09-02** (the Flume/Cogent packet-loss night): the
  **layer-3** hop chain is now established and recorded in
  `home-network-description.md`:

      Haven/WiFi -> Eero 192.168.4.1 -> Flume gateway 192.168.1.254 -> Cogent <isp-hop-3> -> ...

  Key correction captured there: the Flume gateway's router **is** in the path
  (the Eero's WAN is a private `<eero-wan-ip>` lease off it, so the house is
  double-NATted). The user believed the Flume router was unused; it is not.
  **What is still missing is the physical and power half**: which cable runs
  where, which switch each machine plugs into, and which of those boxes sit on
  the Internet UPS vs the Avalir UPS vs unprotected mains. The L3 chain does not
  answer that, so this item stays open. _(added 2026-08-17 after the
  power-outage network post-mortem; L3 half filled in 2026-09-02)_

- **anytime**: Upgrade `fonts-noto-color-emoji` on Haven and Avalir, 2.038 →
  **2.047** (already sitting in `jammy-updates`; plain `apt install
  fonts-noto-color-emoji`). Both boxes run the 2022 build, which predates Emoji
  16.0, so 74 of the 934 entries in the new `conf/splatmoji/extra.tsv` render as
  boxes in the picker: 14 distinct new emoji (🫆 fingerprint, 🪾 leafless tree,
  🫩 face with bags under eyes, 🪉 orchestra, 🫜 root vegetable, ...) plus the 60
  skin-tone permutations of E17.0's "people wrestling". Purely a font gap, not a
  data problem, and the entries were deliberately left in the TSV so the upgrade
  fixes them with **no regeneration**: just upgrade, and they light up. Verify
  after with `fc-list ':charset=1FAC6' family` (should name a font rather than
  come back empty). Low risk, no reboot, and it is a plain jammy-updates package
  rather than anything pinned. NOTE 2.047 is a 2024 build so it may still not
  cover all of Emoji 17.0 (published 2025-08); if a couple stay boxed after the
  upgrade, that is expected and needs no action. Unrelated but adjacent: the
  Avalir security-patch backlog item below covers a much larger `apt` pass, so
  this could just be folded into that if it happens first. _(added 2026-08-09
  during the splatmoji emoji-database work)_

- **anytime**: Avalir memory/swap exhaustion on long uptime. **Counters were
  reset, NOT fixed, by the 2026-08-16 power-outage reboot: treat this as a
  recurring condition and re-measure, don't close it.** Original observation
  2026-08-05 at 243 days up: **25 of 30 GB RAM and 14 of 16 GB swap consumed**,
  4.8 GB available, not stalling (PSI memory avg10/60/300 all 0.00, so the swapped
  pages were dormant), and ordinary long-uptime accumulation rather than a
  recurrence of the 2026-06-23 marco/`xdg-desktop-portal` blowup. Biggest holders
  then: `glances` 4.00 GB (157-day process, leaked to 12.3% of RAM),
  `vivaldi-bin` 7.21 GB across 40 renderers, `thunderbird-bin` 4.62 GB,
  `clementine` 4.32 GB, `VBoxHeadless` 4.08 GB, `alarm-clock-applet` 3.64 GB
  (3.7 GB of it swapped).
  **Post-reboot baseline for measuring the refill rate (2026-08-16 22:03 boot):**
  3.8 of 30 GB RAM, **0 B swap**; `clementine` 0.27 GB (was 4.32),
  `alarm-clock-applet` 0.05 GB (was 3.64), `glances` fresh from boot, and
  `thunderbird` not running at all. **Do not read the empty swap as evidence of
  anything** (user, 2026-08-16): emptying swap is a routine occurrence here and it
  simply refills, the worst offenders had not been deliberately restarted, and
  `alarm-clock-applet` in particular takes weeks before its leak is visible. What
  the reboot bought is a clean zero point: the useful work now is to re-measure
  against the numbers above after some weeks of uptime and find the actual
  per-process growth rate, which is what would justify either a periodic restart
  of the known leakers or chasing the leak upstream. _(added 2026-08-05 during the
  Haven Vivaldi-slowness investigation; reset and reframed 2026-08-16 after the
  power-outage reboot)_

- **anytime**: Remove the now-dangling `~/.dataprinter` symlink on the hosts
  other than Avalir: **Haven**, the **Vagrant dev sandbox**, and the work hosts
  (earl / faye / any live CE box). `rc/dataprinter` moved to `conf/` on
  2026-08-05, so makeln no longer creates that symlink, but it does not remove
  the existing one either. Harmless if forgotten (the link dangles, `-e` is
  false, and DP skips a nonexistent rc file silently), which is why this is
  cleanup rather than a fix. Just `rm ~/.dataprinter`. Note Haven is personal
  (only 1.x stacks) so it needs nothing further; the `$DATAPRINTERRC` default
  from `rc/tcshrc` covers it. See `summary:dataprinter-rc-version-split.md`.
  _(added 2026-08-05 during the Data::Printer rc-file version-split work)_

- **anytime**: Drop the pointless `sudo -H -u buddy -i` from Haven's notification
  cron line in `conf/crontab/haven.cron`. The crontab is already buddy's, so the
  `sudo` re-becomes the user it already is; the `-i` then spawns a **login tcsh**,
  which runs the full login sequence and emits a `stty: 'standard input':
  Inappropriate ioctl for device` error plus a **fortune** on every single tick
  (observed directly while debugging). That is 1440 wasted login shells and
  fortunes a day on a box whose crashes are load-triggered, all discarded to
  `/dev/null`. Verify `launch-perl monitor-notifications avalir` works bare from
  cron first (it should: `launch-perl` exists precisely to build its own
  environment, and the notification path needs only `$HOME` plus the `DISPLAY`
  fallback the script sets itself), then simplify the line. Low risk and easily
  reverted, but confirm a popup still fires afterward before walking away.
  _(added 2026-07-29 during the notification-popup self-heal work)_

- **anytime** — Fix the quin npm global prefix in provisioning so `npx`/`ccusage`
  work on a freshly built quin. Two independent gaps hit 2026-07-07 running
  `ccusage blocks` on quin-i-05db6a89fd70b2354: (1) the `bin/ccusage` wrapper
  picked NVM's npx but it ran under the system `/usr/bin/node` (v12) via
  `#!/usr/bin/env node`, too old for npm@10's `require("node:path")` -> `Cannot
  find module 'node:path'`. FIXED in `bin/ccusage` (prepends the chosen node's
  bindir to PATH; syncs everywhere). (2) `~/.npmrc` sets `prefix=/var/npm` but
  provisioning leaves `/var/npm` EMPTY, so npm ENOENTs on `/var/npm/lib`. Worked
  around by hand on this quin (`mkdir -p /var/npm/lib/node_modules /var/npm/bin`),
  but that is lost on a quin rebuild. Durable fix belongs in the cheops quin
  provisioning (`$CHEOPSROOT/launch-ec2/control-instance/build`, WORK repo, not
  common): create the `/var/npm/lib/node_modules` + `/var/npm/bin` substructure
  when it sets the `/var/npm` prefix (or drop the custom prefix and use the
  default `$HOME`-based one). _(added 2026-07-07 during the quin ccusage
  node:path/prefix fix)_

- **anytime** — Bake `fsckfix=y` into the cheops dev-sandbox provisioning so
  rebuilt sandboxes inherit the boot-time auto-repair (it was applied by hand to
  the current live VM on 2026-06-29, but `vagrant destroy && up` would lose it).
  Add `fsckfix=y` to `GRUB_CMDLINE_LINUX` (+ `update-grub`) in the guest
  provisioning under `$CHEOPSROOT` (work/cheops repo, NOT common). Rationale: the
  initramfs root fsck (`/usr/share/initramfs-tools/scripts/functions`, checks
  `[ "$fsckfix" = "y" ]`) then runs `-y` and auto-repairs a flagged filesystem
  instead of dropping to the `(initramfs)` BusyBox prompt, which is exactly what
  stranded the sandbox on 2026-06-29 (read-only root from an unclean shutdown ->
  preen fsck bailed on a corrupted orphan-inode list). Safe for a disposable
  sandbox (real data is on host vboxsf shares; auto-`-y` beats a box that won't
  boot). See `summary:vagrant-sandbox-readonly-root-fsck.md`. _(added 2026-06-29
  during the Vagrant sandbox read-only-root recovery)_

- **anytime (SECURITY)** — Resolve Nakama's stuck QTS firmware update. The
  2026-06-20 attempt to go 5.2.7 (build 20251024) -> 5.2.9.3499 silently FAILED
  and the box reverted to 5.2.7 (still there as of 2026-06-28, uptime confirms the
  Jun 20 reboot was that failed attempt). This is now SECURITY-relevant, not just
  hygiene: the 3-month QNAP email scan (2026-06-28) found **QSA-26-10 explicitly
  names QTS 5.2.7 as affected** (Important; 14 CVEs incl. pre-auth command
  injection; fixed in exactly 5.2.9.3499), plus **QSA-26-17 "Dirty Frag" kernel
  LPE** (affects all x86 models -> Nakama is x86/Celeron N5095), plus the 5.2.8
  backlog (Apache QSA-26-04, QTS QSA-26-05, Samba QSA-26-06 -- all installed).
  EXPOSURE checked 2026-06-28: external probe from quin shows NO direct WAN
  exposure (all ports closed on the home public IP -- 80/443/8080/2322/445/
  8384/22000/2376), Eero default-deny, no active DDNS, no UPnP forward. The only
  internet path is myQNAPcloud VLINK/CloudLink (enabled, `VLINK=TRUE`), an
  outbound relay gated by QNAP-ID login. Long-term goal IS intentional exposure,
  which raises the pre-auth CVE stakes -- so patch BEFORE exposing. Documented next step
  (`nakama-firmware-update-fixes.md` Issue 3): do NOT retry blindly -- read QuLog
  Center -> System Event Log around the Jun 20 02:0x timestamp for the real failure
  reason. Space theory is now WEAKER (user checked QuLog at the failure
  time and found NOTHING; `/mnt/ext` is 92% full / 33.6M free but is almost
  entirely CORE system QPKGs -- samba/apache/mariadb/notification-center/netmgr/
  lang -- with essentially nothing removable, so "free /mnt/ext by removing unused
  QPKGs" has little to work with; `/` is 85% / 62M free). If a later check DOES
  cite FW_NOFREESPACE, better levers than scavenging /mnt/ext: stage to the data
  volume (UPDATE_TMP_PARTITION is unset) or do a Manual Update (download the
  5.2.9.3499 .img, flash via Control Panel -> Firmware Update -> Manual Update),
  which also tends to surface a clearer error than Live Update. Expect the Issue-1 /share/homes
  symlink + key-SSH breakage afterward -> run `nakama-firmware-fix` once it
  finishes. SEPARATELY, App Center app updates ARE flowing (newer FileStation5.bin
  staged Jun 26, LicenseCenter.bin May 14): update **License Center** via App Center
  to clear the **Critical** QSA-26-35 (QuMagie part N/A -- not installed) and File
  Station 5 for QSA-26-03. _(added 2026-06-28 during the QNAP/Nakama email scan)_

- **anytime** — Decide how to handle Nakama's recurring "80%" storage alert. As of
  2026-06-28 the data volume (DataVol1) is 2.8T total / ~558G free / 80% used, and
  the threshold alert has re-fired Apr 4 -> Jun 20 -> Jun 28 (free space drifting
  down slowly, not an emergency). Nakama is a SINGLE 4TB drive (md1 = 1-disk RAID1,
  clean/healthy -- no redundancy; relies on the B2 backup), and it is also a
  Syncthing mirror + Container Station/Docker host on that same volume, so growth
  will continue. Options: (a) clean up (find/remove large unneeded data; check
  Docker/Container overlay + snapshots); (b) raise the alert threshold (Control
  Panel -> Storage & Snapshots) to stop the nag if 80% is acceptable headroom; (c)
  expand storage (bigger drive, or add a 2nd bay -- TS-364 has 3). No urgency; the
  new `qnap-mail-check` will resurface it if free space keeps falling. NOTE: this
  is the DATA volume, a different filesystem from the tiny `/` + `/mnt/ext` system
  partitions in the firmware-update item above -- freeing one does not help the
  other. _(added 2026-06-28 during the QNAP/Nakama email scan)_

- **2026-09-29**: Run the bi-weekly QNAP/Nakama mail review: `qnap-mail-check`
  (on Haven, or from any box, since it re-execs to Haven). Triage anything it
  surfaces (security advisories, device Critical/storage/network/power alerts);
  the routine IHM + marketing noise is auto-suppressed. **RECURRING, re-arm on
  completion:** when done, move this to Done with the completion date AND re-add
  a fresh copy dated +14 days (`date -d '+14 days' +%F`). Interval rationale:
  QNAP advisories land roughly every 1-2 weeks, so bi-weekly still catches each
  batch about once; **extended weekly -> bi-weekly on 2026-07-16** after two
  consecutive routine checks (2026-07-07, 2026-07-16) came back with nothing
  actionable and the box stays non-internet-exposed. **Cadence is coupled to
  exposure, not the clean streak:** bi-weekly is fine while Nakama stays
  non-internet-exposed (confirmed not exposed 2026-06-28); TIGHTEN back toward
  weekly the moment intentional exposure is turned on (the pre-auth QTS CVEs
  start mattering in real time then).
  **Advisory-drought question, escalated and provisionally answered 2026-09-15.**
  The 2026-09-15 run was the *second* consecutive advisory-free check (2026-08-09
  and 2026-09-15, together spanning ~2 months), which was the pre-registered
  trigger to cross-check publication directly. Two independent checks were run:
  a targeted Gmail query (`subject:(security advisory)` and `from:qnap.com`,
  both small enough to dodge the 100-message cap below) found **0** advisories
  and **12** QNAP emails that are all pure marketing; and a web check found
  QNAP's most recent advisories to be **QSA-26-16 (~2026-06-22)** and
  **QSA-26-10 (2026-06-17)**, with nothing published in Aug/Sep 2026. So the
  mailbox silence appears to track a **real publication lull that began in late
  June**, not a dead feed. **Directional, not conclusive:** QNAP's advisories
  page is JS-rendered and would not fetch, so the web half rests on secondary
  sources. If a THIRD consecutive run comes back empty, escalate again and get
  eyes on the rendered page (or subscribe a second channel such as the RSS/CVE
  feed) before assuming the lull is real.
  Better long-term: wire it to a Haven cron that only pings on actionable items
  and retire this recurring item. _(added 2026-06-28 during the QNAP/Nakama email
  scan; last re-armed 2026-09-15 after the 2026-09-15 run completed)_

- **anytime (low priority; the user called it "a good idea in general" and was
  explicit that it does NOT help with the UPS question)**: give Nakama a **local
  heartbeat**, a cron job appending a timestamp to local disk every ~30s plus a
  boot-time check reporting the gap. `power-witness` now covers most of this
  from outside, so the remaining unique value is narrow: the gap is dated by
  Nakama's OWN clock, and it records even with no network. Must survive reboot,
  so check how existing Nakama cron entries persist (QTS wipes much of the
  rootfs on boot).
  _(added 2026-09-15)_

- **anytime** — Confirm the "Reset Window Manager" panel launcher actually runs
  the new `/usr/local/sbin/fix-wm` rather than the cached old `marco --replace`.
  mate-panel caches launcher .desktop data at load, so the `Exec` change may not
  take effect until the panel reloads / next login (Avalir rarely relogs). Test
  by clicking it: a clean single-WM restart with no D-Bus `Hello` storm after =
  good. If it still runs the old command, the panel needs a reload to pick it up.
  See `summary:avalir-marco-respawn-loop.md`. _(added 2026-06-23 during the
  marco-respawn-loop fix)_

- **anytime** — Add a marco-respawn-loop watchdog. **If you are a future agent
  seeing a recurrence of this -- `xdg-desktop-portal` (or another bus-tracking
  daemon) ballooning in swap, a marco PID-churn / D-Bus `Hello` storm, a runaway
  `~/.xsession-errors` -- your FIRST thought should be to extend `fix-wm` into a
  self-healing watcher (or something similar), not to just hand-fix it again.**
  `fix-wm` stops the *user* from re-igniting the loop, but a spontaneous marco
  crash can still kick mate-session into it (that is how the 2026-06-23 episode
  started, after a May 28 marco coredump). A small pidfile-gated monitor (viv-mon
  / keymap-mon style) that watches for the marco PID churn or `Hello` storm and
  auto-runs `fix-wm` makes it self-healing. Left parked (belt-and-suspenders)
  until then. See `summary:avalir-marco-respawn-loop.md`. _(added 2026-06-23
  during the marco-respawn-loop diagnosis)_

- **anytime** — Avalir security-patch maintenance pass (decided 2026-06-22 during
  the SOC-audit-evidence session). `apt update` that day found **723 packages
  upgradable, 487 from the security pocket** -- a real backlog (no
  `unattended-upgrades`, patching has been piecemeal). NOT needed for the audit
  itself (that wanted evidence of patches *already installed*); this is hygiene
  the audit surfaced. User triaged the list (rest waits "for a pressing reason")
  and asked me to rank by urgency. **Priority order below (P1 highest). Most items
  are independent and need no reboot, so they can be knocked off one at a time;
  only the P2 system-library set wants the coherent pass + reboot.**
  - **[P1] Upgrade ungoogled-chromium** 145 -> 149. Most urgent single item: a
    browser is the top endpoint attack surface, it's actively used, and it's 4
    versions behind (likely multiple RCE-class fixes). Independent, no reboot
    (just restart the browser).
  - **[P1 -- DONE 2026-07-16] Remove Firefox entirely** (`apt purge firefox
    firefox-locale-en`). Near-zero-risk quick win that *reduces* attack surface:
    dropped the 34-versions-behind (118), never-used browser instead of carrying
    it as latent exposure. Not the primary browser (Vivaldi + ungoogled-chromium
    are). DONE: dry-run confirmed only the 2 packages removed (no desktop cascade
    -- the `libreoffice-help` rdeps are OR-alternatives satisfied by Chrome/
    Vivaldi); purged on Avalir, 242 MB freed, `/usr/bin/firefox` gone, default
    browser still Vivaldi, `~/.mozilla` profile left intact. (Left the now-orphaned
    `libu2f-udev` for a future `apt autoremove`.)
  - **[P2] Upgrade all system/invisible packages with outstanding security
    patches** -- the bulk of the 487 (glibc/libc6, systemd, mesa 23.0->23.2 [19
    display-stack pkgs], xorg-core/xwayland, bluez, network-manager, ...). Highest
    *volume* of CVE fixes = the real backlog, but most are same-upstream-version
    Ubuntu security revisions (zero behavior change), and glibc/mesa/xorg want an
    X-restart/reboot to fully take effect. So this is THE deliberate pass -- best
    paired with the deferred kernel + a planned console reboot, not a quick one-off.
    The mesa minor bump on the iGPU is the change most likely to be visible.
  - **[P2] Upgrade ClamAV** 0.103 -> 1.4.4. 0.103.x is EOL upstream, so the engine
    itself is unsupported -- don't keep running an outdated security tool.
    Independent, no reboot (restarts the clamav daemon).
  - **[P3] Upgrade git** 2.49 -> 2.54 (git-core PPA). "Always good" but already
    recent and low exposure -- least urgent. Independent, no reboot.
  - **[P3] Upgrade LibreOffice**. Occasional use + biggest/most disruptive change,
    so lowest urgency despite likely security holes (low exposure if not opening
    untrusted docs; user fine with any UI changes). DECISION at execution: plain
    `apt upgrade` only moves two leaf packages (java-common, style-colibre)
    7.5 -> 26.2; the coherent whole-suite 7.5 -> 26.2 jump needs `full-upgrade`-
    style handling. Lean toward the full coherent jump (a split-version LibreOffice
    bites later), or leave it until then.
  - **Deliberately DEFERRED, do NOT include:** the kernel (`linux-image-oem`
    6.1->6.8) and headers -- plain `apt upgrade` holds these back anyway, and the
    reboot is costly on Avalir (LUKS passphrase at the console, months of uptime,
    and a reboot would silently kill the in-flight `trackball-mon` test whose
    2026-07-02 re-check depends on it staying alive). Also leave **vivaldi-stable**
    alone -- the deliberately-pinned 7.9 is held back by `apt upgrade`; a
    `full-upgrade` would move it, which we do NOT want.
  - **Execution caveat:** even holding the kernel, glibc + mesa + xorg want an X
    restart / reboot to fully settle, so the machine carries a latent
    "restart recommended" state afterward until Avalir's next reboot. Best done as
    a deliberate pass (ideally paired with the kernel + a planned console reboot),
    not rushed. Consider also setting up `unattended-upgrades` scoped to the
    security pocket so this backlog stops recurring (that cadence is what a SOC
    patch-management control actually wants). _(added 2026-06-22 during the
    SOC-audit-evidence session)_

- **anytime** — Confirm `bulk-charge-mon`'s live-`%` update fires in a real bulk
  cycle. The notify path was fixed 2026-06-11 (gdbus, not notify-send -- Haven's
  libnotify 0.7.9 lacks `--print-id`/`--replace-id`, so the original silently
  fired NOTHING, which is why no popup ever appeared), and a live-update refresh
  branch was added (re-`Notify` with the same `replaces_id` when the integer %
  moves). The quiet in-place update was verified with a synthetic test bubble,
  but the refresh branch itself hasn't run in an actual bulk-charge yet (battery
  was too full to trigger one). Next time Haven is plugged in below ~80%, watch
  the "Haven is bulk-charging" bubble climb its % in place, and check
  `~/local/log/bulk-charge-mon.log` for the BULK on/off pair. See the
  "bulk-charge-mon" tool entry in README.
  **Update 2026-09-08: the BULK on/off pairs are confirmed firing repeatedly**,
  many clean pairs logged from 2026-09-04 onward, so that half is done. Observed
  live this session: `BULK on pct=21% charge=39.3W` at 14:56:26 on a plug-in at
  20%, the highest bulk rate in the log to date. Only the *visual* in-place
  live-% climb of the bubble still wants an eyeball, on any plug-in below ~80%.
  _(added 2026-06-11 during the
  notify-path fix + live-update build)_

- **anytime** — Avalir trackball lag: identify the interferer / find a fix. The
  2.4GHz-Unifying-link diagnosis is confirmed (not USB / not autosuspend / not
  battery / not host software -- see `summary:avalir-trackball-lag.md`); the
  `~/oneoff/trackball-mon` watcher caught its **first full episode 2026-06-17**
  (15:24-~15:29, 3 logged jumps, solaar `offline` coincident with a jump --
  signature reconfirmed). Root cause (what changed ~early June) and a fix are
  still open. **NOTE (user, 2026-06-17): nothing changed on Avalir's side ~Jun 9-10,
  and the Haven-trackball arrangement is NOT new** -- the user has brought Haven +
  its mouse into this room for months/years. So if the onset is real (and the
  Jun 9/10 powertop spike + two captured episodes say it is), the trigger is either
  EXTERNAL to the user's gear (a neighbor's/new RF source) or the Avalir link
  hardware itself degrading intermittently -- not anything on Avalir or a new Haven
  habit. This lowers the prior on the Haven-mouse test below but doesn't kill it
  (a long-tolerated emitter can start mattering once the link goes marginal).
  Follow-ups: (a) ~~analyze the log~~ DONE for the 2026-06-17 episode
  (signature confirmed; thresholds gap=0.3s/jump=150 caught it fine, no tuning
  needed yet); (b) **Haven-mouse test UPGRADED + ONGOING (2026-06-18 readout).**
  First readout: ~27h with zero JUMP episodes after Haven's M570 went off
  ~2026-06-17 15:30, monitor confirmed alive the whole time -- but INCONCLUSIVE,
  because the baseline is only ~1 episode per ~6 days (the monitor ran Jun 11->17
  catching nothing before the first cluster), so a 1-day clean window is exactly
  what an *unchanged* setup would show too. The 02:50 reminder fired and was
  dismissed 04:53 as designed. **The test is now both stronger and free, so it
  just continues:** the user has returned to the pre-investigation arrangement and
  Haven's M570 now lives permanently in the den, 3-4 rooms from Haven (full
  physical separation, not merely powered off) and no longer travels with Haven --
  so the bedtime reminder is OBSOLETE and retired (its whole job was catching an
  overnight re-enable that can't happen now; the one-shot already fired+finished,
  not re-armed). Zero cost because the M570 was only ever in the office to spare
  Haven's *touchpad* (an old crash suspect, since superseded by the AC-adapter
  theory); the touchpad is fine to use now. **Timeline confound (sharpens the low
  prior):** the user was bringing the M570 into the office WELL BEFORE the ~6/10
  jump onset, so its mere presence demonstrably coexisted with months of
  no-jumping -- it can only be the cause in the weak "long-tolerated emitter turns
  harmful once the link goes marginal" form. **RESOLVED 2026-07-07 -- M570
  EXONERATED:** the permanent-separation re-check (was the dated 2026-07-02 item,
  now in Done) caught a full signature-confirmed JUMP cluster on 2026-06-23 with
  the M570 in the den ~6 days, so the jumps recur without it. The Haven-mouse
  hypothesis is DEAD; the two live hypotheses are now (1) external RF interference
  and (2) Avalir's own Unifying link-hardware degrading -- pursue via fallback (e).
  (c) **Bluetooth EXONERATED + RE-ENABLED 2026-06-17** -- the
  lag recurred with BT soft-blocked, so BT is cleared; `sudo rfkill unblock
  bluetooth` run, README "Deliberately disabled" BT entry removed. (d) if it
  proves useful, promote the monitor to `local/avalir/bin/` + termstart
  (pidfile-gated like viv-mon) -- it has now proven its worth, so this is a
  reasonable do-anytime; (e) fallback fixes if confirmed RF-on-marginal-link:
  USB extension cable for line-of-sight, spare Unifying receiver via solaar re-pair,
  or MX Ergo on Bluetooth via Easy-Switch as an A/B. _(added 2026-06-11 during the
  trackball-lag investigation; updated 2026-06-17 after the first monitor capture)_

- **anytime**: Promote `trackball-mon` out of `~/oneoff/` so an outage stops
  killing it. The 2026-08-16 power-outage reboot killed it and **nothing brought
  it back**: it lives in `~/oneoff/`, not `local/avalir/bin/`, and Avalir's
  `termstart` only pidfile-restarts `keymap-mon`. **Restarted by hand 2026-08-17
  00:01** (pid 103617, `START` + `DEV present` logged, blocked on a read FD on the
  live MX Ergo node) so instrumentation is live again, but the same gap will bite
  at the next outage. Fix is item (d) of the main trackball entry below: move it
  to `local/avalir/bin/` and add a pidfile-gated `termstart` launch, viv-mon /
  keymap-mon style.
  **Doc-accuracy note while you are in there:** the evdev node is **not stable
  across reboots**. It was `/dev/input/event6` throughout the June investigation
  and is now **`/dev/input/event3`** (confirmed against `/proc/bus/input/devices`:
  `N: Name="Logitech MX Ergo"`, `H: Handlers=... event3 ...`). The script finds it
  by name so it does not care, but `summary:avalir-trackball-lag.md` cites the
  event6 path as the liveness check, which will mislead. Check the FD against
  whatever node the MX Ergo currently holds, not a hardcoded number.
  **Status of the investigation itself (asked 2026-08-16, unresolved):** the user
  thought a cause had been found and the monitoring was therefore pointless. Half
  right, and worth stating plainly here so it is not re-litigated: the **mechanism**
  is confirmed (2.4GHz Unifying link drops, firmware buffers the motion, receiver
  flushes the accumulated delta as one oversized report, which is the jump), but
  **which interferer** is not, and `summary:avalir-trackball-lag.md:3` still reads
  "root cause (which interferer) not yet identified; no fix verified." The monitor's
  only remaining job is the discriminator A/B below, which matters only if a *fix*
  is wanted; if the occasional jump is acceptable, close both trackball items and
  stop the monitor. That call has not been made. _(added 2026-08-16 after the
  power-outage reboot; monitor restarted and item rescoped 2026-08-17)_

- **anytime** — Run the next trackball discriminator A/B to split the two
  remaining hypotheses (external 2.4GHz RF emitter vs Avalir's own Unifying
  link-hardware degrading), now that Haven's M570 is exonerated (2026-07-07, see
  Done). Run exactly ONE change at a time, on Avalir, with `trackball-mon`
  free-running. **Pick the test:** (1) **spare Unifying receiver swap** -- the
  cleanest single-variable test: re-pair the MX Ergo to a *different* Unifying
  dongle via solaar (jumps stop => original dongle was degrading, a cheap fix;
  jumps continue => dongle cleared, points at external RF or the mouse's own
  radio). Gated on the user assessing whether a spare receiver is feasible (didn't
  want to cannibalize an in-use one). (2) **Bluetooth A/B via Easy-Switch** -- the
  zero-cost fallback if no spare, and it doubles as a candidate permanent fix: flip
  the MX Ergo to its BT channel (swaps both receiver AND protocol, same
  band/mouse/desk). Clean on BT => Unifying dongle/protocol implicated OR BT's
  freq-hopping dodges an external emitter (either way a working daily-driver);
  jumps persist on BT => the fault follows the mouse across radio stacks, strongly
  favoring external RF and clearing the dongle. **Prefer (1) if the spare is
  feasible; else (2).** **Critical: base rate is ~1 episode per ~6 days, so each
  test needs a MULTI-WEEK window** -- a clean few days proves nothing (that is what
  made the 2026-06-18 readout inconclusive). So this item is just "decide + make
  the change"; **when the test STARTS, record the start date here and ADD a dated
  readout item ~14 days out** (scan `~/local/log/trackball-mon.log` for JUMP lines
  after the start, plus a `pgrep -af trackball-mon` liveness check). Monitor caveat
  for the BT route: on Bluetooth the MX Ergo likely drops out of solaar (so the
  `LINK offline` annotation won't fire), but the evdev JUMP detection -- the actual
  signal -- still works; right after switching, confirm `trackball-mon` still
  resolves the device node under its BT name (`find_event_node` matches /MX Ergo/).
  See the main trackball item's fallback (e) and `summary:avalir-trackball-lag.md`
  "Next steps" #5. _(added 2026-07-07 during the x-aidoc-project load, after the
  M570-exoneration verdict)_

- **anytime** — Haven charging discipline (June 10 crash mitigations, behavior +
  config, no code). The June 10 crash needed three legs stacked; the two easiest
  to remove are about charging: (1) **switch office charging to office-usb**
  (USB-C) instead of the suspect office-ac adapter -- avoids the suspect
  adapter+cable path AND USB-C PD's lower wattage limits the bulk-charge spike;
  (2) **don't let the battery run down to ~16% before plugging in** -- a near-flat
  then-40%-health pack bulk-charges at a constant ~21W, which is what stacked onto the
  video+NoMachine load and crossed the adapter's limit. Keeping it topped up keeps
  charging in trickle/taper. Both are user habits, captured here so they're not
  lost. See `summary:haven-jun10-video-crash.md` "Mitigations". _(added 2026-06-10
  during June 10 crash investigation)_

- **anytime** — (Optional) Try a NoMachine frame-rate / quality cap if further
  video-over-NoMachine power reduction is wanted. Background: the marco-
  compositing-off measurement is DONE (2026-06-10, see Done) -- compositing-off
  is a free but MODEST GPU-clock-up trim that does NOT reduce pkg power, because
  pkg during video-over-NoMachine is CPU-dominated (software decode + NoMachine
  capture/encode), with the GPU 75-85% idle. So the `EnableEGLCapture 0` idea is
  RULED OUT (it would shift capture onto the already-loaded CPU and raise pkg).
  The only NoMachine knob that would actually cut pkg is reducing the streamed
  frame rate / quality (fewer captures+encodes per second). Untried; low priority
  since the charging-discipline + hardware levers dominate. See
  `summary:haven-jun10-video-crash.md` "Mitigations" #4. _(added 2026-06-10)_

- **anytime** — Notification system: add a "delay before popup" option so a
  subscribed Claude only escalates to the Haven zenity URGENT popup after it has
  been waiting > ~30-60s (you genuinely stepped away), instead of instantly.
  Would use the marker's `timestamp` field. Deferred as a future feature during
  the 2026-06-09 opt-in-notifications build (user: "enticing, but maybe a future
  feature"). _(added 2026-06-09 during claude-notify build)_

- **anytime** — Implement the durable keypad-colon fix (TWO_LEVEL/XKB level), now
  that mechanism #2 is IDENTIFIED (2026-06-04): every ECOXGEAR Bluetooth speaker
  connect makes X add an AVRCP "keyboard" device and recompile the keymap (pc105/us
  Xorg-log signature confirmed; historical hits all on weekends, matching the
  Saturday speaker habit). We have an ON-DEMAND REPRODUCER: connect the speaker,
  watch keymap-mon. The stopgap is ALREADY DEPLOYED (2026-06-04): keymap-mon on
  both boxes auto-reapplies `xmodmap ~/.Xmodmap` on detected wipe (REAPPLY log
  lines), shrinking the broken window to ~5s and covering the still-unsolved silent
  mechanism #1 too. What remains is the TWO_LEVEL change (Shift picks the level,
  NumLock irrelevant -- see `keypad-colon-investigation.md` "Fix plan"), which
  needs the user at Haven's keyboard to test the four NumLock/Shift combos, and
  the BT reproducer to verify survival. **Deferred 2026-06-09 (user decision):
  the stopgap is now PROVEN -- keymap-mon caught and reapplied a real wipe on
  2026-06-06 (15:22:55 -> 15:22:56, ~1s), and the user has used the ECOXGEAR
  since with no colon breakage -- so we wait for the wipe to recur DESPITE the
  stopgap, or for NumLock fragility to actually bite, before doing the XKB
  surgery.** Two implementation refinements for when it's taken up (prefer
  `~/.config/xkb/` over editing `/usr/share/X11/xkb/`; prove survival via the
  reproducer and keep keymap-mon as a backstop) are in the investigation doc's
  "Status (2026-06-09)" note. _(added 2026-06-04 during June 4 crash
  investigation; stopgap completed same day; durable fix deferred 2026-06-09)_

- **anytime** — Markdown-viewer rollout (winner: **mdcat**, decided 2026-06-04 on
  aesthetics — glow's margins/reflow/colors lost on raw impact even after the
  TERM fix). Wrapper `bin/mdless` (renamed from `mdv` 2026-06-05): `mdcat
  --ansi` + `--columns` pinned to real terminal width + perl filter fixing
  mdcat's space-inside-italics bug, paged via `$PAGER`. DONE: mdcat installed
  on Haven + Avalir + quin (sha256-verified, tarball stashed in `/var/install/`
  on both home boxes); `setup/local-packages.setup` install section added;
  user-verified working in and out of screen; README "Tools and Scripts"
  section documents it. Build-script port DONE 2026-06-05: mdcat install block
  (pinned 2.7.1 + sha256, loud-skip on checksum failure, idempotent via
  `cmd-available`) added to `$CHEOPSROOT/launch-ec2/control-instance/build`
  between the pjawk and Claude Code sections (committed to cheops as 437b2b429). glow deliberately NOT ported (trial-only; still
  installed on the current quin, remove or ignore at leisure). _(added
  2026-06-04 during markdown-viewer selection session; updated 2026-06-05;
  upstream-report item resolved-as-moot 2026-06-08, see Done)_

- **anytime** — Migrate Tabs Backup & Restore (MV2, bit-rotting) → Tab Session
  Manager (MV3) on both Haven and Avalir. Data preserved on both (Avalir: code +
  4.3 MB data intact but disabled; Haven: code was pruned and restored). Steps in
  the "Tabs Backup & Restore" sections of
  `summary:vivaldi-7.9-upgrade-and-haven-instability.md`. _(added 2026-05-26
  during Avalir Vivaldi 7.9 upgrade)_

- **2026-08-03**: Hardware intervention on Haven: battery replacement + CPU/GPU
  repaste + visual capacitor inspection. **Still recurring:** another silent
  power-off 2026-09-27, on a full battery, 7 s into loading a WebGL map site
  (README "Current Status"). Originally targeted May 24–25 weekend;
  pushed out a week on 2026-05-25, then pushed out ~2 months on 2026-06-03 (user
  hasn't bought a replacement battery and won't for a while: the whole job is
  gated on acquiring the battery, so this date is a re-check, not a hard deadline).
  **Battery sourced 2026-09-21, pending the user's price check:** the part is
  **`L140BAT-4`** (7.7V, 73Wh, 9350mAh, 4-cell Li-polymer, cell
  `2ICP5/50/112-2`); the NS-series Clevo SKUs for this chassis are
  `6-87-NS50S-72B00-E` / `6-87-NS70S-72B00`, and the same pack is also stamped
  `6-87-L140S-72B01`. **Reject anything listed at 15.2V or ~53Wh: that is a
  different pack.** Match on "7.7V + 73Wh + L140BAT-4", not on a seller's model
  list, since aftermarket listings advertise L140/System76 fit and omit the
  NS-series entirely. Genuine-Clevo option seen at sparepartworld ~$126; various
  no-name aftermarket ~$50 on Amazon. Given this box's power-delivery fault
  history the genuine pack is the better buy. Juno has no online spares page, so
  emailing them for the exact SKU for this build is worth a shot.
  Health **re-measured 31.2% of design on 2026-09-21, unchanged from the
  2026-08-31 reading**, so the pack is degraded but stable, not actively falling
  off a cliff. (Do not read the `then-40%-health` figures in the June 2026 crash
  summaries as current: see the battery paragraph in `README.md`, which is the
  authoritative source.) `cycle_count` reads 0 because the EC provides no real
  pack telemetry, so every health figure here is energy-full-vs-design, not a
  vendor gauge.
  _(added 2026-05-23 during May 22 double-crash mitigations; battery sourced
  2026-09-21 during the Haven mic diagnosis)_

- **anytime** — Verify the deep-S3 + LID0-disarm suspend fix on Haven before next
  travel: hit Suspend from the menu, wait ~1 minute, close+open the lid (nothing
  should happen), then power-button to wake. `journalctl -b 0 --grep='PM: suspend'`
  should show exactly one clean entry/exit pair with no spurious wake in between.
  If a wake is logged anyway, the trackball USB Receiver (`3-1`, currently still
  armed) is the next candidate to disarm. _(added 2026-05-23 during May 18 travel
  suspend-drain investigation)_

- **anytime** — Decide path for `~/` (and `~/local/`, `~/.claude/`) backup coverage.
  May 23 audit confirmed Timeshift's RSYNC mode has hardcoded `/home/*` exclusion
  that overrides the user-supplied `exclude` list in `/etc/timeshift/timeshift.json`,
  so the May 17 exclusion rework had zero effect on snapshot contents (latest snap's
  `/home/buddy/` is an empty 4 K directory). Options: (a) accept the gap — Syncthing
  covers `/export/**`, RAPL cap covers crash risk; (b) find the right Timeshift
  override (likely the GUI's "Filter → Users → Include/Exclude" panel, which writes
  somewhere other than the `exclude` array — possibly a `user-rules` block); (c) use
  a separate tool for `~/` (borg, restic, rdiff-backup).
  **If this ever lands, exclude `~/.perl-cpm`.** It became a real directory on
  Haven 2026-09-10 (1.2 GB of rebuildable App::cpm build cache, moved out of
  `/var/tmp/sandbox-test/` when that tree was retired), so bringing `~/` into
  coverage without excluding it would silently undo the Timeshift audit's
  work. _(added 2026-05-23 during
  May 17 follow-up audit; `.perl-cpm` note added 2026-09-10)_

- **anytime** — Timeshift residual: **boot pruning with `schedule_boot=false`**
  is still unprovable. Currently 2 B snapshots (2026-06-10, 2026-06-15) sit
  exactly at `count_boot=2`, so we can't tell whether timeshift prunes B's when
  its own boot schedule is off until Haven reboots a 3rd time (rare). If B's ever
  climb past 2, prune manually and rethink. (The sibling residual -- redundant
  explicit W/M cron lines -- was resolved 2026-07-16, see Done.) _(added
  2026-06-08 during Timeshift reschedule verification)_

- **anytime** — Clean up the dead `/home/buddy/*` exclusion entries in
  `/etc/timeshift/timeshift.json` (26 entries added on May 17). They're no-ops given
  Timeshift's internal `/home/*` default exclude in RSYNC mode. Decision points: (1)
  remove them entirely to keep the config honest, OR (2) leave them in place as
  intentional documentation of which `~/` subdirs we'd want excluded *if* we later
  figure out how to actually include `~/` (i.e., they pre-stage the right exclude
  list for option (b) in the `~/` backup-path TODO above). Low priority either way.
  _(added 2026-05-23 during May 17 follow-up audit)_

- **anytime**: NAS sync/backup tasks now live in the **nas-sync** subproject
  (`nas-sync/TODO.md` + `nas-sync/roadmap.md`; run `nas-sync/bin/whats-next`).
  Moved out so main-project agents don't contend over them. Covers the
  Nakama->B2 rclone cron, the Avalir survey-gap backups, the `~/.config/`
  cleanup, and the Nakama `/share/{music,camera,rpg}` B2 sweep. **Add new NAS
  sync/backup items there, not here.** _(migrated 2026-06-20)_

- **anytime** — Figure out an ordered-playlist path for tracklists that were
  **NOT** on the old phone. The 2026-05-27 `peaceful` sync only worked because the
  app ("Music Player", `mp3.music.download.player.music.search`) had cloud-restored
  the playlist's track order from the old phone; a brand-new playlist has no
  remembered order. The app has no m3u import, ignores MediaStore playlists, and
  its private playlist DB is unreachable (not rooted, not debuggable, `adb backup`
  is empty on Android 13). Options to evaluate: (a) manual in-app reorder; (b) a
  different player that reads MediaStore/`.m3u` playlists (the MediaStore-injection
  recipe already produces a correctly-ordered system playlist such an app would
  pick up); (c) root. See `summary:phone-music-playlist-sync.md`.
  _(added 2026-05-27 during peaceful.m3u phone sync)_

- **anytime** — Install Syncthing on the new phone (`pixel-4a`) and set up
  continuous sync of the camera folder (`/sdcard/DCIM/Camera/`) to a tailnet
  peer — Avalir is the natural choice (already a Syncthing hub). Pulls photos
  off the phone without manual `adb pull` steps and works over both LAN and
  Tailscale when off-LAN. Fits the existing Syncthing architecture; will need
  a new folder definition on the receiving side and a per-device "send only"
  config on the phone. _(added 2026-05-25 during phone replacement session)_

- **2026-10-04**: Vim control-key-map heisenbug: **declare it cured and remove the
  instrumentation** if the Avalir timer is still clean (that date is where
  cumulative clean exposure reaches p<0.05). **WIDENED 2026-09-27** at the user's
  call (~58 clean days, ~7% coincidence): extracted 9.2.0881 staged at
  `~/local/vim/current` on BOTH boxes, `/usr/local/bin/vim` symlinked to its
  `AppRun` on both (user-run 16:14), `timer` alias back to plain `vi`,
  `rc/vim-vroom` got `g:nogx`. **Regression 16:22 – 16:30, fixed:** the AppImage
  skipped Debian's `/etc/vim/vimrc`, so plain vims ran `compatible` and ignored
  every Ctrl map; now symlinked into the 9.2 install on both boxes (redo on every
  version bump), plus `g:nogx` in `rc/exrc`. Verified with real keystrokes in a pty.
  A break in ANY vim started after 2026-09-27 16:30 is now meaningful:
  next lever `set keyprotocol=` in `rc/exrc` + `rc/vim-timer`. Details: the
  2026-09-27 section of `summary:vim-control-key-map-bug.md`.
  **History of this item below.** Originally dated 2026-09-22 to CHECK whether the
  vim 9.2 trial held. APPLIED 2026-07-31 (Avalir only, timer only): the vim 9.2.0881 AppImage
  lives at `~/local/vim/vim` and the `timer` alias in `rc/tcshrc` now invokes it
  explicitly instead of `vi`; `rc/vim-timer` gained `:let g:nogx = 1` to kill a
  9.2 `gx`-vs-`g` mapping-prefix regression. Everything else on both boxes is
  still distro 8.2, on purpose, so a recurrence in the timer is still meaningful.
  **Trial confirmed started 2026-07-31 17:50** (old session `VimLeave` 17:50:27,
  new `VimEnter pid=514482` 17:50:42), so the clock runs from then.
  **How to check:** `~/local/log/vimkeys/timer-events.log` plus any new
  `broken-*.txt`; also confirm the running timer vim is still the new binary. Note
  an AppImage appears as **two** processes -- the launcher `/home/buddy/local/vim/vim`
  AND the real binary at `/tmp/.mount_vim*/usr/bin/vim` -- plus a `fuse.Vim-*`
  mount, so the `.mount_vim*` path is the positive signal, not a problem. If NO
  recurrence: widen it (point `fe_vi` at the same binary -- note it hardcodes bare
  `"vim"` in 6 places, so add one `$vim` variable -- and/or symlink
  `/usr/local/bin/vim`, then repeat on Haven), and only THEN consider removing the
  instrumentation. If it DID recur: the next lever is `set keyprotocol=` in
  **`rc/exrc`** (global) and **`rc/vim-timer`** (because `-u` skips exrc); the
  capture will also finally tell us whether 9.x still flips the flag on an
  unsolicited sequence.
  **Caution when widening:** re-check the `gx` regression for every `-u` config
  that maps bare `g` (`rc/vim-help`, `rc/vim-genhtml`, `rc/vim-vroom`). (A former
  claim here that plain vims escape it via `&cp` was wrong; `rc/exrc` now sets
  `g:nogx` too.)
  Background, and two escalation paths that are CLOSED so don't re-walk them:
  (a) the `t_TI`/`t_TE` active-disable in `rc/vim-timer` is **inert** -- it was
  confirmed live in the running process, but GNU screen silently **drops**
  `CSI > 4 ; 0 m` (measured with a `script`-captured pty test), so it never
  reached the terminal; and screen only sends the outer init string on *attach*,
  which for the 8-month-old `base` session is ~never, so a screen-level
  `termcapinfo is=` variant is not the easy win either;
  (b) **`apt upgrade` will NOT fix it** -- the full `apt-get changelog vim`
  mentions modifyOtherKeys only in 8.1.2261 (2019, unrelated) and never cites
  #9014/#11403/#11413; every `-1ubuntu2.x` is CVE-only.
  (c) **DONE 2026-09-09**: taken on both boxes to `.36`, not the `.34` this note
  used to name (`.35` exists only because the `CVE-2026-28417` fix was
  incomplete). Avalir `.11` and Haven `.8`, both to `2:8.2.3995-1ubuntu2.36`: 84
  CVEs, 5 packages, no reboot, and the trial was undisturbed (pid 21425 verified
  alive afterward). Fixes nothing for the control-key bug, as expected.
  Also settled 2026-07-31: the fix is patch **9.0.0930** (`'keyprotocol'`), NOT
  "PR #11413 / 9.0.0954" as older notes said -- that PR was closed unmerged. And
  the terminal stack (once TBD) is `SCREEN -S base`, a PPID-1 daemon with TWO
  displays: local kitty 0.21.2 plus Haven (<haven-lan-ip>) over SSH at
  `TERM=xterm-256color`. Also do NOT grab `ppa:jonathonf/vim` -- its newest jammy
  build is 9.0.0749, i.e. *short* of the fix.
  STILL OPEN separately: Haven is entirely uncovered by this trial (still 8.2), and
  a global setting there would go in `rc/exrc`, NOT a new `~/.vimrc`—creating one
  would shadow and disable `~/.exrc`, which is what actually holds the global Ctrl
  maps (`<C-Y>`, `<C-P>`, the `<C-C><C-x>` family).
  **CONFIRMED RECURRENCE on Haven, 2026-09-27**, in a plain (non-timer)
  `vim-session election` (pid 326632, started Sep 20, ~7 days' uptime). Expected,
  since Haven was still on 8.2, and it prompted the widening above.
  See `summary:vim-control-key-map-bug.md`: the 2026-07-19 section for the
  mechanism and the getchar()=20 correction, the 2026-07-31 sections for the
  workaround disproof, the costed routes, and what was deployed.
  **Reading 2026-09-09: still clean, still NOT conclusive, do not declare a win
  yet.** Zero recurrences across **40 days** of trial, in two sessions: 16 d
  (ended by the 2026-08-16 power outage) and the current one, **24 d and still
  running** (`VimEnter pid=21425`, 2026-08-16 22:24:11, still the AppImage per
  the two-process `.mount_vim*` signature). All three `broken-*` captures
  predate the trial.
  **Why that is not enough, quantified.** Session ages at the three breakages
  were **1 d, 15 d, 11 d**, so 24 clean days does beat every session that broke.
  But the unfixed 8.2 setup also produced a clean session of **35 d 21 h**
  (2026-05-29 to 2026-07-04) that the current one has NOT yet matched, and 3
  breakages in 65 days of pre-trial exposure is 1 per 21.7 days, making 40 clean
  days a ~**16%** coincidence. Roughly 1 sigma: directional, not a result.
  **Two milestones, both free (just do not restart the timer vim):**
  - **2026-09-21 19:18**: current session passes the 35 d 21 h record. The
    meaningful one, and what this item is dated for. Any Avalir reboot resets it.
  - **2026-10-04**: cumulative exposure reaches 65 days, where a clean run hits
    p<0.05. Robust to restarts.
  Captures are user-triggered (`TimerDump`), not automatic, so "no `broken-*`
  file" means the user did not hit it, not that a detector proved absence: the
  same is true of the three historical captures, so the comparison holds.
  _(added 2026-05-27, cause identified + workaround applied 2026-07-19, workaround
  disproved / options re-scoped / vim 9.2 trial deployed 2026-07-31 during the
  third live capture; interim reading 2026-08-16 after the power-outage reboot;
  re-read and re-dated 2026-09-09 with the session-length analysis)_

- **anytime**: Reconcile the screen `rc` files with the repo. User flagged this as
  **"might be more complicated than you think"** and wants it done when there is
  time and brainpower to spare, so do NOT treat it as a mechanical diff-and-merge.
  What was observed 2026-07-31 while chasing the vim heisenbug:
  - **`~/.screenrc.base` is a REAL FILE, not a symlink** (2151 bytes, mtime
    2026-04-03), even though every sibling is symlinked into the repo:
    `.claudewin`/`.sandbox`/`.vagrant` -> `local/avalir/rc/`, and
    `.logs`/`.monitor`/`.push`/`.search`/`.vctools` -> `rc/`.  So the live `base`
    layout is unversioned and has drifted.
  - Drift vs `local/avalir/rc/screenrc.base`: **live-only** windows `haven`
    (`ssh haven`), `ai-ce`, `ai-common`, `ai-cheops`, `ai-quin`, `ai-proj` (the last
    five all `source .screenrc.claudewin` or `.sandbox`); **repo-only** windows `bc`,
    `cloudfront`, `zadash`; plus one changed line, live `ssh nakama` vs repo
    `ssh taaveren`.  The live file is clearly the newer/real one, so this is
    "promote live into the repo", not "restore repo over live" -- but the repo-only
    windows need a decision each (deliberately retired, or lost?).
  - **Related dead-file trap:** `local/tyr/rc/screenrc.timer` had the keylog
    instrumentation added to it in commit `8dc45bf`, but **tyr is a legacy host and
    that file is not used on Avalir** -- Avalir's `screenrc.base` just does
    `stuff "timer\015"`, i.e. it invokes the `timer` alias from `rc/tcshrc`, which is
    the single source of truth.  That edit was wasted, and the summary doc has been
    corrected.  Worth deciding whether `local/tyr/` should be pruned outright.
  - Caution: the live `base` session dates from 2025-12-05, so editing any of this
    changes only *future* sessions, and Avalir does not reboot. Don't expect to see
    the effect without an explicit new screen session.
  _(added 2026-07-31 during the vim control-key-map heisenbug work)_

## Done

- ~~2026-09-21~~: **The RAPL package-power cap was never actually in force, and
  has now been removed rather than repaired.** Answers the long-open "Validate
  RAPL cap is working" item. Measured 20 days into an uptime: PL1 **15W**, PL2
  **61W**, against the 20W/27W `termstart` wrote. termstart demonstrably ran (its
  `chmod`, the 400MHz GPU cap, the governor and `viv-mon` autostart all still in
  force), so only the RAPL writes failed to stick, and RAPL is **not** BIOS-locked
  as that item guessed: a no-op write is accepted. Ruled out AC-vs-battery
  (identical on both) and TLP's `PLATFORM_PROFILE_*` (that ACPI interface does not
  exist here); leading unproven suspect is **thermald**. **Decision (user):
  declare it moot and drop it**, since live PL1 15W is already stricter than the
  20W we asked for, so forcing it would *raise* sustained power, and the June 4
  killer was a sub-ms transient RAPL cannot see. Applied to
  `local/haven/bin/termstart`. This also retires the companion item about moving
  the `intel-rapl:0` writes into a systemd unit ahead of `juno-pp`/TLP: there are
  no writes left to order. Caveat recorded in the script and the summary: stock
  PL1 is 200W, so the protective 15W is thermald's doing, and if PL1 is ever seen
  back at 200W this needs revisiting.
  [summary:haven-rapl-cap-not-holding.md](summary:haven-rapl-cap-not-holding.md).
  _(added 2026-05-23 during May 22 double-crash mitigations, resolved 2026-09-21
  during the Haven mic diagnosis)_

- ~~2026-09-18~~: **Zadash's `screen-bufsave` had been dead ~11 months from a
  Path::Class::Tiny version skew; moot now, but the trap is worth keeping.**
  Every run died on `Can't locate object method "mkdir" via package
  "Path::Class::Tiny"` at `screen-bufsave` line 55 (`-d $dir or $dir->mkdir`):
  Zadash has **0.04_01** under perlbrew perl **5.14.4**, which has `mkpath` but
  no `mkdir`, while quin, Haven and Avalir all have **0.06**, which has both.
  Because the day directory is only created once a day, it failed silently from
  the first new day onward; last good buflog was **2025-10-15**. Resolved by
  circumstance rather than repair: Zadash no longer runs `screen-bufsave` at
  all. **Two things to carry forward:** `$dir->mkpath` would have been the
  portable spelling (it exists in both versions), and when Graymoor is built,
  don't reproduce a stale perl/CPAN stack or this returns.
  _(added and completed 2026-09-18)_

- ~~2026-09-18~~: **Gave quin swap, and capped its journal.** A 4 GB `/swapfile`
  plus fstab entry, on a box that had **zero swap** at ~100% memory commitment:
  that combination is what made the 2026-09-17 OOM kill possible. Also capped
  journald at `SystemMaxUse=1G` (it had no cap at all, and had reached 3.8 GB),
  reclaiming 2.8 GB while keeping ~15 days of retention. Verified recipes for
  both: [quin-rebuild-checklist.md](quin-rebuild-checklist.md). Incident:
  [summary:quin-screen-oom-kill.md](summary:quin-screen-oom-kill.md).
  _(added 2026-09-18, completed 2026-09-18)_

- ~~2026-09-18~~: **Squared up `screen-bufsave -C` across all hosts.** quin and
  haven now pass `-ACq`, matching Avalir, which had had the fix all along; the
  README had called it "the easy fix" since Apr 2026 but it lived only in prose,
  with no TODO item, so it never got applied. Caemlyn's crontab was deleted (the
  machine is gone for good) and zadash deliberately no longer runs
  `screen-bufsave` at all. Caveat on what `-C` buys: it only fires
  `screen-cleanup` at ≥20 stale screen procs, so at one zombie per hour that is
  ~20 hours of latency, turning a week-long silent outage into a day.
  _(added 2026-09-18, completed 2026-09-18)_

- ~~2026-09-15~~: **Fixed `myperl::Gmail::search()` silently truncating at 100
  messages.** It passed no `maxResults` and never followed `nextPageToken`, and
  the Gmail API defaults `maxResults` to 100, so every query matching more lost
  the overflow with no error. Gmail returns newest-first, so the loss landed on
  the OLDEST mail in the window: exactly what an incremental "since last check"
  tool depends on. Caught because `qnap-mail-check` reported exactly "Found 100
  message(s)"; the same window now returns **107**. `search()` now pages to
  exhaustion, and `access_token` is memoized so a paged walk mints one token
  (that helps in-process callers only, NOT `qnap-mail-check`, which forks a
  fresh `gmail-personal` per message and so pays a token per fetch anyway).
  _(completed 2026-09-15)_

- ~~2026-09-15~~: **Built `power-witness` and wired it into Avalir's
  `termstart`.** Polls five signals every 30s (both UPSes via `upsc`, Eero UPnP
  on TCP 1900, Eero DNS resolving an external name, the Nokia on TCP 443) and
  appends to `~/.power-witness.log` only on state CHANGE, plus a heartbeat every
  ~30 min. Measured **0.16s per poll**, nearly all I/O wait.
  Why it exists: the Internet UPS is monitored *through Nakama*, so that
  monitoring dies exactly when the interesting thing happens, and "Nakama went
  quiet" cannot by itself distinguish "the UPS dropped the load" from "Nakama
  alone died". The Eero and Nokia are on the same UPS but their own power paths,
  so they break the tie. Disambiguation table is in the script header.
  Started by hand as well as wired in, since Avalir effectively never reboots.
  Guard-restart in `termstart` follows the existing `keymap-mon` pidfile pattern.
  _(completed 2026-09-15)_

- ~~2026-08-23~~: **Bi-weekly QNAP/Nakama mail review run** (window 2026-08-09 to
  2026-09-15, 37 days). Nothing actionable in the device alerts: the recurring
  `DataVol1`/pool "80%" storage warnings (2026-08-26, 09-05, 09-06, tracked by
  its own item above) and the power events for the two known unclean losses plus
  the benign 2026-09-06 restart. **Zero security advisories for the second
  consecutive run**, which triggered the pre-registered cross-check; see the
  re-armed item above for the finding (a real publication lull since late June,
  provisionally). Also turned up a tooling bug that was capping the run at 100
  messages, now filed as its own item. Re-armed for **2026-09-29**; cadence held
  at bi-weekly, since Nakama remains non-internet-exposed.
  _(added 2026-06-28, completed 2026-09-15)_

- ~~2026-09-14~~: **Fixed the unanchored prefix match in archer-boot's
  `contains`** (`lib/bash/fileops`, WORK repo). `[[ $path == "$dir"* ]]` matched
  on a bare prefix, so `contains ~/workproj/CE ~/workproj/CE-mounted` was true
  and `discover-project` could misattribute a project. Now
  `[[ $path == "${dir%/}"/* || $path == "$dir" ]]`: the `%/` strips the trailing
  slash that only `/` canonically carries (re-verified before fixing that the
  naive `"$dir"/*` anchor makes `dir=/` match nothing), and the second clause
  keeps a dir containing itself, as `Path::Class::Dir` does. What let this
  survive was the test coverage: all three `contains` cases in `t/env.t`
  asserted "works" and none asserted a failure, which is exactly the axis the
  bug lived on. So the new cases (sibling dir, the dir itself, `dir=/`) went in
  first, and the sibling one was confirmed failing before the fix landed. Full
  `prove t/` passes (2121 tests). The live caller was regression-checked
  directly: `bin/register-project` emits `if contains '$root' "$1"` into every
  generated `discover-me`, and with that exact shape `CE` and `CE/lib` still
  resolve while `CE-mounted` no longer does.
  _(added 2026-08-05, completed 2026-09-14)_

- ~~2026-09-01~~: **Double-sleep fix confirmed held, in a real field test.** AC
  cord came loose 2026-09-09; battery ran down to the critical threshold, and
  the machine hibernated **unattended** for the second time since the Sep 1
  fix. `journalctl -b 0 -k --grep 'hibernation entry'` shows exactly **one**
  entry for the day, so no recurrence. Monotonic timestamps put the
  freeze/image-write/S3-entry sequence at ~65 s (matching the Aug 31 baseline),
  after which the box sat suspended in S3 **~3 hours** (17:53 – 20:55 PDT)
  before charging resumed and it woke instantly with **no LUKS passphrase**:
  proven by an unchanged boot ID (`825606df...`, continuous since 2026-08-31)
  rather than by say-so. `GetCriticalAction` still reports `HybridSleep`, so
  none of the four load-bearing pieces degraded. The wake logged a new,
  self-recovered `xhci_hcd 0000:00:0d.0: xHC error in resume, USBSTS 0x401,
  Reinit`, not investigated since nothing else misbehaved. The
  journal-timestamp trap this diagnosis turned up is recorded in the README's
  "Haven's battery" section.
  _(added 2026-09-01 after the field test, confirmed 2026-09-09)_

- ~~2026-09-03~~: **Exit node on quin: abandoned deliberately, and the advertisement removed.** quin appeared in
  `tailscale exit-node list` and its tunnel is healthy (`tailscale ping`, 0%
  loss, ~72ms direct), but it does not actually forward traffic: selecting it as
  an exit node black-holes the client's entire egress. That is what cut Haven
  off on 2026-09-02 22:58 and stranded the Claude session running there, which
  then could not undo its own change. Most likely `net.ipv4.ip_forward` or the
  NAT masquerade rule is off on quin (a common regression after a relaunch, and
  quin gets relaunched a lot).

  **RESOLVED 2026-09-03: don't do this at all. quin is the wrong machine for
  the job, and the advertisement has been removed** (`tailscale set
  --advertise-exit-node=false`, so `tailscale exit-node list` is empty again and
  the black-hole hazard is gone).

  There were **two** blockers, not one. The first was indeed forwarding:

      net.ipv4.ip_forward = 0
      net.ipv6.conf.all.forwarding = 0

  Those are now set to 1 and persisted in `/etc/sysctl.d/99-tailscale-exit-node.conf`
  (harmless to leave). But fixing them **did not work**, and a guarded end-to-end
  retest still got nothing through. The real blocker is quin's own firewall: its
  `ip filter FORWARD` chain ends in a catch-all

      counter packets 19 bytes 8448 reject

  and that counter incremented by exactly the test traffic. `reject` rather than
  `drop` is also why the failure presents as "Connection refused" once forwarding
  is on, versus the timeouts seen while it was off.

  **That rule is work-managed and not durably editable**: `ufw` is inactive, the
  `nftables` systemd unit is disabled, and `/etc/nftables.conf` is the stock 2022
  Ubuntu default containing nothing of the sort, so the ruleset is installed at
  runtime by quin's provisioning. Anything done live would be reverted at the
  next relaunch, and quin gets relaunched constantly.

  **Beyond the mechanics, this is the wrong idea on policy grounds**: quin is
  *work* EC2 infrastructure. Routing household browsing through it puts personal
  and family traffic through company AWS, on the company's bill, against a
  firewall policy someone set deliberately. If a tunnel workaround is ever wanted
  for a future ISP outage, use a personal VPS or a commercial VPN, not quin.
  `NetfilterMode: 2` / `NoSNAT: false` were fine throughout: masquerade was never
  implicated, and quin's own egress was healthy (0% loss, 5.9 ms to heroscapers).

  **Correction to an earlier version of this item: a shell on quin does NOT
  need the interactive Tailscale SSH approval.** Use the documented route from
  the README's quin section, plain SSH on port 8822 as `bburden`:

      ssh -p 8822 bburden@<quin-tailscale-ip>

  That works unattended and has passwordless sudo. Tailscale SSH is a separate
  mechanism and is the wrong tool here.

  Nothing further to do: the advertisement is off, so no client can select a
  broken route. **The standing lesson, if anyone builds an exit node anywhere:
  verify by fetching THROUGH it, never by the tunnel's health.** A tunnel that
  pings at 0% loss tells you nothing about whether the far end forwards, and
  believing it is what cut Haven off. The retest that produced these findings
  used a watchdog (`sudo setsid nohup bash -c 'sleep 75; tailscale set
  --exit-node='`) armed *before* engaging, so a black-hole self-heals instead of
  stranding the session: do that too. Mechanism and recovery one-liner: the
  exit-node trap section in `README.md`. _(added 2026-09-02 after recovering the
  stranded Haven session; root-caused, retested and closed 2026-09-03 from Haven)_


- ~~2026-09-03~~: **Flume/Cogent packet loss: CLEARED on its own, no report to
  Flume needed.** Rechecked 2026-09-03 00:20 PDT from Haven, on the normal fiber
  path (verified not tunneled: no default route in table 52, public IP still
  `<home-wan-ip>`). All four destinations that failed the night before are at
  **0% loss**: heroscapers `<heroscapers-ip>` (was 90%), access.paylocity
  `<paylocity-ip>` (was 60%), news.ycombinator `<hn-ip>` (was 90%), AdGuard
  DNS `94.140.14.14` (was 80%). Pages that returned "200 with 0 bytes" now fetch
  in full (heroscapers 164 KB, Paylocity 22 KB, HN 34 KB), and the AdGuard DoT
  handshake completes, so the kids' Private DNS works again.

  **What actually changed: Cogent re-routed, and traffic still transits Cogent.**
  Hops 1 – 4 are identical to the bad trace, but hop 5 is now `<cogent-hop-b>` at
  4.9 ms where it used to be `<cogent-hop-a>` at 93% loss, and latency now climbs
  gradually across the continent (5 → 19 → 37 → 53 → 68 ms) instead of jumping
  straight to 134 ms. End-to-end latency roughly halved: heroscapers 166 → 77 ms,
  HN 145 → 55 ms. So the fault was one degraded segment inside Cogent, routed
  around, and nothing in the house was ever involved.

  Incidental validation of the method in `summary:flume-cogent-transit-loss.md`:
  the healthy trace still shows 50 – 75% loss at intermediate hops 6, 8 and 9
  while hops 7, 10, 11, 12 and the destination are all 0%. Textbook ICMP
  rate-limiting artifact. Do not read those as real.
  _(added 2026-09-02, completed 2026-09-03)_

- ~~2026-08-31~~: **Hibernate round-trip test on Haven: PASSED.** Run from the
  Mint Menu rather than `systemctl hibernate`, deliberately: the menu acts as the
  session user, which is the identity the polkit override governs, so it
  exercises strictly more of the chain. Resume was perfect (same desktop, tabs, a
  paused video still on its frame, NoMachine reconnecting itself), and it was a
  true resume rather than a cold boot: one continuous boot ID and unbroken uptime
  across the hibernation. Hibernating *looks* like a hang (screen darkens,
  machine comes back on showing the frozen desktop and dead to all input while it
  writes the image, then darkens again for real), and the image was 24.4 GiB of
  mostly throwaway page cache, so `termstart` now caps `/sys/power/image_size` at
  8 GiB. Details in
  [summary:haven-aug31-critical-battery-poweroff.md](summary:haven-aug31-critical-battery-poweroff.md).
  _(added 2026-08-31, completed 2026-08-31)_

- ~~2026-08-17~~: Migrated Avalir's `eno1` from legacy ifupdown to NetworkManager,
  so the wired link finally fails over on its own. Motivation was the 2026-08-16
  outage, where WiFi could not take over because ifupdown's metric-0 default route
  outranked NM's metric-600 WiFi route and NM had no authority over the wired side
  (full reasoning in the README "Power" section). Now: profile `Wired connection 1`,
  autoconnect, DHCP, metric 100 vs WiFi 600 so wired stays preferred; ifupdown
  stanza removed with backups at `/var/tmp/eno1.ifupdown.{bak,removed}-20260817`.
  **Confirmed the payoff live:** NM applies a **+20000 route-metric penalty** to a
  device failing its connectivity check, observed as eno1 briefly at metric 20100
  before settling back to 100. `nmcli device disconnect eno1` works now too.
  **The trap, if this is ever redone: NM changes the DHCP client identity and
  therefore the address.** The migration moved Avalir off its reserved
  **<avalir-lan-ip>** (to .39, then .52 while chasing it), which broke name-based
  access from Haven, whose `/etc/hosts` hardcodes .44, and would have hit Zadash
  and the Eero reservation too. Neither `ipv4.dhcp-client-id mac` nor `none`
  recovered it. The fix was reading the identifier dhclient had actually been
  sending, out of `/var/lib/dhcp/dhclient.eno1.leases`: an **RFC 4361** client-id,
  IAID + DUID-LLT, which the Eero reservation is keyed to. Setting it verbatim
  restored .44 immediately:
  `nmcli connection modify 'Wired connection 1' ipv4.dhcp-client-id 'ff:41:30:02:b7:00:01:00:01:2f:92:de:23:1c:83:41:30:02:b7'`
  Verified end to end afterward: Avalir on .44, wired preferred, internet and DNS
  up, and from Haven `getent hosts avalir`, `ping avalir`, and `ssh avalir
  hostname` all correct. _(completed 2026-08-17)_

- ~~2026-08-12~~: Nakama `/share/incrementals` was shadowed onto the 16 MB
  `/share` tmpfs, silently sending `purple-snapshot` into RAM for seven weeks
  after the failed 2026-06-20 firmware reboot. Found from this side during the
  Pidgin notification-sound investigation, fixed the same day in the subproject
  (symlink restored, destination assertion + a 4-hourly share sweep + URGENT-popup
  alerting added). Distinct from the "80% storage alert" item, which is untouched:
  different filesystem. Write-up and the one remaining root-cause task live in the
  subproject: [nas-sync/summary:nakama-tmpfs-shadowing.md](nas-sync/summary:nakama-tmpfs-shadowing.md)
  and `nas-sync/TODO.md`. _(added 2026-08-12, completed 2026-08-12)_

- ~~2026-08-09~~: Bi-weekly QNAP/Nakama mail review (was the dated 2026-07-30
  item; ran 10 days late). **DONE; nothing actionable.** Ran `qnap-mail-check`
  authoritatively on Haven; last-check pointer advanced 2026-07-16T14:23 ->
  2026-08-09T04:37. 55 messages in the window, **all noise**: 48 IHM disk-health
  scans and 7 QNAP marketing pieces, all auto-suppressed. No security advisories,
  no Critical Log Alerts, no storage/network/power alerts. Because the firmware
  item flags this box as running CVE-affected QTS 5.2.7, the classifier's
  "nothing actionable" verdict was not taken on trust: a second `--no-update
  --all --since 2026-07-16` pass showed all 57 raw messages, confirming the
  marketing bucket held only product launches, awards, and a cybersecurity-survey
  sweepstakes, with no misfiled advisory. Two observations worth carrying: the
  IHM scans report the single 4TB disk **healthy on every one of ~25 daily runs**
  (reassuring given there is no redundancy), and **no storage-threshold alert
  fired at all** this window, the first clean stretch since the Apr 4 -> Jun 20 ->
  Jun 28 series, which weakly suggests free space is no longer bouncing across
  80% (not conclusive: QNAP may only alert on a crossing, not continuously). The
  zero-advisory result is flagged on the re-armed item for confirmation next run.
  Re-armed for 2026-08-23; cadence held at bi-weekly, since the box remains
  non-internet-exposed and that is what the interval is coupled to. _(added
  2026-06-28 during the QNAP/Nakama email scan, completed 2026-08-09 during the
  x-aidoc-project session)_

- ~~2026-07-16~~ — Removed the redundant explicit weekly/monthly Timeshift cron
  creates from `conf/crontab/haven-timeshift.cron-d` (the `--tags W` 04:43-Sun and
  `--tags M` 05:03-1st lines), leaving only the daily `--tags D` (04:23) and the
  `@reboot --tags B`. Timeshift auto-promotes the daily create to W/M when a
  weekly/monthly is due (governed by `schedule_weekly/monthly` + `count_*` in
  `timeshift.json`; promotion verified 2026-06-08), so the explicit lines only
  duplicated that -- a not-wrong-but-unnecessary second path that bred confusion.
  Documented the promotion behavior in the file header with a "do not re-add
  them" note. Deployed to Haven: `sudo cp` to `/etc/cron.d/timeshift-local`
  (a hand-maintained copy, NOT a symlink / not `makeln`-managed), verified
  byte-identical to source, 644 root:root, only the D + @reboot B cron lines
  remain, cron running. Confirmed this touches nothing the Timeshift GUI manages
  or overwrites (the GUI only owns `timeshift.json` + the `timeshift-hourly/boot`
  crons it rewrites; our `timeshift-local` it never touches). _(added 2026-06-08
  during Timeshift reschedule verification, completed 2026-07-16 during the
  x-aidoc-project session)_

- ~~2026-07-16~~ — DRY'd up `bin/term-quin` to use the shared `bin/sandbox-ssh-target`
  helper instead of its own inline `tailscale status | awk '/quin-/'` lookup, so
  term-quin and the notification monitor now share one definition of how to reach
  the current sandbox. The helper's `-p 8822 user@ip` output folds in the port and
  `$CE_REMOTE_USERNAME` that term-quin used to assemble by hand (and anchors the
  hostname match to `^quin-`, tighter than the old line-wide `/quin-/`). Verified:
  `bash -n` clean on term-quin and on its generated wrapper; the helper resolves
  the identical IP the old inline code did (<quin-tailscale-ip>); and a live
  `ssh $(sandbox-ssh-target) hostname` connected end-to-end (returned
  `quin-i-05db6a89fd70b2354`, exit 0), confirming PATH resolution + `$target`
  word-splitting + connect all work. Full interactive GUI launch not exercised
  from the agent session (SANDBOX was an error-string there), but the changed
  code path is verified live. _(added 2026-06-09 during claude-notify build,
  completed 2026-07-16 during the x-aidoc-project session)_

- ~~2026-07-16~~ — Gave Avalir the same `keymap-mon` crash-restart parity Haven
  got in `68d29cd`. This WAS that commit's filed TODO -- 68d29cd fixed only Haven
  and filed this item for Avalir; verified 2026-07-16 it had not since been
  applied (no pidfile write, no termstart reference, no uncommitted edits).
  Mirrored the two Haven edits onto Avalir's copies: `local/avalir/bin/keymap-mon`
  now writes `~/.keymap-mon.pid`, and `local/avalir/bin/termstart` gained a
  `kill -0` pidfile guard that relaunches it -- a standalone block, since Avalir's
  termstart has no viv-mon/bulk-charge monitor group to join. Also restarted the
  live watcher (running since 2026-06-01 under the old code, so it had never
  written a pidfile): old pid 2732703 -> new 3943951, which wrote the pidfile and
  logged a clean START with kc91's colon mapping intact. `bash -n` clean on both
  scripts; guard verified idempotent (skips while the watcher is alive). Latent
  insurance -- Avalir effectively never reboots -- but a crash will no longer
  silently break the keypad colon there the way it did on Haven. _(added
  2026-07-15 in 68d29cd during the Haven keypad-colon watcher-restart fix,
  completed 2026-07-16 during the x-aidoc-project session)_

- ~~2026-07-16~~ — Weekly QNAP/Nakama mail review (was the dated 2026-07-14 item;
  ran 2 days late). **DONE; nothing actionable.** Ran `qnap-mail-check`
  authoritatively from Avalir (re-exec'd to Haven, last-check pointer advanced to
  2026-07-16T14:23). 21 messages since the 2026-07-07 last-check, **all noise**
  (18 IHM disk-health scans, 3 QNAP marketing), auto-suppressed -- no security
  advisories, no Critical Log Alerts, no storage/network/power alerts. Note the
  2026-07-02 "[App Center] Updates temporarily unavailable" CRITICAL flagged last
  cycle did NOT recur, consistent with it having been the transient QNAP-side
  hiccup diagnosed then. Re-armed for 2026-07-30, and cadence **extended weekly ->
  bi-weekly** this run (two consecutive clean routine checks + box still
  non-internet-exposed; see Outstanding). _(added 2026-06-28 during the
  QNAP/Nakama email scan, completed 2026-07-16 during the x-aidoc-project
  session)_

- ~~2026-07-07~~ — Weekly QNAP/Nakama mail review (was the dated 2026-07-05 item;
  ran 2 days late). **DONE.** Ran `qnap-mail-check` authoritatively from Avalir
  (re-exec'd to Haven, last-check pointer advanced to 2026-07-07T21:46). 21
  messages since the 2026-06-28 last-check: one **[CRITICAL] device "Critical Log
  Alert"** dated 2026-07-02 -- "[App Center] Updates are temporarily unavailable.
  Please try again later" (transient QNAP-side App Center hiccup, not a device
  fault; App Center updates were flowing as of 2026-06-26 per the firmware item
  above, so likely a temporary outage -- recheck next cycle). The other 20 were
  routine noise (18 IHM disk-health scans, 2 QNAP marketing), auto-suppressed.
  Re-armed for 2026-07-14 (see Outstanding). _(added 2026-06-28 during the
  QNAP/Nakama email scan, completed 2026-07-07 during the x-aidoc-project load)_

- ~~2026-07-07~~ — Re-check the Haven-mouse-OFF trackball test (was the dated
  2026-07-02 item). **DONE; VERDICT: Haven's M570 EXONERATED -- the jumps recur
  with it physically removed to the den.** trackball-mon confirmed VALIDLY alive
  the whole window: pid 164896, continuous since the 2026-06-11 deploy; its open
  FD 4 -> `/dev/input/event6`, which is the live "Logitech MX Ergo" node right now;
  process blocked in `evdev_read`. So the long log silence is a genuine clean
  stretch, NOT a wedge -- the monitor only writes on a JUMP / jump-triggered LINK
  probe / device-node change, there is no heartbeat, so no news = no jumps.
  Timeline after the M570 moved to the den ~2026-06-17 15:30: a full JUMP cluster
  on **2026-06-23** (13:02:12, 13:02:18, 13:46:19) carrying the diagnostic
  signature (post-gap oversized delta + `LINK offline` coincident at 13:02) --
  ~6 days AFTER physical separation -- then ~14 clean days to 2026-07-07. Per this
  item's own decision rule ("JUMPs still occurring = M570 cleared"), the
  permanent-separation test returns a definitive NEGATIVE, much stronger than the
  2026-06-18 INCONCLUSIVE 27h readout. The root-cause hunt stays open (main
  trackball item, still Outstanding) but narrows to the two remaining hypotheses:
  **external RF interference** or **Avalir's own Unifying link-hardware degrading**;
  sub-item (b) updated to match. _(added 2026-06-18 during the trackball test
  readout, completed 2026-07-07 during the x-aidoc-project load)_

- ~~2026-06-29~~ — Analyze the empirical office AC adapter swap (DTK 90W swapped
  in 2026-06-15, boundary mark `2026-06-15T19:05:18-0700 office-ac`). **DONE;
  VERDICT: old office-ac adapter CONFIRMED as the source of the ~5/day excess AC
  transitions.** Post-swap (~13.6 days, run on Haven) office-ac fell from the
  19.9/day pre-swap baseline to **14.6/day** (200.4h, 122 ev) -- right at the
  common floor (office-usb 13.6, den-ac 15.4) -- while the contemporaneous
  known-good **den-ac control held unchanged** (15.3 -> 15.4/day, 117.2h, 75 ev).
  That control rules out system-wide drift, so the drop is adapter-specific; new
  office-ac is now indistinguishable from (slightly below) den-ac. Strength: the
  office-ac before/after drop alone is ~2 sigma; the convincing leg is the A/B vs
  the unchanged control. The user returned to office-ac as the primary office
  method post-swap (office-usb unused after the boundary), so the new adapter is
  well sampled. Corroborating (secondary): Haven up 13+ days since 2026-06-15
  17:32 with no crash through the whole new-adapter era + heavy office-ac use --
  longest recent crash-free stretch (crashes are multifactorial, so supportive
  not proof). **Old-adapter disposition decided:** the old office adapter (already
  labeled `spare-ac`, physically retired to roaming spare) is confirmed marginal
  -> keep it as a clearly-labeled low-load / emergency spare ONLY; do NOT use it
  for high-draw office video-over-NoMachine or to bulk-charge a low battery (the
  Jun 10 crash loads). No need to toss it. The "hold as control" caveat is now
  lifted. Full writeup: the "Adapter-swap verdict (2026-06-29)" section of
  `summary:haven-may22-double-crash.md`. _(added 2026-06-03, swapped in 2026-06-15,
  completed 2026-06-29)_

- ~~2026-06-29~~ — Backdate the `ac-mode` log to capture the full week of
  historical journal data (`ac-mode mark office-ac at 2026-05-15T00:00:00-0700`).
  **WON'T DO -- obsolete.** Its only purpose was enriching the office-ac baseline
  for the adapter investigation, which is now closed (verdict 2026-06-29: old
  adapter confirmed flaky). With routine ac-mode marking retired, there is nothing
  left to backdate for. _(added 2026-05-23 during May 22 double-crash mitigations,
  closed won't-do 2026-06-29 alongside the adapter-swap verdict)_

- ~~2026-06-18~~ — Remove the `show-desktop` duplicate-session instrumentation,
  now that the `wmctrl`-based fix has proven out. **DONE.** The fix landed
  2026-05-28 (`2708cf7`); its `dbg()` probe then logged 405 invocations over 3
  weeks with ZERO spurious `-> NO MATCH` (every miss genuinely had no session in
  the window list), confirming it. Removed the `dbg()` sub, its call sites, the
  `$LOG` const, the `$arg` helper, and the now-unused `pairmap` import from
  `bin/show-desktop` (the `wmctrl` detection + its rationale comment stay), and
  deleted `~/local/log/show-desktop.log` on Avalir (29137 lines) and Haven (16255
  lines). Done alongside the sibling `pidgin_restore` fix for the same BadWindow
  tree-walk race. _(added 2026-05-28 during show-desktop BadWindow-race diagnosis,
  completed 2026-06-18)_

- ~~2026-06-18~~ — Read out the Haven-mouse-off trackball test (set up 2026-06-17).
  **DONE; verdict INCONCLUSIVE.** `trackball-mon` confirmed alive the whole window
  (pid 164896, continuous since the 2026-06-11 deploy) and logged ZERO JUMP
  episodes in the ~27h after Haven's M570 went off ~2026-06-17 15:30 (readout at
  2026-06-18 18:38). The 02:50 reminder fired and was dismissed 04:53 (reminder log
  FIRE/closed pair) -- worked as designed. BUT the baseline is only ~1 episode per
  ~6 days (monitor caught nothing Jun 11->17 before the first cluster), so a 27h
  clean window is uninformative -- exactly what an unchanged setup would show.
  Couldn't confirm from Haven that the M570 was physically off (its Unifying
  pairing persists in the kernel whether on or off, and solaar isn't installed on
  Haven), but the user reports it's now 3-4 rooms away in the den. Outcome: test
  upgraded to permanent physical separation, bedtime reminder retired (obsolete),
  timeline confound recorded (M570 was in the office well before the ~6/10 onset),
  and a dated 2026-07-02 re-check added (see Outstanding); main trackball item's
  sub-item (b) updated. _(added 2026-06-17 during the bedtime-reminder setup,
  completed 2026-06-18 during the readout)_

- ~~2026-06-12~~ — Fix vivaldi-guard's NoMachine detection gap. **DONE** (user
  approved; applied to `bin/vivaldi-guard`, synced to both boxes). The original
  framing here was too strong and is corrected: the guard's block has NOT "never
  fired" -- it fires constantly via `nxplayer.bin` (the client), and the user
  confirmed it blocks in both directions in everyday use. Live process data
  (2026-06-12, both boxes mutually viewing) explained why: the guard keys off
  the CLIENT process, but in the user's usual bidirectional pairing BOTH boxes
  run a client, so it trips on each. The real gap is narrower: the crash-risk
  LOAD is on the SERVED box (running `nxnode.bin -H` + `nxcodec.bin`, capturing/
  encoding its framebuffer -- the part `--disable-gpu` can't touch), and the
  guard catches that only INCIDENTALLY (because the served box is usually also a
  client). In a ONE-directional session (A views B, B not viewing back), the
  served box B runs only `nxnode.bin -H` -- no client, no nxagent -- so the guard
  did NOT fire on it. That is exactly the 2026-06-10 Haven state (`nxnode -H 31`,
  zero nxplayer/nxagent) when vivaldi-media ran unguarded and the box crashed.
  Fix: added `nxnode\.bin -H` to the guard's `pgrep -f` alternation. Validated
  live on both boxes -- the ` -H` anchor matches an active served session but
  NOT the always-running bare `nxnode.bin` daemon worker (matching plain
  `nxnode` would block Vivaldi permanently). Comment block rewritten to document
  all three roles + the one-directional rationale. Note: the clause is
  host-agnostic (matches the existing "block in either direction" intent), so it
  will also block a Vivaldi launch on Avalir when Avalir is being served
  one-directionally -- harmless (Avalir has no crash risk) but a new block;
  gate the clause to Haven if that ever annoys. See
  `summary:haven-jun10-video-crash.md` "Why vivaldi-guard does not prevent this
  class". _(added 2026-06-10 during June 10 crash investigation, completed
  2026-06-12 during the doc-notes + TLP-cap session)_

- ~~2026-06-12~~ — Configure TLP to enforce the Haven GPU frequency cap across
  AC events. **DONE + VERIFIED (config side).** Uncommented and set the four
  MAX/BOOST lines in `/etc/tlp.d/juno-tlp.conf` to 400
  (`INTEL_GPU_MAX_FREQ_ON_AC`, `INTEL_GPU_BOOST_FREQ_ON_AC`,
  `INTEL_GPU_MAX_FREQ_ON_BAT`, `INTEL_GPU_BOOST_FREQ_ON_BAT`); the two MIN lines
  left at the commented `=0` default. Original backed up to
  `/etc/tlp.d/juno-tlp.conf.pre-gpucap.bak` first. Reloaded with `sudo tlp
  start`; `tlp-stat -g` now reports `gt_max_freq_mhz=400` /
  `gt_boost_freq_mhz=400` (hardware RP0 ceiling is 1500, so it is a real cap).
  This makes the 400 cap durable across mid-session AC events -- TLP re-applies
  GPU freq on every AC connect/disconnect -- instead of relying solely on
  termstart's one-time boot write, closing the gap behind the June 10 crash's
  gfreq=600/600-during-decode reading. Edited over `ssh` from Avalir;
  `/etc/tlp.d/` is host-local so this change lives only on Haven (not synced).
  **Remaining (user, physical only):** confirm with an actual unplug/replug that
  `gt_max_freq_mhz` stays 400 across the AC transition. _(added 2026-06-10
  during June 10 crash investigation, completed 2026-06-12 during the
  doc-notes + TLP-cap session)_

- ~~2026-06-10~~ — Quantify the marco-compositing-off win during video-over-
  NoMachine. **MEASURED** via a controlled 45s-off / 45s-on / back-off sweep on
  the same video (viv-mon as instrument; intel_gpu_top not installed). Result:
  compositing OFF = pkg 10.63W mean, GPU idle 221ms (~85%), GPU clock-ups
  (cur>300) 0%; compositing ON = pkg 10.56W, GPU idle 196ms (~75%), clock-ups
  15%; neither hit 600MHz. So compositing-off is a free but MODEST GPU-clock-up
  trim that does NOT move pkg power -- because pkg during video-over-NoMachine is
  CPU-dominated (software decode + NoMachine capture/encode), GPU 75-85% idle.
  Kept compositing OFF (free, no power cost). Ruled out `EnableEGLCapture 0`
  (would shift capture to the loaded CPU, raising pkg); a NoMachine frame-rate
  cap is the only knob that would cut pkg (spun out to an optional Outstanding
  item). Full detail in `summary:haven-jun10-video-crash.md` "Mitigations" #4.
  _(added + completed 2026-06-10 during June 10 crash investigation)_

- ~~2026-06-09~~ — Verify the GPU frequency cap is holding (applied 2026-06-04).
  **VERIFIED holding; kept at 400** (user reports no sluggishness, so NOT bumped
  to 700). Checked on Haven *directly* -- no ssh, since `hostname` confirmed I
  was already on the box (an earlier attempt this session wastefully `ssh`ed into
  Haven from Haven; that mistake drove the README "FIRST: confirm which host"
  and heredoc-quoting doc updates). `gt_max_freq_mhz` and `gt_boost_freq_mhz`
  both read 400, written by `local/bin/termstart` lines 30-31 (survive the rare
  crash-reboot). Rapid live sampling never showed either deviate. Boot time
  2026-06-04 19:12:49 = the post-Jun-4-crash boot, so the cap has been live ~5
  days with no crash (first endurance test, passed). **Gotcha recorded for
  future viv-mon readers (also added to `summary:haven-jun4-gpu-ramp-crash.md`):**
  viv-mon's `gfreq=cur/act` column shows values up to 600 in the log, which LOOKS
  like a cap breach but is NOT. `gt_cur_freq_mhz` (requested) is reported
  unclamped during RC6 idle, and `gt_act_freq_mhz` latches stale values across
  idle->wake boundaries. 99.75% of the act=600 readings (1991/1996 across both
  logs) coincide with the GPU confirmed idle (rc6 accumulating the full poll
  interval); the 5 "busy" exceptions all carry low power (pkg ~4W, nowhere near
  a real 600MHz draw) and one even shows cur=350 < act=600 (backwards). No
  act>400 reading is corroborated by a power spike. The cap reads 400/400
  rock-solid; the 600s are i915 RC6 sysfs readout artifacts, not real operation.
  _(added 2026-06-04 during June 4 crash mitigations, verified + completed
  2026-06-09)_

- ~~2026-06-08~~ — Verify the Timeshift rescheduling (applied 2026-06-04).
  **VERIFIED working.** `sudo timeshift --list` on June 8 (via `ssh haven bash
  -s` heredoc -- a bare `bash -lc '...2>&1...'` fails because the remote tcsh
  re-parses the redirect): daily landed at `2026-06-08_04-23-02 D`,
  `count_daily=1` holding (single D, no accumulation); zero midday-drift
  snapshots (the original bug) -- every recent create is at 04:23/04:43, none
  at a random hour. `/etc/cron.d/timeshift-local` present and unmodified by
  timeshift; `schedule_boot=false` confirmed in `timeshift.json`; the two
  leftover timeshift-owned cron files (`timeshift-daily` 07:00, `timeshift-hourly`
  hourly) are both `--check` only, so harmless no-ops now that our crons own
  creation. The predicted "borderline" W/M did appear, but the MECHANISM was
  not what the jun4 summary guessed (it said ~05:00 self-creates via the hourly
  grid): timeshift AUTO-PROMOTES the 04:23 `--create --tags D` to weekly (June
  6, last W 7d prior) or monthly (June 7, last M 31d prior) when that level is
  due -- confirmed via each snapshot's `info.json` `tags` field (single tag
  each, not multi-tag). Two residuals (boot-prune-with-schedule-off still
  unprovable; explicit W/M cron lines redundant with promotion) spun out to a
  new anytime item above; summary doc corrected. _(added 2026-06-04 during June
  4 crash investigation, verified + completed 2026-06-08)_

- ~~2026-06-08~~ — Report mdcat's space-before-italics bug upstream. RESOLVED
  AS MOOT: swsnr/mdcat is no longer maintained -- README top line says so and
  the repo was ARCHIVED (read-only) 2025-01-10, which is why it has zero open
  issues (archiving closed them all and blocks new ones). No mirror/successor
  named; takeover-by-email only. So there is nowhere to file. Our diagnosis was
  corroborated anyway: changelog + PR GH-255 ("Flush trailing space before
  starting link... prevents the link from extending to the left, starting over
  a whitespace") is the LINK sibling of our bug -- mdcat had a general
  swallow-leading-space-into-styled-span pattern, fixed it for links, never
  fixed the emphasis/italic equivalent we hit. Our `bin/mdless` perl filter is
  therefore the permanent fix (no upstream patch will ever come). Upside: 2.7.1
  (2024-12-14) is the final release forever, so the pinned version + sha256 in
  the cheops build script never needs a feature/security bump -- the pin is now
  permanent by nature, not just by caution. Long-term watch-item only: if a
  future glibc bump ever bit-rots the 2.7.1 gnu binary, we'd need a replacement
  viewer (glow still the obvious fallback). _(added 2026-06-04, completed
  2026-06-08 during upstream-issue search)_

- ~~2026-06-05~~ — Make bold "pop" more in kitty. Side-by-side comparison
  (Bold/ExtraBold/Black test windows): user picked **Black** (900) for bold
  cells. Wired up: `bold_font Inconsolata Black` in `conf/kitty/kitty.conf`
  (synced, covers both boxes); Black face installed in `~/.fonts` on Avalir +
  Haven; `/var/install/Inconsolata.zip` rebuilt with Regular+Bold+Black on
  both; `setup/home-dir.setup` addfont line updated. Bold face (700) kept for
  generic fontconfig bold matches by other apps; unused ExtraBold trial face
  removed. Takes effect in new kitty windows. _(added and completed 2026-06-05
  after font side-by-sides)_

- ~~2026-06-04~~ — Diagnose quin markdown-rendering degradation + fix invisible
  bold globally. Root causes (all empirically verified): (1) glow under plain
  `TERM=screen` drops to termenv's no-color profile (`TERM=screen-256color`
  restores full 256-color output); (2) GNU screen 4.9 translates SGR 3 italics
  → SGR 7 reverse video (pty-harness capture; screen has no italics attribute —
  fixed upstream in screen 5.0); (3) mdcat 2.7.1 emits the space *before* an
  emphasis span inside the italic codes (off-by-one; filterable in a wrapper);
  (4) bold was invisible in EVERY kitty window since 2023 — `~/.fonts/
  Inconsolata.otf` was a single Medium face (no bold face existed) and kitty
  0.21.2 can't synthesize bold; `bold_is_bright` only rescued basic-8-color
  text (the kitty.conf comment blaming "tmux rendering buffer" weight loss was
  misattributed — it was the font). Fix: Google Inconsolata v3 Regular+Bold
  installed on Avalir AND Haven; `/var/install/Inconsolata.zip` rebuilt on both
  (old zip preserved as `Inconsolata-2011.zip`, old Medium face moved to
  `/tmp/Inconsolata-2011-medium.otf` on each box); `setup/home-dir.setup`
  updated to match. _(added and completed 2026-06-04 during markdown-viewer
  selection session)_

- ~~2026-06-04~~ — Investigate what reverted the `ionice` cron edit at
  `/etc/cron.d/timeshift-hourly` on Haven at 2026-05-17 14:00 PDT. **Solved:
  timeshift itself.** The file's mtime is 14:00:02.092 -- two seconds into the
  14:00 hourly `--check` run, 12 min after the 13:48 edit. Timeshift rewrites
  the cron files it owns (`timeshift-hourly`, `timeshift-boot`) to match its
  settings whenever it runs; direct edits to those files can never stick.
  Conversely, `/etc/cron.d/timeshift-daily` (custom, not timeshift-owned) has
  survived untouched since Jan 2025 -- the safe pattern for our own scheduling.
  _(added 2026-05-23 during May 17 follow-up audit, completed 2026-06-04 during
  June 4 crash investigation)_

- ~~2026-06-03~~ — Re-run + analyze `ac-mode report` (was the 2026-06-01 item).
  Result: office-ac remains the highest-rate mode (0.766/hr, 18.4/day) vs a ~12-13/day
  floor common to all modes incl. USB-C (so the original "drop to 8-9/day" prediction
  was unsound -- floor-dominated). office-ac's ~5/day excess is real, consistent, and
  held up even after being moved out of the suspend-heavy overnight block -- but only
  ~1.5-1.8 sigma and an indirect proxy (transitions, not crashes). No strict-avoidance
  week needed; next step is the empirical adapter swap (new Outstanding item). Full
  writeup in `summary:haven-may22-double-crash.md`. _(added 2026-05-23, completed
  2026-06-03 during Vivaldi tab-stacking session)_

- ~~2026-06-03~~ — Dispose of the pre-7.9 Vivaldi profile snapshots. Instead of
  deleting (the original plan), **relocated** them into the synced backup share so
  they're preserved + redundant, matching the existing `config/<host>-<date>/vivaldi/`
  convention: Avalir's 4.1 GB → `/export/backup/snapshots/config/avalir-pre-7.9-20260526/vivaldi/`
  and Haven's own 4.0 GB orphan (was untracked) → `.../config/haven-pre-7.9-20260508/vivaldi/`.
  Sources under `~/.config/vivaldi.bak.pre-7.9` removed on both boxes; Syncthing
  replicates the backup-share copies across the mesh. _(added 2026-05-26 during
  Avalir Vivaldi 7.9 upgrade, completed 2026-06-03 during Vivaldi tab-stacking session)_

- ~~2026-05-25~~ — Remove stale `google-pixel-4a` node (<old-pixel-tailscale-ip>) from
  Tailscale admin console. Old phone was replaced 2026-05-25; new phone is
  `pixel-4a` at <pixel-tailscale-ip>. _(added 2026-05-25 during phone replacement
  session, completed 2026-05-25)_

- ~~2026-05-25~~ — Test the spare AC adapter at the office (originally framed
  as carrying the spare to the office for a side-by-side comparison). Resolved
  by realizing the existing labels already give a clean comparison: spare
  adapter lives permanently in the den (`den-ac` label, 0.46/hr) and main
  adapter lives permanently in the office (`office-ac` label, 0.67/hr). Spare
  is ~45% cleaner; combined with office-usb / office-both at the same ~0.49/hr
  baseline as den-ac, the office adapter+cable is the suspect path (not the
  barrel jack — that's shared by den-ac and would have elevated it too).
  Follow-up captured in the 2026-06-01 office-ac-avoidance review.
  _(added 2026-05-23 during May 22 double-crash mitigations, completed
  2026-05-25 during May 22–25 data analysis)_
