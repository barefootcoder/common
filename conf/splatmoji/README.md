# splatmoji supplemental data

This directory is symlinked by `makeln` to
`~/.local/share/splatmoji/data/custom`, which splatmoji merges into its picker
list alongside its own bundled database. Every `.tsv` file here shows up in the
picker; anything else (this README) is ignored.

The one exception is `splatmoji.config`, which `makeln` separately links to
`~/.config/splatmoji/splatmoji.config`. It raises `history_length` (the
"recently used" list pinned to the top of the picker) from the package default
of 5 to 25; any key it leaves out falls back to splatmoji's built-in default.

## Why it exists

splatmoji's bundled emoji database is frozen at **Emoji 12.0 (2019)**, and
upstream has stopped releasing, so nothing added since 2019 was reachable from
the picker. `extra.tsv` fills that gap with the 934 emoji that the current
standard has and the bundled database doesn't.

## The one trap worth knowing

`/usr/bin/splatmoji` globs its user data directory as `data/**/*.tsv` but sets
only `shopt -s nullglob`, never `globstar`. Without `globstar`, `**` behaves as
a plain `*`, so that pattern really means `data/*/*.tsv`.

**Consequence: a `.tsv` sitting directly in `~/.local/share/splatmoji/data/` is
silently ignored.** It has to be one directory down, which is exactly why
`makeln` links this whole directory in as `custom/` rather than linking the
individual files into `data/`.

## File format

Tab-separated, one emoji per line: the character, then comma-separated search
keywords. rofi matches against the whole line, so every keyword is searchable.

```
🥲	face, glad, grateful, happy, joy, pain, smiling face with tear, tear, touched
```

Feel free to hand-add entries (kaomoji, ASCII art, frequently-used strings) in
a separate `.tsv` here rather than editing `extra.tsv`, which is generated and
gets overwritten.

## Regenerating

`bin/splatmoji-extra-emoji` rebuilds `extra.tsv` from upstream sources (Unicode's
`emoji-test.txt` plus the CLDR annotation data). Worth re-running when Unicode
publishes a new emoji release:

```bash
splatmoji-extra-emoji --output ~/common/conf/splatmoji/extra.tsv
```

It excludes whatever splatmoji already bundles, because splatmoji concatenates
its data files without deduplicating and an emoji in both would appear twice in
the picker. Run it on a box with splatmoji installed so that comparison is
against the real bundled database.

## Known gap: font coverage

74 of the 934 entries reference glyphs that `fonts-noto-color-emoji` **2.038**
lacks, so they render as boxes: mostly Emoji 16.0/17.0 additions such as 🫆
fingerprint, 🪾 leafless tree, and 🫩 face with bags under eyes, plus the 60
skin-tone permutations of E17.0's "people wrestling". The codepoints themselves
are valid, so they may well render fine for whoever receives them.

This is a font gap, not a data problem, and it needs no change here: Ubuntu
jammy-updates carries **2.047**, and upgrading that package should light most of
them up. The entries were left in deliberately so a font upgrade fixes them with
no regeneration.
