# Keyboard-driven mouse clicks (`<Mod4>z` and friends)

Haven's touchpad left button started failing intermittently, so mouse clicks
are also bound to the keyboard. If the user mentions `<Meta>z`, `Meta+z`, or
"the click shortcut", this is what they mean.

## The bindings

Defined in `setup/dconf-load-custom` (custom20-25), all invoking
`bin/safe-click` through `bin/launch-perl`:

| Binding | Action |
|---|---|
| `<Mod4>z` | left click |
| `<Shift><Mod4>z` | shift+left click |
| `<Control><Mod4>z` | ctrl+left click |
| `<Mod4>x` | double click |
| `<Shift><Mod4>x` | triple click |
| `<Mod4>KP_Enter` | middle click |

`launch-perl` is mandatory here: MATE's settings-daemon doesn't inherit
perlbrew's `$PATH`, so a bare shebang gets system Perl, which lacks
`X11::Protocol::Ext::XTEST`.

`bin/safe-click` synthesizes the click via XTEST; its header comment explains
why `xdotool click --clearmodifiers` isn't good enough.

## Gotcha: Vivaldi's menu eats the shortcut

**Symptom:** on some Vivaldi profiles, tapping Meta pops the main menu, which
interferes with the click shortcut. Never happens in Chromium, which has no
bare-Alt menu activation at all.

**Cause, two layers deep:**

1. `setup/dconf-load-custom` set the XKB option `altwin:left_meta_win` (since
   dropped, see below), which made the **left Win key emit `Meta_L`, not
   `Super_L`** (keycode 133; right Win stayed `Super_R` at 134). Verified via
   `xmodmap -pke`.
2. Vivaldi's `vivaldi.keyboard.shortcuts.alt_opens_menu` pref (**default
   `true`**, described in `/opt/vivaldi/resources/vivaldi/prefs_definitions.json`
   as "Pressing Alt opens the main menu") fires on that key. Chromium appears to
   fold `XK_Meta_L` into the same virtual key as `XK_Alt_L`—inferred, not
   verified against Chromium source, but it's the only mechanism consistent with
   an Alt-named pref firing on Meta. Confirmed 2026-08-19 that the keysym is the
   trigger: tapping the **right** Win key (`Super_R`) does not pop the menu,
   while left Win does.

**Per-profile fix:** Vivaldi Settings -> Keyboard -> uncheck **"Alt Key for Main
Menu"**. Do it in the GUI, not by editing `Preferences`—Vivaldi rewrites that
file on exit. As of 2026-08-19 the pref was already `0` on Avalir's `vivaldi`
and Haven's `vivaldi` / `vivaldi.save`, and unset (so default-on, menu fires) on
Haven's `vivaldi-media` and `vivaldi.orig`.

**Global fix (APPLIED 2026-08-19):** `altwin:left_meta_win` dropped from
`setup/dconf-load-custom`, so left Win emits `Super_L` and every Vivaldi profile
is fixed at once, present and future. Takes effect per-box on the next
`makeln`/`resrc`; verify with `xmodmap -pke | grep -E '^keycode +133 '`. Nothing
depended on the `Meta_L` keysym: every binding uses `<Mod4>` (satisfied by any
Mod4 keysym) and `safe-click` works by modifier *slot*. The option predates the
repo with no recorded rationale, and `setup/xwin-ui.setup` now carries a "do NOT
re-add" note, since it used to instruct exactly that.

dconf is synced between Avalir (desktop, both Win keys) and Haven (laptop, no
right Win), and the drop hits both identically: XKB maps come from the *layout*,
not the hardware, so Haven's live `xmodmap` output is byte-identical to Avalir's,
`keycode 134 = Super_R` included. Side effect: `<LALT>` reverts to `[Alt_L,
Meta_L]` and virtual keycode 205 moves from Mod4 back to Mod1—both inert, since
nothing consumes the `Meta_L` keysym and 205 has no physical key.

**These settings live in `setup/dconf-load-custom`, NOT the GUI.** That script
runs from `makeln` on every invocation, and `makeln` runs from `rc/tcshrc` on
every interactive tcsh, so a Control Center tweak silently reverts. And the line
must become `options=['Compose key\tcompose:caps']`—deleting it outright leaves
the stale value in dconf, because `dconf load` only writes keys it sees.

Red herring: `vivaldi.windows.linux_alt_controls` is also `0` in the same
profiles, but its default is already `false`, so it changes nothing. Don't
chase it.

## Gotcha 2: dropping `altwin:left_meta_win` re-exposes the mintMenu hotkey

The Vivaldi fix above restored left Win to emitting `Super_L`. But the `Menu`
panel applet (package `mintmenu`, `/usr/lib/linuxmint/mintMenu/mintMenu.py`)
independently grabs a **standalone tap of `Super_L`** as its own hotkey to pop
the main Mint menu, so fixing Vivaldi's menu made the Mint menu start popping
on bare Meta instead. Marco is not involved: `panel-main-menu` stays
`<Mod4>Escape` throughout and is not the mechanism.

The setting is schema `com.linuxmint.mintmenu`, key `hot-key`, default
`'Super_L'`; `mintMenu.py` skips the grab entirely when the string is empty.

**Fix (APPLIED 2026-09-08):** `hot-key=''` now loads from
`setup/dconf-load-custom`, in the common flow, so it covers desktops and
laptops alike. Setting it by hand instead does not survive the next `makeln`:
`gsettings set com.linuxmint.mintmenu hot-key ''`, or right-click the Menu
applet -> Preferences -> General -> "Keyboard shortcut", which clears on
Backspace.

**No restart needed:** `mintMenu.py` connects `changed::hot-key` to
`keybinder.rebind()`, and `rebind("")` ungrabs and stores an empty keytext
(`keybinding.py`), so a live applet drops the grab as the key changes. When
driving this over `ssh`, export
`DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus` first, or the write
lands in the dconf file without the graphical session's applet hearing about
it.

Reverting means writing `'Super_L'` back, not deleting the line: per the
warning above, `dconf load` only writes keys it sees, so a deleted line strands
`''`.

**User-tested 2026-09-08: Avalir never fired again; Haven fired once more, then
never again.** Don't chase the one-shot. Likely (consistent with the code, not
verified) a grab stranded on the other window: grabs are per-window, `ungrab()`
only targets the current `self.window`, and `set_focus_window()` swaps that
between the root and menu windows on every show/hide, so a leftover grab
survives to fire once and the resulting show/hide clears it. It cannot return
across a fresh login regardless, since the grab is only ever established from
`hot-key`.
