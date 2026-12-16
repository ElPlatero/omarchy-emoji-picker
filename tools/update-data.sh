#!/bin/bash
# Regenerates data.json from current upstream sources:
#   - Unicode emoji-test.txt (emoji list, groups, skin tone variants)
#   - CLDR annotations in German and English (search keywords, names)
#   - Nerd Fonts glyphnames.json (icon names)
# Emojis newer than what the installed Noto Color Emoji font draws are left out.
#
# Usage: tools/update-data.sh

set -euo pipefail

plugin_dir="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/dl"

cldr=https://raw.githubusercontent.com/unicode-org/cldr-json/main/cldr-json
curl -sSfL -o "$work/dl/emoji-test.txt" https://unicode.org/Public/emoji/latest/emoji-test.txt
for lang in de en; do
  curl -sSfL -o "$work/dl/ann-$lang.json" "$cldr/cldr-annotations-full/annotations/$lang/annotations.json"
  curl -sSfL -o "$work/dl/der-$lang.json" "$cldr/cldr-annotations-derived-full/annotationsDerived/$lang/annotations.json"
done
curl -sSfL -o "$work/dl/glyphnames.json" https://raw.githubusercontent.com/ryanoasis/nerd-fonts/master/glyphnames.json

font="$(fc-match -f '%{file}' 'Noto Color Emoji')"
fc-query -f '%{charset}\n' "$font" > "$work/charset.txt"

python3 -I "$plugin_dir/tools/build_data.py" \
  "$work/dl" \
  "${OMARCHY_PATH:-/usr/share/omarchy}/shell/plugins/emojis/emojis.json" \
  "$work/charset.txt" \
  "$plugin_dir/data.json"

echo "Wrote $plugin_dir/data.json"
