# YouTube Upload Automation: Summary for Follow‑On AI Session

## Overview
The goal of this project is to automate uploading audio tracks to YouTube by generating a static‑image video (MP4) and publishing it to a YouTube channel with metadata. The automation is script‑driven, runs on a Linux system (Avalir), and requires no GUI interaction once OAuth authentication is complete.

## Key Decisions and Outcomes

### 1. **Upload Tool Selected: `youtubeuploader`**
A third‑party CLI tool (`porjo/youtubeuploader`) was selected because:
- It supports YouTube Data API v3.
- It handles OAuth token creation and refresh automatically.
- It simplifies video uploads compared to implementing resumable uploads manually.
Alternatives (e.g., raw API via curl, Python `youtube-upload`) were rejected due to higher complexity or unwanted Python maintenance burden.

### 2. **Authentication Requirements**
YouTube authentication requires OAuth2.
Important decisions:
- A **Web Application OAuth Client** must be created in Google Cloud, *not* a Desktop Client.
- The required redirect URI is:

  ```
  http://localhost:8080/oauth2callback
  ```

- The YouTube Data API v3 must be explicitly enabled in the same Google Cloud project.
- After proper configuration, running `youtubeuploader` generates:
  - `request.token` — persisted OAuth token
  - Future uploads require no browser interaction.

**Token Expiry:** If the Google Cloud project is in "Testing" mode, tokens expire after 7 days. In "Production" mode, they last longer (~6 months of inactivity). When a token expires (`invalid_grant` error), delete `request.token` and re-run `youtubeuploader` to trigger a fresh browser-based OAuth flow:
```bash
mv ~/.g-api/request.token ~/.g-api/request.token.bak
youtubeuploader -secrets ~/.g-api/secret-upload-video.json \
    -cache ~/.g-api/request.token -filename /tmp/some-video.mp4
```
The browser auth flow ends with a blank page — this is normal; check that a new `request.token` was created.

### 3. **Directory Layout**
All OAuth material lives in:

```
~/.g-api/secret-upload-video.json
~/.g-api/request.token
```

This keeps secrets separate from scripts and ensures easy reuse across automation.

### 4. **Video Creation Process**
YouTube does **not** accept raw audio files.
A static-image video must be generated using `ffmpeg`:

```bash
ffmpeg -y -loglevel error -loop 1 -framerate 1 \
    -i cover.jpg \
    -i audio.mp3 \
    -vf "pad=ceil(iw/2)*2:ceil(ih/2)*2" \
    -c:v libx264 -tune stillimage \
    -c:a aac -b:a 192k \
    -shortest -pix_fmt yuv420p \
    output.mp4
```

Key details:
- `-loglevel error` suppresses the verbose build/codec output; only real errors shown.
- `-vf "pad=ceil(iw/2)*2:ceil(ih/2)*2"` pads odd-dimension images to even dimensions, which H.264 requires.
- Works with any audio format (mp3, wav, flac, ogg, etc.) and any image format (jpg, png, webp, etc.) that ffmpeg supports.

### 5. **Thumbnails**
Custom thumbnail upload requires channel phone verification and is a separate API permission. Since the video is a single static image, YouTube's auto-generated thumbnail is identical to the cover image anyway. The script does **not** attempt to set a custom thumbnail.

### 6. **Upload Script: `bin/youtube-upload`**
The finalized script lives in the repo at `bin/youtube-upload`. It:
- Takes 2-3 positional args: `<music-file> <image-file> [description]`
- Derives video title as "Artist - Song Title"
- Supports metadata via `=key=value::key=value` syntax (t=title, a=artist, f=album, y=year, c=copyright holder)
- Fills missing metadata from MP3 tags (via `ffprobe`) and filename pattern (`Artist - Title.ext`)
- Builds a description template with graceful degradation for missing fields
- Options: `-t TITLE`, `-T TAGS`, `-p PRIVACY`, `-P PLAYLIST`, `-n` (dry run), `-h` (help)
- Env var overrides: `YTU_SECRETS`, `YTU_TOKEN`
- Defaults to `unlisted` privacy
- Dry run (`-n`) shows full metadata before cleanup

### 7. **Completed Milestones**
- `youtubeuploader` installed and working.
- Correct OAuth client created and configured.
- Token successfully generated (and re-auth procedure documented).
- Real video uploaded successfully (unlisted).
- Finalized upload script with metadata extraction, template descriptions, and dry-run mode.

## Remaining Work
1. **Batch mode** — wrapper script or loop to process multiple tracks from a directory or manifest file.
2. **Playlist support** — the `-P` flag exists but hasn't been tested with a real playlist ID.
3. **Logging** — for auditability when doing batch uploads.
4. **Scheduling** — `youtubeuploader` supports `-publishAt` for scheduled publishing.
5. **Google Cloud project status**: moving from "Testing" to "Production" is BLOCKED by a Console defect (see the 2026-09-08 section below). While it stays in Testing, refresh tokens expire after 7 days, so every upload session needs a fresh browser auth.

This document captures all architectural and configuration decisions needed for further development.

## 2026-09-08: OAuth client nearly auto-deleted, and a headless re-auth recipe

Google mailed "[Action Advised] Manage your unused OAuth clients and protect
your information" (2026-08-05): project `youtube-uploader-483105` had an OAuth
client inactive 5+ months and slated for deletion in 30 days. Deleted clients
stay restorable for a further 30 days, and any *successful* sign-in or
refresh-token exchange resets the inactivity clock.

**What had actually broken:** the cached refresh token was already dead. The
last upload was 2026-02-22, and the app sits in **Testing**, where Google
expires refresh tokens after **7 days**, so the tool had been non-functional
since roughly 2026-03-01, months before the deletion notice ever arrived. The
error text tells you which failure you have:

- `invalid_grant`: the client is fine, the refresh token is dead.
- `invalid_client`: the client itself has been deleted.

**Publishing to Production is currently BLOCKED by a Google-side defect.** The
Branding page saves cleanly, but Audience still reports "Your app's OAuth
configuration is incomplete" and leaves **Publish app** grayed out. Reproduced
across two browsers on two machines, so it is server-side, not cache and not an
extension. The project was created 2026-01-02, during Google's migration of
"OAuth consent screen" into "Google Auth Platform", so a half-migrated brand
record is the leading suspect. The next step is a support ticket, not more
clicking. Until it is resolved, expect a browser re-auth at the start of every
upload session.

Trap on the Branding page: **SAVE stays grayed until the form is dirty.**
Editing a field and reverting it leaves the form pristine and SAVE disabled,
which reads exactly like a bug. Change something and leave it changed.

### Re-auth recipe (browser on a different box than the tool)

`youtubeuploader` has **no auth-only mode**: `-filename` is mandatory, so
re-auth has to ride along with a real upload. Use a throwaway:

```bash
ffmpeg -nostdin -y -loglevel error \
    -f lavfi -i color=c=navy:s=640x480:r=1 \
    -f lavfi -i anullsrc=r=44100:cl=stereo \
    -t 3 -c:v libx264 -tune stillimage -c:a aac -b:a 128k \
    -pix_fmt yuv420p -shortest /tmp/throwaway.mp4
```

`-nostdin` is load-bearing: ffmpeg otherwise **eats the `ssh host bash -s`
heredoc** that is feeding the script, and your remaining commands get silently
truncated mid-word (the symptom is a baffling `cho: command not found`).

Then:

1. Move the stale cache aside. The tool will NOT fall back to browser auth
   while `~/.g-api/request.token` still exists.
2. The tool auto-opens a browser via `xdg-open` and **never prints the URL**.
   Capture it by shimming `xdg-open` early on `PATH`:

   ```bash
   mkdir -p /tmp/oauth-capture
   printf '#!/bin/bash\necho "$1" > /tmp/oauth-url.txt\n' > /tmp/oauth-capture/xdg-open
   chmod +x /tmp/oauth-capture/xdg-open
   PATH=/tmp/oauth-capture:$PATH nohup youtubeuploader ... &
   ```

3. The redirect targets `http://localhost:8080/oauth2callback`, so the browser
   has to reach the *tool's* port 8080. Browser on Haven, tool on Avalir:

   ```bash
   ssh -f -N -L 8080:localhost:8080 avalir
   ```

   Tear it down by PID afterward. `pkill -f "ssh -f -N -L 8080..."` matches its
   own invoking command line and kills your shell instead.
4. Paste the captured URL into the browser. Expect the "Google hasn't verified
   this app" interstitial (Advanced, then "Go to ... (unsafe)"), which is
   unavoidable while the app is unpublished. A blank page means success.
5. Verify with a refresh-token exchange against `token_uri`: HTTP 200 means the
   new token is live, and the exchange doubles as another activity ping.

The captured URL embeds a `state` tied to that specific running instance, so
restarting the tool invalidates it. Re-capture rather than reusing.
