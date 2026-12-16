# Third-party notices

## Omarchy

This plugin started as a clone of Omarchy's built-in `omarchy.emojis` plugin
(`omarchy plugin clone omarchy.emojis`) and still follows its structure, and
it runs on Omarchy's shell components (`qs.Commons`, `qs.Ui`).

- Project: https://github.com/omacom/omarchy
- License: MIT

## Unicode emoji data and CLDR annotations

`data.json` is generated from:

- `emoji-test.txt` (emoji list, groups, skin tone variants):
  https://unicode.org/Public/emoji/latest/emoji-test.txt
- CLDR annotations and derived annotations, German and English (names and
  search keywords): https://github.com/unicode-org/cldr-json
- Character names from the Unicode Character Database, via Python's `unicodedata`

Copyright © 1991-2026 Unicode, Inc. Distributed under the Unicode License v3:
https://www.unicode.org/license.txt

## Nerd Fonts glyph names

Icon names and code points in `data.json` come from `glyphnames.json`:
https://github.com/ryanoasis/nerd-fonts

- License: MIT, Copyright (c) 2014 Ryan L McIntyre

The icons themselves are drawn by the Nerd Font installed on the system; no
font files are included here.

## Search keywords from Omarchy

Extra English emoji keywords are merged from Omarchy's
`shell/plugins/emojis/emojis.json` (MIT, see above).
