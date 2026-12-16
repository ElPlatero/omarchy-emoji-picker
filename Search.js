// Pure helpers for the tabbed picker: parsing, searching and the recent list.

function parseData(raw) {
  try {
    var data = JSON.parse(String(raw || ""))
    if (!data || typeof data !== "object") return null
    return {
      emoji: Array.isArray(data.emoji) ? data.emoji : [],
      symbols: Array.isArray(data.symbols) ? data.symbols : [],
      icons: Array.isArray(data.icons) ? data.icons : []
    }
  } catch (e) {
    return null
  }
}

function parseRecent(raw, max) {
  try {
    var data = JSON.parse(String(raw || ""))
    if (!Array.isArray(data)) return []
    var out = []
    for (var i = 0; i < data.length && out.length < max; i++) {
      var item = data[i]
      if (!item || typeof item.e !== "string" || item.e.length === 0 || item.e.length > 32) continue
      out.push({ e: item.e, n: String(item.n || "").slice(0, 200), d: String(item.d || "").slice(0, 200), k: String(item.k || "").slice(0, 2000) })
    }
    return out
  } catch (e) {
    return []
  }
}

function queryWords(query) {
  return String(query || "").trim().toLowerCase().split(/\s+/).filter(function(w) { return w.length > 0 })
}

function matches(item, words) {
  var hay = String(item.k || "") + " " + String(item.n || "").toLowerCase() + " " + String(item.d || "").toLowerCase() + " " + String(item.e || "")
  for (var i = 0; i < words.length; i++)
    if (hay.indexOf(words[i]) < 0) return false
  return true
}

// groups: [{items: [...]}, ...]; returns matching items in order, up to limit.
function search(groups, query, limit) {
  var words = queryWords(query)
  var out = []
  for (var g = 0; g < groups.length; g++) {
    var items = groups[g].items || []
    for (var i = 0; i < items.length; i++) {
      if (!words.length || matches(items[i], words)) {
        out.push(items[i])
        if (out.length >= limit) return out
      }
    }
  }
  return out
}

function pushRecent(recent, item, max) {
  var out = [{ e: item.e, n: item.n || "", d: item.d || "", k: item.k || "" }]
  for (var i = 0; i < recent.length && out.length < max; i++)
    if (recent[i].e !== item.e) out.push(recent[i])
  return out
}

if (typeof module !== "undefined") {
  module.exports = { parseData: parseData, parseRecent: parseRecent, queryWords: queryWords, search: search, pushRecent: pushRecent }
}
