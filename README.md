# Emoji Picker for Omarchy

A tabbed emoji, symbol and icon picker for the [Omarchy](https://omarchy.org)
shell, in the spirit of Windows' <kbd>Win</kbd>+<kbd>.</kbd>. It replaces
Omarchy's built-in emoji picker and looks like the rest of your shell: it
follows the current theme and language.

![Emoji tab](screenshots/emoji.png)

## Features

- **Four tabs:** Recent · Emoji · Symbols · Icons
  - **Emoji:** about 1,900 emojis in nine categories (smileys, people, nature,
    food, travel, activities, objects, symbols, flags), up to the latest
    version your Noto Color Emoji font can draw.
  - **Symbols:** typography (– — … „ “ « » § ©), letters with accents, math,
    arrows, currencies, Greek, shapes and marks, box drawing.
  - **Icons:** about 10,800 Nerd Font glyphs (Material Design, Font Awesome,
    Devicons, Codicons, Octicons, distro logos, weather, …).
- **Search in English and German:** type straight away. Every word has to
  match, in any order ("hand wave", "herz").
- **Skin tones:** a default tone for every emoji (the dots in the category
  bar), plus the six variants of a single emoji on right click or
  <kbd>Ctrl</kbd>+<kbd>T</kbd>.
- **Collect mode:** pick several characters into a collection bar, then output
  them all at once.
- **Clipboard mode:** copy to the clipboard instead of typing into the
  focused window.
- Both modes and the default skin tone are remembered.

| Collect mode, copying | Skin tones of one emoji |
| --- | --- |
| ![Collect mode](screenshots/collect.png) | ![Skin tone menu](screenshots/skin-tones.png) |

## Install

```bash
omarchy plugin add https://github.com/ElPlatero/omarchy-emoji-picker.git --enable
```

It takes the place of the built-in picker, so Omarchy's own shortcut
<kbd>Super</kbd>+<kbd>Ctrl</kbd>+<kbd>E</kbd> opens it. If the old picker
still shows up, restart the shell once: `omarchy restart shell`.

To open it with <kbd>Super</kbd>+<kbd>.</kbd> like on Windows, add this to
`~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + PERIOD", "Emojis", "omarchy-shell shell toggle omarchy.emojis")
```

### Requirements

- Omarchy 4.6 or newer (built and tested on 4.6.0)
- Noto Color Emoji and a Nerd Font as the menu font (both are Omarchy defaults)

## Keys

| Key | Action |
| --- | --- |
| typing | Search |
| <kbd>Tab</kbd> / <kbd>Shift</kbd>+<kbd>Tab</kbd> | Next / previous tab |
| <kbd>Ctrl</kbd>+<kbd>1</kbd> … <kbd>4</kbd> | Jump to a tab |
| <kbd>Ctrl</kbd>+<kbd>←</kbd> / <kbd>→</kbd> | Previous / next category |
| Arrow keys, <kbd>PgUp</kbd> / <kbd>PgDn</kbd> | Move in the grid |
| <kbd>Enter</kbd> | Insert (or add to the collection in collect mode) |
| <kbd>Ctrl</kbd>+<kbd>Enter</kbd> | Output the collection |
| <kbd>Backspace</kbd> (empty search) | Remove the last collected character |
| <kbd>Ctrl</kbd>+<kbd>S</kbd> | Collect mode on / off |
| <kbd>Ctrl</kbd>+<kbd>K</kbd> | Insert ↔ copy to clipboard |
| <kbd>Ctrl</kbd>+<kbd>T</kbd>, right click | Skin tones of the highlighted emoji |
| <kbd>Esc</kbd> | Clear the search, then the collection, then close |

The two buttons at the right of the search field switch the modes too, and
the status line shows which mode is active.

## Where things are kept

- Recent characters: `~/.local/state/omarchy/elplatero.emojis-recent.json`
- Modes and default skin tone: `~/.local/state/omarchy/elplatero.emojis-settings.json`

Copying puts the text on the clipboard like any other copy, so it also shows
up in Omarchy's clipboard history.

## Uninstall

```bash
omarchy plugin remove elplatero.emojis
```

Omarchy's built-in picker comes back.

## Translations

The interface ships in English and German (`i18n/en.json`, `i18n/de.json`);
other languages fall back to English. A new language is a new file named
after its Omarchy language code. Pull requests are welcome.

Search keywords come in English and German. `tools/build_data.py` reads them
from CLDR, so it can be extended to more languages.

## Updating the emoji data

`data.json` is generated. To rebuild it from the current Unicode, CLDR and
Nerd Fonts sources:

```bash
tools/update-data.sh
```

## License

MIT, see [LICENSE](LICENSE). The emoji and icon data come from Unicode/CLDR
and Nerd Fonts; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
