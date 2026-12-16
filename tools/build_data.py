#!/usr/bin/env python3
"""Builds data.json for the elplatero.emojis plugin.

Usage: build_data.py <download-dir> <omarchy-emojis.json> <noto-charset.txt> <out.json>
"""
import json
import re
import sys
import unicodedata

dl, omarchy_json, charset_txt, out_path = sys.argv[1:5]

# --- Font coverage --------------------------------------------------------
covered = set()
for part in open(charset_txt).read().split():
    if "-" in part:
        a, b = part.split("-")
        covered.update(range(int(a, 16), int(b, 16) + 1))
    else:
        covered.add(int(part, 16))

# --- CLDR annotations -----------------------------------------------------
def load_ann(lang):
    out = {}
    for name in ("ann", "der"):
        data = json.load(open(f"{dl}/{name}-{lang}.json"))
        key = "annotations" if name == "ann" else "annotationsDerived"
        for ch, v in data[key]["annotations"].items():
            words = list(v.get("tts", [])) + list(v.get("default", []))
            out.setdefault(ch, [])
            out[ch].extend(words)
    return out

ann = {"de": load_ann("de"), "en": load_ann("en")}

def strip_vs(s):
    return s.replace("️", "").replace("︎", "")

def cldr_words(ch):
    words = []
    for lang in ("de", "en"):
        for cand in (ch, strip_vs(ch)):
            if cand in ann[lang]:
                words.extend(ann[lang][cand])
                break
    return words

def display_name(ch, fallback, lang):
    for cand in (ch, strip_vs(ch)):
        words = ann[lang].get(cand)
        if words:
            return words[0]
    return fallback.lower()


def names(ch, fallback):
    """English name as "n"; the German one as "d" when it differs."""
    en = display_name(ch, fallback, "en")
    de = display_name(ch, fallback, "de")
    return {"n": en, "d": de} if de != en else {"n": en}

ACCENTS_DE = {"diaeresis": "umlaut", "acute": "akut", "grave": "gravis", "cedilla": "cedille",
              "caron": "hatschek", "ring": "kringel", "tilde": "tilde", "circumflex": "zirkumflex",
              "stroke": "durchgestrichen", "sharp s": "eszett scharfes s"}

omarchy_kw = {}
for item in json.load(open(omarchy_json)):
    omarchy_kw[strip_vs(item["e"])] = item.get("k", "")

def keywords(*parts):
    seen, out = set(), []
    flat = []
    for part in parts:
        flat.extend(part if isinstance(part, list) else [part])
    for part in flat:
        for w in re.split(r"[\s|,]+", str(part).lower()):
            w = w.strip(":_")
            if w and w not in seen:
                seen.add(w)
                out.append(w)
    return " ".join(out)

# --- Emojis ---------------------------------------------------------------
GROUP_IDS = {
    "Smileys & Emotion": "smileys",
    "People & Body": "people",
    "Animals & Nature": "nature",
    "Food & Drink": "food",
    "Travel & Places": "travel",
    "Activities": "activities",
    "Objects": "objects",
    "Symbols": "symbols",
    "Flags": "flags",
}
GROUP_ICONS = {
    "smileys": "😀", "people": "👋", "nature": "🐻", "food": "🍔", "travel": "🚗",
    "activities": "⚽", "objects": "💡", "symbols": "❤️", "flags": "🏁",
}
SKIN = set(range(0x1F3FB, 0x1F400))

entries = []  # (group, chars, version, name)
tone_variants = {}  # base codepoints without FE0F -> {tone index 0-4: (chars, version)}
group = None
line_re = re.compile(r"^([0-9A-F ]+?)\s*;\s*fully-qualified\s*#\s*(\S+)\s+E(\d+\.\d+)\s+(.*)$")
for line in open(f"{dl}/emoji-test.txt", encoding="utf-8"):
    if line.startswith("# group:"):
        group = GROUP_IDS.get(line.split(":", 1)[1].strip())
        continue
    m = line_re.match(line.strip())
    if not m or not group:
        continue
    cps = [int(c, 16) for c in m.group(1).split()]
    tones = {c for c in cps if c in SKIN}
    if tones:
        # Uniform-tone variants only (both people in a couple share the tone).
        if len(tones) == 1 and float(m.group(3)) > 0:
            key = tuple(c for c in cps if c not in SKIN and c != 0xFE0F)
            tone_variants.setdefault(key, {})[tones.pop() - 0x1F3FB] = (
                "".join(chr(c) for c in cps), float(m.group(3)))
        continue
    entries.append((group, "".join(chr(c) for c in cps), float(m.group(3)), m.group(4), cps))

# Highest emoji version whose single-codepoint emojis the font fully draws.
by_version = {}
for _, _, ver, _, cps in entries:
    base = [c for c in cps if c not in (0xFE0F, 0x200D)]
    if len(base) == 1:
        by_version.setdefault(ver, []).append(base[0] in covered)
max_version = 0.0
for ver in sorted(by_version):
    hits = by_version[ver]
    if sum(hits) / len(hits) >= 0.99:
        max_version = ver
    else:
        break
print(f"emoji: font covers up to E{max_version}", file=sys.stderr)

emoji_groups = {gid: [] for gid in GROUP_IDS.values()}
for gid, ch, ver, name, cps in entries:
    if ver > max_version:
        continue
    k = keywords(name, cldr_words(ch), omarchy_kw.get(strip_vs(ch), ""))
    item = {"e": ch, **names(ch, name), "k": k}
    variants = tone_variants.get(tuple(c for c in cps if c != 0xFE0F), {})
    if len(variants) == 5 and all(v[1] <= max_version for v in variants.values()):
        item["t"] = [variants[i][0] for i in range(5)]
    emoji_groups[gid].append(item)

emoji = [{"id": gid, "icon": GROUP_ICONS[gid], "items": items} for gid, items in emoji_groups.items()]
print("emoji with skin tones:", sum(1 for g in emoji for i in g["items"] if "t" in i), file=sys.stderr)

# --- Special characters ---------------------------------------------------
def rng(a, b):
    return list(range(a, b + 1))

SYMBOLS = [
    ("typography", "„", [ord(c) for c in "–—‑…„“”‚‘’«»‹›·•‣°§¶†‡′″‴©®™℗№℠¡¿‽⁂※¦‖¨´`ˆ˜¸¯ªº‐‒―⁄⁊℮"]),
    ("letters", "ä", rng(0xC0, 0xFF) + rng(0x100, 0x17F) + [0x1E9E, 0x259, 0x1E9B]),
    ("math", "±", [ord(c) for c in "±×÷−∓≠≈≡≤≥≪≫∞√∛∜∑∏∫∬∮∂∆∇∈∉∋⊂⊃⊆⊇∪∩∧∨¬⊕⊗⊥∥∠∡∝∀∃∄∅∖∘∙∴∵≅≃∼⌀ℕℤℚℝℂℵ‰‱"]
        + rng(0x2070, 0x209C) + rng(0x00BC, 0x00BE) + rng(0x2150, 0x215E) + [0xB9, 0xB2, 0xB3]),
    ("arrows", "→", rng(0x2190, 0x21FF) + rng(0x27F0, 0x27FF) + rng(0x2900, 0x2935)),
    ("currency", "€", [ord(c) for c in "$¢£¤¥"] + rng(0x20A0, 0x20C0)),
    ("greek", "α", rng(0x391, 0x3A9) + rng(0x3B1, 0x3C9) + [0x3D1, 0x3D5, 0x3D6, 0x3F5]),
    ("shapes", "★", rng(0x25A0, 0x25FF) + [ord(c) for c in "★☆✦✧✩✪✫✬✭✮✯✰❖✓✔✗✘☐☑☒♠♡♢♣♤♥♦♧♩♪♫♬♭♮♯☀☁☂☃☄☎☏☚☛☜☝☞☟☠☢☣☮☯☹☺☻☼☽☾♀♂⚐⚑⚠⚡⌘⌥⇧⌫⌦⏎⌨⏻⏼⏽"]),
    ("box", "┼", rng(0x2500, 0x259F)),
]

def symbol_item(cp):
    ch = chr(cp)
    try:
        name = unicodedata.name(ch)
    except ValueError:
        return None
    if unicodedata.category(ch) in ("Cc", "Cf", "Zs", "Mn", "Cn"):
        return None
    words = [name, cldr_words(ch)]
    if unicodedata.category(ch).startswith("L"):
        words.append(ch.lower())
        words.extend(de for en, de in ACCENTS_DE.items() if en in name.lower())
    return {"e": ch, **names(ch, name), "k": keywords(*words)}

symbols = []
for sid, icon, cps in SYMBOLS:
    seen, items = set(), []
    for cp in cps:
        if cp in seen:
            continue
        seen.add(cp)
        item = symbol_item(cp)
        if item:
            items.append(item)
    symbols.append({"id": sid, "icon": icon, "items": items})

# --- Nerd Font icons ------------------------------------------------------
ICON_SETS = [
    ("md", "md", "\U000F0219"),      # Material Design
    ("fa", "fa", ""),          # Font Awesome
    ("dev", "dev", ""),        # Devicons
    ("cod", "cod", ""),        # Codicons
    ("oct", "oct", ""),        # Octicons
    ("linux", "linux", ""),    # Distro logos
    ("weather", "weather", ""),
    ("misc", ("seti", "custom", "pom", "ple", "pl", "iec", "indent", "extra"), ""),
]
glyphs = json.load(open(f"{dl}/glyphnames.json"))
icon_items = {sid: [] for sid, _, _ in ICON_SETS}
for key, v in glyphs.items():
    if key == "METADATA" or not isinstance(v, dict) or "char" not in v:
        continue
    prefix, _, rest = key.partition("-")
    for sid, prefixes, _ in ICON_SETS:
        if prefix == prefixes or (isinstance(prefixes, tuple) and prefix in prefixes):
            icon_items[sid].append({"e": v["char"], "n": key, "k": keywords(rest.replace("_", " "), prefix)})
            break
for items in icon_items.values():
    items.sort(key=lambda i: i["k"])
icons = [{"id": sid, "icon": icon, "items": icon_items[sid]} for sid, _, icon in ICON_SETS]

out = {"emoji": emoji, "symbols": symbols, "icons": icons}
json.dump(out, open(out_path, "w"), ensure_ascii=False, separators=(",", ":"))
for tab, groups in out.items():
    print(tab, {g["id"]: len(g["items"]) for g in groups}, file=sys.stderr)
