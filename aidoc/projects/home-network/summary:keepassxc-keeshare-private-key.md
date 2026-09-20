# KeePassXC left a plaintext private key in keepassxc.ini (Haven and Avalir)

**Status: RESOLVED on both machines, 2026-09-19.** Nothing was exposed: neither file
was ever inside a Syncthing share, and KeeShare was never used.

`~/.config/keepassxc/keepassxc.ini` carried a `[KeeShare]` `Own=` entry holding an
unencrypted 2048-bit RSA private key in PKCS#8 base64. And `<PublicKey><Key>` held
the identical blob to `<PrivateKey>` on both machines: the field labelled "public
key" *was* the private key, so handing anyone a KeeShare public key would have
handed them the private one.

## The Syncthing trap

The `path="~"` folder in `config.xml` is inside `<defaults>`, a template for
newly-created folders, not a folder. Scraping every `<folder>` element makes it look
like all of `$HOME` is shared.

## Removing it, if this recurs

**KeePassXC rewrites `keepassxc.ini` wholesale from its in-memory settings**, so
editing the file while it runs is clobbered on exit. Quit it first:

```
kill $(pgrep -x keepassxc)          # then wait for it to actually exit
perl -i.bak -ne 'print unless /^Own=/' ~/.config/keepassxc/keepassxc.ini
shred -u ~/.config/keepassxc/keepassxc.ini.bak
DISPLAY=:0 setsid nohup keepassxc >/dev/null 2>&1 &
```

The key did not regenerate on restart on either machine. The `keepassxc-proxy`
children belong to Chrome and reattach on their own: leave them.

## Why the file is not tracked

Never symlink it into the repo: the app can re-inject a key into a public repo at
any time. The few settings worth keeping are listed in `setup/xwin-prefs.setup`
instead.
