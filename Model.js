// Pure helpers for the control center. QML owns the widgets; this file owns
// parsing, focus movement, and the bar-layout plan so they can be tested
// without the shell. Text from players, files, and caches is untrusted.

var SECTIONS = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]

function clip(value, max) {
  var text = String(value === undefined || value === null ? "" : value)
  text = text.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").replace(/^\s+|\s+$/g, "")
  var limit = Math.max(1, Math.floor(Number(max) || 48))
  if (text.length <= limit) return text
  return text.slice(0, limit - 1) + "…"
}

// WidgetButton tooltips land in the shell's shared text item, which detects
// rich text on its own. Escape before anything dynamic is handed over.
function escapeMarkup(value) {
  return String(value === undefined || value === null ? "" : value)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;")
}

function presentationMode(value) {
  return value === "island" ? "island" : "corner"
}

function hotCornerOn(value) {
  return value === true || value === 1 || value === "on" || value === "true" || value === "yes"
}

var MODULES = [
  { id: "wifi", span: "tile" },
  { id: "bluetooth", span: "tile" },
  { id: "battery", span: "tile" },
  { id: "audio", span: "tile" },
  { id: "dnd", span: "tile" },
  { id: "theme", span: "tile" },
  { id: "wallpaper", span: "tile" },
  { id: "awake", span: "tile" },
  { id: "night", span: "tile" },
  { id: "brightness", span: "block" },
  { id: "sound", span: "block" },
  { id: "media", span: "block" },
  { id: "calendar", span: "block" },
  { id: "stats", span: "block" },
  { id: "capture", span: "block" },
  { id: "agents", span: "block" }
]

function moduleKind(id) {
  for (var i = 0; i < MODULES.length; i++) if (MODULES[i].id === id) return MODULES[i].span
  return ""
}

function defaultModules() {
  var ids = []
  for (var i = 0; i < MODULES.length; i++) ids.push(MODULES[i].id)
  return ids.join(",")
}

function shownIds(value) {
  if (value === undefined || value === null) return defaultModules().split(",")
  var known = {}
  for (var i = 0; i < MODULES.length; i++) known[MODULES[i].id] = true
  var parts = String(value).split(/[,|]/)
  var out = []
  var seen = {}
  for (var j = 0; j < parts.length; j++) {
    var id = parts[j].replace(/^\s+|\s+$/g, "")
    if (!known[id] || seen[id]) continue
    seen[id] = true
    out.push(id)
  }
  return out
}

function modulesValue(value) {
  if (value !== undefined && value !== null && String(value).indexOf("|") >= 0)
    return serializePages(readPages(value))
  return shownIds(value).join(",")
}

function layoutMode(value) {
  return value === "stack" ? "stack" : "grid"
}

function layoutRows(value, layout) {
  var ids = shownIds(value)
  var columns = layoutMode(layout) === "stack" ? 1 : 2
  var rows = []
  var pack = []
  function flush() {
    if (!pack.length) return
    rows.push({ kind: "tiles", ids: pack.slice() })
    pack = []
  }
  for (var i = 0; i < ids.length; i++) {
    if (moduleKind(ids[i]) === "tile") {
      pack.push(ids[i])
      if (pack.length === columns) flush()
    } else {
      flush()
      rows.push({ kind: "block", id: ids[i] })
    }
  }
  flush()
  return rows
}

function homeTargets(value, layout) {
  var rows = layoutRows(value, layout)
  var targets = []
  var rowIndex = 0
  for (var i = 0; i < rows.length; i++) {
    var row = rows[i]
    if (row.kind === "tiles") {
      for (var c = 0; c < row.ids.length; c++) targets.push({ id: row.ids[c], row: rowIndex, col: c })
      rowIndex++
      continue
    }
    var id = row.id
    if (id === "brightness") targets.push({ id: "brightness", row: rowIndex, col: 0 })
    else if (id === "sound") targets.push({ id: "volume", row: rowIndex, col: 0 })
    else if (id === "media") {
      targets.push({ id: "previous", row: rowIndex, col: 0 })
      targets.push({ id: "play", row: rowIndex, col: 1 })
      targets.push({ id: "next", row: rowIndex, col: 2 })
    } else if (id === "calendar") {
      targets.push({ id: "monthBack", row: rowIndex, col: 0 })
      targets.push({ id: "monthForward", row: rowIndex, col: 1 })
    } else if (id === "capture") {
      targets.push({ id: "region", row: rowIndex, col: 0 })
      targets.push({ id: "window", row: rowIndex, col: 1 })
      targets.push({ id: "full", row: rowIndex, col: 2 })
    } else if (id === "agents") targets.push({ id: "agents", row: rowIndex, col: 0 })
    else continue
    rowIndex++
  }
  targets.push({ id: "settings", row: rowIndex, col: 0 })
  return targets
}

function moduleEditor(value) {
  var shown = shownIds(value)
  var on = {}
  var rows = []
  var i
  for (i = 0; i < shown.length; i++) {
    on[shown[i]] = true
    rows.push({ id: shown[i], shown: true })
  }
  for (i = 0; i < MODULES.length; i++) {
    if (!on[MODULES[i].id]) rows.push({ id: MODULES[i].id, shown: false })
  }
  return rows
}

function toggleModule(value, id) {
  if (!moduleKind(id)) return modulesValue(value)
  var shown = shownIds(value)
  var index = shown.indexOf(id)
  if (index >= 0) shown.splice(index, 1)
  else shown.push(id)
  return shown.join(",")
}

function moveModule(value, id, delta) {
  var shown = shownIds(value)
  var index = shown.indexOf(id)
  var next = index + (delta < 0 ? -1 : 1)
  if (index < 0 || next < 0 || next >= shown.length) return shown.join(",")
  var swap = shown[index]
  shown[index] = shown[next]
  shown[next] = swap
  return shown.join(",")
}

// `toIndex` is the index the control should land on. A hidden id is inserted.
function placeModule(value, id, toIndex) {
  if (!moduleKind(id)) return modulesValue(value)
  var shown = shownIds(value)
  var from = shown.indexOf(id)
  var to = Math.floor(Number(toIndex))
  if (!isFinite(to)) to = shown.length
  if (from >= 0) shown.splice(from, 1)
  if (to < 0) to = 0
  if (to > shown.length) to = shown.length
  shown.splice(to, 0, id)
  return shown.join(",")
}

function removeModule(value, id) {
  if (!moduleKind(id)) return modulesValue(value)
  var shown = shownIds(value)
  var index = shown.indexOf(id)
  if (index >= 0) shown.splice(index, 1)
  return shown.join(",")
}

function textSize(value) {
  return value === "small" || value === "large" ? value : "medium"
}

function boxSize(value) {
  return value === "small" || value === "large" ? value : "medium"
}

// 100 is the clear panel the desktop shows through. 0 is solid.
// Older settings stored the words clear, regular, and solid.
// A missing value starts solid.
function transparency(value) {
  if (value === "clear") return 100
  if (value === "solid") return 0
  if (value === "regular") return 35
  return clampLevel(value, 0)
}

function blur(value) {
  return clampLevel(value, 0)
}

function clampLevel(value, fallback) {
  var n = Number(value)
  if (!isFinite(n)) return fallback
  n = Math.round(n)
  if (n < 0) return 0
  if (n > 100) return 100
  return n
}

function levelFromFraction(fraction) {
  var n = Number(fraction)
  if (!isFinite(n)) return 0
  if (n < 0) n = 0
  if (n > 1) n = 1
  return Math.round(n * 100)
}

function textScale(value) {
  var size = textSize(value)
  if (size === "small") return 0.85
  if (size === "large") return 1.18
  return 1
}

function boxScale(value) {
  var size = boxSize(value)
  if (size === "small") return 0.86
  if (size === "large") return 1.16
  return 1
}

// Plates behind buttons, sliders, and cards. The transparency slider does not
// change this. It changes only the panel fill behind them.
function washAlpha(value) {
  void value
  return 0.28
}

// Clear (100) drops the card fill so a black theme does not paint over the
// desktop. Solid (0) keeps the theme color opaque. blurAmount is unused: the
// fill does not darken when blur leaves 0. The frost is a separate layer.
function panelColor(mode, red, green, blue, blurAmount) {
  function channel(value) {
    var n = Number(value)
    if (!isFinite(n)) return 0
    if (n < 0) return 0
    if (n > 1) return 1
    return n
  }
  void blurAmount
  var alpha = (100 - transparency(mode)) / 100
  return { r: channel(red), g: channel(green), b: channel(blue), a: alpha }
}

// Strength of the frost. The first slider step is a light veil, then it
// steepens. This is a value curve, not a motion ease-in.
function blurGain(level) {
  var n = blur(level)
  if (n <= 0) return 0
  var t = n / 100
  return 0.12 + 0.88 * Math.pow(t, 1.5)
}

function frostOpacity(level) {
  return blurGain(level)
}

function frostBlurMax(level) {
  var n = blur(level)
  if (n <= 0) return 0
  var t = n / 100
  return Math.max(2, Math.round(3 + 48 * Math.pow(t, 1.5)))
}

// Fixed script. The enabled flag is the only change, and it is never a setting string.
function blurRuleScript(enabled) {
  var flag = enabled === true ? "true" : "false"
  return "if pholt_cc_blur == nil then pholt_cc_blur = hl.layer_rule({ name = \"pholt-cc-blur\", match = { namespace = \"^omarchy-keyboard-panel$\" }, blur = true, ignore_alpha = 0, xray = false }) end; pholt_cc_blur:set_enabled(" + flag + "); return tostring(pholt_cc_blur:is_enabled())"
}

function safeDir(text) {
  var value = String(text || "")
  if (value.length < 2 || value.length > 4096) return false
  if (value.charAt(0) !== "/") return false
  if (/[\u0000-\u001f\u007f]/.test(value)) return false
  var parts = value.split("/")
  for (var i = 0; i < parts.length; i++) {
    if (parts[i] === ".." || parts[i] === ".") return false
  }
  return true
}

function backgroundLink(stateHome) {
  if (!safeDir(stateHome)) return ""
  return String(stateHome) + "/omarchy/current/background"
}

function safeFrostPath(path, home) {
  var text = String(path || "")
  var root = String(home || "")
  if (!safeDir(text) || text.length > 512) return false
  if (!safeDir(root)) return false
  if (text.indexOf(root + "/") !== 0) return false
  return /\.(png|jpe?g|webp)$/i.test(text)
}

function fileUrl(path, home) {
  if (!safeFrostPath(path, home)) return ""
  var text = String(path)
  var encoded = ""
  for (var i = 0; i < text.length; i++) {
    var c = text.charAt(i)
    var ok = (c >= "A" && c <= "Z") || (c >= "a" && c <= "z") || (c >= "0" && c <= "9")
      || c === "/" || c === "." || c === "_" || c === "-" || c === "~"
    encoded += ok ? c : encodeURIComponent(c)
  }
  return "file://" + encoded
}

// Design units matching the panel's Style.space sizes, plus the gap between rows.
var PAGE_GAP = 8
var PAGE_BUDGET = 560

function rowUnits(row) {
  if (!row) return 0
  if (row.kind === "tiles") return 76
  if (row.id === "brightness" || row.id === "sound") return 48
  if (row.id === "media") return 88
  if (row.id === "calendar") return 230
  if (row.id === "stats") return 120
  if (row.id === "capture") return 44
  if (row.id === "agents") return 180
  return 76
}

function packPages(rows, budget) {
  var limit = Number(budget)
  if (!isFinite(limit) || limit < 76) limit = PAGE_BUDGET
  var pages = []
  var current = []
  var used = 0
  var list = rows || []
  for (var i = 0; i < list.length; i++) {
    var row = list[i]
    var height = rowUnits(row)
    var gap = current.length ? PAGE_GAP : 0
    if (current.length && used + gap + height > limit) {
      pages.push(current)
      current = [row]
      used = height
    } else {
      current.push(row)
      used += gap + height
    }
  }
  if (current.length) pages.push(current)
  if (!pages.length) pages.push([])
  return pages
}

// A modules string with "|" keeps the user's pages. Without one, pages are
// packed to the screen budget.
function readPages(value) {
  var known = {}
  for (var i = 0; i < MODULES.length; i++) known[MODULES[i].id] = true
  var chunks = String(value || "").split("|")
  var pages = []
  var seen = {}
  for (var c = 0; c < chunks.length; c++) {
    var ids = []
    var parts = chunks[c].split(",")
    for (var j = 0; j < parts.length; j++) {
      var id = parts[j].replace(/^\s+|\s+$/g, "")
      if (!known[id] || seen[id]) continue
      seen[id] = true
      ids.push(id)
    }
    if (ids.length) pages.push(ids)
  }
  if (!pages.length) pages.push([])
  return pages
}

function serializePages(pages) {
  var kept = []
  var i
  for (i = 0; i < pages.length; i++) if (pages[i] && pages[i].length) kept.push(pages[i])
  if (!kept.length) return ""
  // A trailing "|" locks a single page. Without it, the next layout would
  // pack the list again and move the extra controls back off the page.
  if (kept.length === 1) return kept[0].join(",") + "|"
  var parts = []
  for (i = 0; i < kept.length; i++) parts.push(kept[i].join(","))
  return parts.join("|")
}

function idsFromRows(rows) {
  var ids = []
  var list = rows || []
  for (var r = 0; r < list.length; r++) {
    var row = list[r]
    if (!row) continue
    if (row.kind === "tiles") {
      var tiles = row.ids || []
      for (var t = 0; t < tiles.length; t++) ids.push(tiles[t])
    } else if (row.id) ids.push(row.id)
  }
  return ids
}

function idPages(value, layout, budget) {
  if (value !== undefined && value !== null && String(value).indexOf("|") >= 0)
    return readPages(value)
  var packed = packPages(layoutRows(value, layout), budget)
  var pages = []
  for (var i = 0; i < packed.length; i++) {
    var ids = idsFromRows(packed[i])
    if (ids.length) pages.push(ids)
  }
  if (!pages.length) pages.push([])
  return pages
}

function homePages(value, layout, budget) {
  var groups = idPages(value, layout, budget)
  var pages = []
  for (var i = 0; i < groups.length; i++) pages.push(layoutRows(groups[i].join(","), layout))
  if (!pages.length) pages.push([])
  return pages
}

// Drop a control on a page and let that page keep it. An emptied page goes away.
function moveToPage(value, id, pageIndex, insertAt, layout, budget) {
  if (!moduleKind(id)) return modulesValue(value)
  var pages = idPages(value, layout, budget)
  var i
  var j
  for (i = 0; i < pages.length; i++) {
    for (j = pages[i].length - 1; j >= 0; j--) if (pages[i][j] === id) pages[i].splice(j, 1)
  }
  var dest = Math.floor(Number(pageIndex))
  if (!isFinite(dest) || dest < 0) dest = 0
  while (pages.length <= dest) pages.push([])
  var at = Math.floor(Number(insertAt))
  if (!isFinite(at) || at < 0 || at > pages[dest].length) at = pages[dest].length
  pages[dest].splice(at, 0, id)
  return serializePages(pages)
}

// Index for moveToPage, which has already taken the control off the page.
// A drop on a widget uses that widget's place in the page, same as placeModule,
// so dragging downward still lands on it. A drop below the page appends.
function pageInsertAt(slots, dragId, slot, tail) {
  var list = slots || []
  var ids = []
  var i
  for (i = 0; i < list.length; i++) {
    if (list[i] && list[i].id) ids.push(String(list[i].id))
  }
  var others = 0
  for (i = 0; i < ids.length; i++) if (ids[i] !== dragId) others++
  if (tail) return others
  var index = Math.floor(Number(slot))
  var targetId = ""
  if (isFinite(index) && index >= 0 && index < list.length && list[index] && list[index].id)
    targetId = String(list[index].id)
  if (!targetId || targetId === dragId) {
    var self = ids.indexOf(String(dragId))
    if (self >= 0) return self
    return others
  }
  var at = ids.indexOf(targetId)
  return at < 0 ? ids.length : at
}

// How many design units fit between the bar and the bottom of the screen,
// after the date line and the settings control.
function pageBudget(screenHeight, spacingScale, boxScale) {
  var screen = Number(screenHeight)
  if (!isFinite(screen) || screen < 320) screen = 864
  var scale = Number(spacingScale)
  if (!isFinite(scale) || scale <= 0) scale = 1
  var boxes = Number(boxScale)
  if (!isFinite(boxes) || boxes <= 0) boxes = 1
  var reserved = (22 + 28 + 28 + 36 * boxes + 32 + 48) * scale
  var room = screen - reserved
  if (room < 180 * scale) room = 180 * scale
  var budget = Math.round(room / (scale * boxes))
  if (budget < 180) return 180
  return budget
}

function pageUnits(page) {
  var list = page || []
  var used = 0
  for (var i = 0; i < list.length; i++) {
    if (i) used += PAGE_GAP
    used += rowUnits(list[i])
  }
  return used
}

function rowHasTarget(row, id) {
  if (!row || !id) return false
  if (row.kind === "tiles") {
    var ids = row.ids || []
    for (var i = 0; i < ids.length; i++) if (ids[i] === id) return true
    return false
  }
  if (row.id === "brightness") return id === "brightness"
  if (row.id === "sound") return id === "volume"
  if (row.id === "media") return id === "previous" || id === "play" || id === "next"
  if (row.id === "calendar") return id === "monthBack" || id === "monthForward"
  if (row.id === "capture") return id === "region" || id === "window" || id === "full"
  if (row.id === "agents") return id === "agents"
  return false
}

function pageIndexFor(pages, id) {
  var list = pages || []
  for (var p = 0; p < list.length; p++) {
    var page = list[p] || []
    for (var r = 0; r < page.length; r++) if (rowHasTarget(page[r], id)) return p
  }
  return -1
}

function firstTarget(page) {
  var list = page || []
  for (var r = 0; r < list.length; r++) {
    var row = list[r]
    if (!row) continue
    if (row.kind === "tiles" && row.ids && row.ids.length) return row.ids[0]
    if (row.id === "sound") return "volume"
    if (row.id === "media") return "previous"
    if (row.id === "calendar") return "monthBack"
    if (row.id === "capture") return "region"
    if (row.id) return row.id
  }
  return ""
}

function pageFromScrub(x, width, count, rtl) {
  var n = Math.floor(Number(count) || 0)
  if (n <= 1) return 0
  var span = Number(width)
  if (!isFinite(span) || span <= 0) return 0
  var fraction = Number(x) / span
  if (!isFinite(fraction)) return 0
  if (fraction < 0) fraction = 0
  if (fraction > 1) fraction = 1
  if (rtl) fraction = 1 - fraction
  var index = Math.round(fraction * (n - 1))
  if (index < 0) return 0
  if (index >= n) return n - 1
  return index
}

function cellIndex(x, y, columns, cellW, cellH, gap, count, append) {
  var cols = Math.max(1, Math.floor(Number(columns) || 1))
  var w = Number(cellW)
  var h = Number(cellH)
  var g = Number(gap)
  if (!isFinite(w) || w <= 0 || !isFinite(h) || h <= 0) return -1
  if (!isFinite(g) || g < 0) g = 0
  var px = Number(x)
  var py = Number(y)
  if (!isFinite(px) || !isFinite(py)) return -1
  var n = Math.max(0, Math.floor(Number(count) || 0))
  if (py < 0) py = 0
  var col = Math.floor(px / (w + g))
  var row = Math.floor(py / (h + g))
  if (col < 0) col = 0
  if (col >= cols) col = cols - 1
  if (row < 0) row = 0
  var index = row * cols + col
  var limit = append ? n : Math.max(0, n - 1)
  if (n === 0) return append ? 0 : -1
  if (index < 0) return 0
  if (index > limit) return limit
  return index
}

function safeThemeName(name) {
  var text = String(name || "")
  if (text.length < 1 || text.length > 80) return ""
  if (/[\u0000-\u001f\u007f<>&`$|;\\/]/.test(text)) return ""
  return text
}

function parseThemeList(text) {
  var parsed
  try { parsed = JSON.parse(String(text || "")) } catch (error) { return [] }
  if (!parsed || typeof parsed.length !== "number") return []
  var out = []
  var seen = {}
  for (var i = 0; i < parsed.length && out.length < 80; i++) {
    var row = parsed[i]
    if (!row) continue
    var label = safeThemeName(row.label)
    if (!label || seen[label]) continue
    seen[label] = true
    out.push({ label: label, current: row.current === true })
  }
  return out
}

function safeWallpaperPath(path) {
  var text = String(path || "")
  if (text.length < 2 || text.length > 512 || text.charAt(0) !== "/") return false
  if (text.indexOf("\u0000") >= 0 || /[\u0000-\u001f]/.test(text)) return false
  if (text.indexOf("/../") >= 0 || text.slice(-3) === "/..") return false
  if (text.indexOf("/.local/state/omarchy/") < 0 && text.indexOf("/.config/omarchy/backgrounds/") < 0) return false
  return /\.(png|jpe?g|webp|gif|bmp|avif)$/i.test(text)
}

function parseWallpaperList(text) {
  var parsed
  try { parsed = JSON.parse(String(text || "")) } catch (error) { return [] }
  if (!parsed || typeof parsed.length !== "number") return []
  var out = []
  var seen = {}
  for (var i = 0; i < parsed.length && out.length < 60; i++) {
    var row = parsed[i]
    if (!row || !safeWallpaperPath(row.path) || seen[row.path]) continue
    seen[row.path] = true
    out.push({ label: clip(row.label || "", 60), path: String(row.path) })
  }
  return out
}

function pageTargets(count) {
  var rows = [{ id: "back", row: 0, col: 0 }]
  var n = Math.max(0, Math.min(80, Number(count) || 0))
  for (var i = 0; i < n; i++) rows.push({ id: "choice:" + i, row: i + 1, col: 0 })
  return rows
}

// Back, the radio switch, then one row per network or device.
function linkTargets(count) {
  var rows = [
    { id: "back", row: 0, col: 0 },
    { id: "radio", row: 1, col: 0 }
  ]
  var n = Math.max(0, Math.min(24, Number(count) || 0))
  for (var i = 0; i < n; i++) rows.push({ id: "choice:" + i, row: i + 2, col: 0 })
  return rows
}

function fieldText(value, max) {
  var text = String(value === undefined || value === null ? "" : value)
  var limit = Math.max(1, Math.floor(Number(max) || 64))
  if (text.length === 0 || text.length > limit) return ""
  if (/[\u0000-\u001f\u007f]/.test(text)) return ""
  return text
}

function safeSsid(value) {
  return fieldText(value, 32)
}

function safeIface(value) {
  var text = String(value || "")
  if (!/^[A-Za-z0-9_.:-]{1,15}$/.test(text)) return ""
  return text
}

function safeAddress(value) {
  var text = String(value || "").trim()
  if (!/^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(text)) return ""
  return text
}

function safeProfileId(value) {
  var text = String(value || "").trim()
  if (!/^[a-z0-9][a-z0-9-]{0,31}$/.test(text)) return ""
  return text
}

function humanDeviceName(value) {
  var text = clip(value, 48)
  if (text === "") return ""
  if (/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(text)) return ""
  if (/^([0-9a-f]{2}[:-]){5}[0-9a-f]{2}$/i.test(text)) return ""
  if (/^0x[0-9a-f]{4,32}$/i.test(text)) return ""
  return text
}

// `omarchy-powerprofiles-list --active-state` prints "id<tab>1" for the
// profile that is on. Anything else is ignored so a bad line cannot be run.
function parsePowerProfiles(raw) {
  var lines = String(raw || "").split(/\r?\n/)
  var out = []
  var seen = Object.create(null)
  for (var i = 0; i < lines.length && out.length < 8; i++) {
    var line = lines[i].trim()
    if (line === "") continue
    var parts = line.split("\t")
    var id = safeProfileId(parts[0])
    if (id === "" || seen[id]) continue
    seen[id] = true
    out.push({ id: id, active: parts[1] === "1" })
  }
  return out
}

function sortWifiRows(rows) {
  var list = Array.isArray(rows) ? rows : []
  var by = Object.create(null)
  var order = []
  for (var i = 0; i < list.length; i++) {
    var row = list[i]
    if (!row) continue
    var ssid = safeSsid(row.ssid)
    if (ssid === "") continue
    var signal = Math.round(Number(row.signal) || 0)
    if (!isFinite(signal)) signal = 0
    signal = Math.max(0, Math.min(100, signal))
    var next = {
      ssid: ssid,
      signal: signal,
      connected: !!row.connected,
      known: !!row.known,
      secure: !!row.secure,
      enterprise: !!row.enterprise
    }
    var prev = by[ssid]
    if (!prev) {
      by[ssid] = next
      order.push(ssid)
      continue
    }
    if (next.connected || (!prev.connected && next.known) || (!prev.connected && !prev.known && next.signal > prev.signal))
      by[ssid] = next
  }
  var clean = []
  for (var j = 0; j < order.length; j++) clean.push(by[order[j]])
  clean.sort(function(a, b) {
    if (a.connected !== b.connected) return a.connected ? -1 : 1
    if (a.known !== b.known) return a.known ? -1 : 1
    return b.signal - a.signal
  })
  if (clean.length > 24) clean = clean.slice(0, 24)
  return clean
}

function sortBluetoothRows(rows) {
  var list = Array.isArray(rows) ? rows : []
  var by = Object.create(null)
  var order = []
  for (var i = 0; i < list.length; i++) {
    var row = list[i]
    if (!row) continue
    var address = safeAddress(row.address)
    if (address === "") continue
    var name = humanDeviceName(row.name)
    if (name === "") continue
    var key = address.toLowerCase()
    var next = {
      address: address,
      name: name,
      connected: !!row.connected,
      saved: !!row.saved
    }
    var prev = by[key]
    if (!prev) {
      by[key] = next
      order.push(key)
      continue
    }
    if (next.connected || (!prev.connected && next.saved)) by[key] = next
  }
  var clean = []
  for (var j = 0; j < order.length; j++) clean.push(by[order[j]])
  clean.sort(function(a, b) {
    if (a.connected !== b.connected) return a.connected ? -1 : 1
    if (a.saved !== b.saved) return a.saved ? -1 : 1
    return String(a.name).localeCompare(String(b.name))
  })
  if (clean.length > 24) clean = clean.slice(0, 24)
  return clean
}

function prefersDarkInk(r, g, b) {
  return (0.2126 * Number(r) + 0.7152 * Number(g) + 0.0722 * Number(b)) > 0.64
}

function fractionAt(x, width) {
  var span = Number(width)
  if (!isFinite(span) || span <= 0) return 0
  var fraction = Number(x) / span
  if (!isFinite(fraction)) return 0
  return Math.max(0, Math.min(1, fraction))
}

function millisUntilNextMinute(date) {
  var now = date instanceof Date ? date : new Date()
  var ms = (60 - now.getSeconds()) * 1000 - now.getMilliseconds()
  if (ms < 200) ms += 60000
  return ms
}

function weekStartFromQt(qtDay) {
  var day = Number(qtDay)
  if (day === 7) return 0
  if (day >= 0 && day <= 6) return day
  return 0
}

function monthGrid(year, month, weekStart) {
  var y = Math.floor(Number(year))
  var m = Math.floor(Number(month))
  var start = weekStartFromQt(weekStart)
  if (!isFinite(y) || !isFinite(m) || m < 0 || m > 11) return { year: y, month: m, cells: [] }
  var first = new Date(y, m, 1)
  var pad = (first.getDay() - start + 7) % 7
  var days = new Date(y, m + 1, 0).getDate()
  var cells = []
  var i
  for (i = 0; i < pad; i++) cells.push({ day: 0, inMonth: false })
  for (i = 1; i <= days; i++) cells.push({ day: i, inMonth: true })
  while (cells.length % 7 !== 0) cells.push({ day: 0, inMonth: false })
  return { year: y, month: m, cells: cells }
}

function shiftMonth(year, month, delta) {
  var cursor = new Date(Math.floor(Number(year)), Math.floor(Number(month)) + Math.floor(Number(delta) || 0), 1)
  return { year: cursor.getFullYear(), month: cursor.getMonth() }
}

// Night light status from `omarchy-toggle-nightlight --status`. Anything that
// is not a short JSON object with a boolean enabled flag is dropped.
function parseNightStatus(text) {
  var raw = String(text || "").replace(/^\s+|\s+$/g, "")
  if (!raw || raw.length > 200 || raw.indexOf("<") !== -1) return null
  var body
  try { body = JSON.parse(raw) } catch (error) { return null }
  if (!body || typeof body !== "object" || Array.isArray(body)) return null
  if (typeof body.enabled !== "boolean") return null
  return { enabled: body.enabled }
}

// quiet.json from the notification store. Missing or unexpected content is
// not a guess: the caller decides what a missing file means.
function parseQuiet(text) {
  var raw = String(text || "")
  if (!raw.trim() || raw.length > 4096 || raw.indexOf("<") !== -1) return null
  var body
  try { body = JSON.parse(raw) } catch (error) { return null }
  if (!body || typeof body !== "object" || Array.isArray(body)) return null
  if (typeof body.dnd !== "boolean") return null
  return { dnd: body.dnd }
}

// The bar facade hands over the layout object itself. A full shell document
// is accepted too. Anything else is not a layout.
function layoutDocument(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null
  if (value.bar && value.bar.layout && typeof value.bar.layout === "object") return value
  for (var i = 0; i < SECTIONS.length; i++) {
    if (Object.prototype.hasOwnProperty.call(value, SECTIONS[i]))
      return { bar: { layout: value } }
  }
  return null
}

// Argv for `omarchy bar move`. Only this plugin and the clock, and only a
// known section. No shell string, so a section name cannot become a command.
function moveCommand(id, section, index, selfId) {
  var widget = String(id || "")
  var own = String(selfId || "")
  if (!own || (widget !== own && widget !== "omarchy.clock")) return null
  var allowed = false
  for (var i = 0; i < SECTIONS.length; i++) if (SECTIONS[i] === String(section || "")) allowed = true
  if (!allowed) return null
  var cmd = ["omarchy", "bar", "move", widget, "--section", String(section)]
  if (index === undefined || index === null || index === "") return cmd
  var n = Math.floor(Number(index))
  if (!isFinite(n) || n < 0 || n > 64) return null
  cmd.push("--index", String(n))
  return cmd
}

function parseBrightness(text) {
  var lines = String(text || "").split(/\r?\n/)
  for (var i = lines.length - 1; i >= 0; i--) {
    var match = lines[i].match(/^\s*(\d+(?:\.\d+)?)\s*%?\s*$/)
    if (!match) continue
    var value = Number(match[1])
    if (!isFinite(value)) continue
    return Math.max(0, Math.min(100, Math.round(value)))
  }
  return null
}

function parseMeminfo(text) {
  var total = null
  var available = null
  var lines = String(text || "").split(/\r?\n/)
  for (var i = 0; i < lines.length; i++) {
    var totalMatch = lines[i].match(/^MemTotal:\s+(\d+)\s+kB/)
    var availableMatch = lines[i].match(/^MemAvailable:\s+(\d+)\s+kB/)
    if (totalMatch) total = Number(totalMatch[1])
    if (availableMatch) available = Number(availableMatch[1])
  }
  if (!total || total <= 0 || available === null || available < 0) return null
  var used = Math.max(0, total - available)
  return {
    totalKb: total,
    availableKb: available,
    usedKb: used,
    usedFraction: Math.max(0, Math.min(1, used / total))
  }
}

function parseLoadavg(text) {
  var match = String(text || "").match(/^\s*(\d+(?:\.\d+)?)/)
  if (!match) return null
  var value = Number(match[1])
  return isFinite(value) && value >= 0 && value < 10000 ? value : null
}

function gigabytes(kb) {
  var value = Number(kb)
  if (!isFinite(value) || value < 0) return 0
  return value / 1024 / 1024
}

function safeArtUrl(url) {
  var text = String(url || "")
  if (text.length === 0 || text.length > 2048) return ""
  if (text.indexOf("https://") === 0 || text.indexOf("http://") === 0 || text.indexOf("file://") === 0)
    return text
  return ""
}

function parseAgentSummary(text) {
  var parsed
  try { parsed = JSON.parse(String(text || "")) } catch (error) { return [] }
  if (!parsed || typeof parsed.length !== "number") return []
  var out = []
  var seen = {}
  for (var i = 0; i < parsed.length && out.length < 8; i++) {
    var row = parsed[i]
    if (!row || typeof row !== "object") continue
    var id = String(row.id || "").toLowerCase()
    if (!/^[a-z0-9_-]{1,24}$/.test(id) || seen[id]) continue
    var percent = Number(row.percent)
    if (!isFinite(percent)) continue
    if (percent > 1 && percent <= 100) percent = percent / 100
    if (percent < 0 || percent > 1) continue
    seen[id] = true
    out.push({ id: id, label: clip(row.label || id, 40), percent: percent })
  }
  out.sort(function(a, b) { return b.percent - a.percent })
  return out
}

function settingsTargets(value, layout) {
  // Order is a drag on the home controls, so this grid stays the settings page only.
  void value
  void layout
  return [
    { id: "back", row: 0, col: 0 },
    { id: "corner", row: 1, col: 0 },
    { id: "island", row: 2, col: 0 },
    { id: "hotCorner", row: 3, col: 0 },
    { id: "grid", row: 4, col: 0 },
    { id: "stack", row: 4, col: 1 },
    { id: "text:small", row: 5, col: 0 },
    { id: "text:medium", row: 5, col: 1 },
    { id: "text:large", row: 5, col: 2 },
    { id: "box:small", row: 6, col: 0 },
    { id: "box:medium", row: 6, col: 1 },
    { id: "box:large", row: 6, col: 2 },
    { id: "glass", row: 7, col: 0 }
  ]
}

// `index` is the final placeModule index. `slot` points at a rect to highlight.
// `tail` means the pointer is below the page, so the control lands after the
// lowest widget rather than on top of it.
function dropTarget(modules, id, slots, x, y) {
  if (!moduleKind(id)) return { index: -1, slot: -1, tail: false }
  var shown = shownIds(modules)
  var from = shown.indexOf(id)
  if (from < 0) return { index: -1, slot: -1, tail: false }
  var px = Number(x)
  var py = Number(y)
  var list = []
  var i
  for (i = 0; slots && i < slots.length; i++) {
    var s = slots[i]
    if (!s || !s.id) continue
    var left = Number(s.x)
    var top = Number(s.y)
    var w = Number(s.w)
    var h = Number(s.h)
    if (!isFinite(left) || !isFinite(top) || !isFinite(w) || !isFinite(h) || w <= 0 || h <= 0) continue
    list.push({ id: String(s.id), x: left, y: top, w: w, h: h, n: i })
  }
  if (!isFinite(px) || !isFinite(py) || !list.length) return { index: from, slot: -1, tail: false }

  var hit = -1
  var hitArea = Infinity
  var bottom = -Infinity
  for (i = 0; i < list.length; i++) {
    var box = list[i]
    var bot = box.y + box.h
    if (bot > bottom) bottom = bot
    if (px >= box.x && px < box.x + box.w && py >= box.y && py < bot) {
      var area = box.w * box.h
      if (area < hitArea) { hitArea = area; hit = i }
    }
  }
  if (hit >= 0) {
    var at = shown.indexOf(list[hit].id)
    return { index: at < 0 ? from : at, slot: list[hit].n, tail: false }
  }
  if (py >= bottom) {
    var anchorSlot = list[0].n
    var anchorY = -Infinity
    var anchorX = -Infinity
    for (i = 0; i < list.length; i++) {
      if (list[i].y > anchorY || (list[i].y === anchorY && list[i].x >= anchorX)) {
        anchorY = list[i].y
        anchorX = list[i].x
        anchorSlot = list[i].n
      }
    }
    return { index: tailIndex(shown, id, list), slot: anchorSlot, tail: true }
  }

  var best = 0
  var bestDist = Infinity
  for (i = 0; i < list.length; i++) {
    var nearBox = list[i]
    var cx = nearBox.x + nearBox.w / 2
    var cy = nearBox.y + nearBox.h / 2
    var dist = (cx - px) * (cx - px) + (cy - py) * (cy - py)
    if (dist < bestDist) { bestDist = dist; best = i }
  }
  var near = shown.indexOf(list[best].id)
  return { index: near < 0 ? from : near, slot: list[best].n, tail: false }
}

function tailIndex(shown, id, slots) {
  var anchor = ""
  var bestY = -Infinity
  var bestX = -Infinity
  var i
  for (i = 0; i < slots.length; i++) {
    if (slots[i].id === id) continue
    if (slots[i].y > bestY || (slots[i].y === bestY && slots[i].x >= bestX)) {
      bestY = slots[i].y
      bestX = slots[i].x
      anchor = slots[i].id
    }
  }
  if (!anchor) {
    var stay = shown.indexOf(id)
    return stay < 0 ? 0 : stay
  }
  var without = []
  for (i = 0; i < shown.length; i++) if (shown[i] !== id) without.push(shown[i])
  var at = without.indexOf(anchor)
  if (at < 0) return without.length
  return at + 1
}

function moveFocus(targets, currentId, dx, dy) {
  var list = targets || []
  if (!list.length) return ""
  var current = null
  var i
  for (i = 0; i < list.length; i++) if (list[i].id === currentId) current = list[i]
  if (!current) return list[0].id
  var stepX = Math.sign(Number(dx) || 0)
  var stepY = Math.sign(Number(dy) || 0)
  if (stepX !== 0 && stepY === 0) {
    var same = []
    for (i = 0; i < list.length; i++) if (list[i].row === current.row) same.push(list[i])
    same.sort(function(a, b) { return a.col - b.col })
    for (i = 0; i < same.length; i++) {
      if (same[i].id !== current.id) continue
      var neighbor = same[i + stepX]
      return neighbor ? neighbor.id : current.id
    }
  }
  if (stepY === 0) return current.id
  var row = current.row + stepY
  var best = null
  var bestDist = 0
  for (i = 0; i < list.length; i++) {
    var item = list[i]
    if (item.row !== row) continue
    var dist = Math.abs(item.col - current.col)
    if (!best || dist < bestDist) {
      best = item
      bestDist = dist
    }
  }
  return best ? best.id : current.id
}

function findEntry(config, id) {
  var layout = config && config.bar && config.bar.layout
  if (!layout) return null
  var want = String(id || "")
  for (var s = 0; s < SECTIONS.length; s++) {
    var entries = layout[SECTIONS[s]]
    if (!entries || typeof entries.length !== "number") continue
    for (var i = 0; i < entries.length; i++) {
      var entry = entries[i]
      var entryId = typeof entry === "string" ? entry : (entry && entry.id)
      if (entryId === want) return { section: SECTIONS[s], index: i }
    }
  }
  return null
}

function clockPark(value) {
  if (!value || typeof value !== "object") return null
  var allowed = {}
  for (var i = 0; i < SECTIONS.length; i++) allowed[SECTIONS[i]] = true
  var section = String(value.section || "")
  if (!allowed[section]) return null
  var index = Number(value.index)
  if (!isFinite(index) || index < 0 || index > 64) index = 0
  return { section: section, index: Math.floor(index) }
}

function nextEntry(settings, moduleName, patch) {
  var entry = { id: String(moduleName || "") }
  var source = settings || {}
  var key
  for (key in source) {
    if (key === "id" || !Object.prototype.hasOwnProperty.call(source, key)) continue
    entry[key] = source[key]
  }
  var changes = patch || {}
  for (key in changes) {
    if (!Object.prototype.hasOwnProperty.call(changes, key)) continue
    if (changes[key] === undefined || changes[key] === null) delete entry[key]
    else entry[key] = changes[key]
  }
  return entry
}

function islandPlan(config, selfId) {
  var clock = findEntry(config, "omarchy.clock")
  var moves = [{ id: String(selfId || ""), section: "center", index: 0 }]
  var park = null
  if (clock && clock.section === "center") {
    park = { section: "center", index: clock.index }
    moves.push({ id: "omarchy.clock", section: "tray", index: 0 })
  }
  return { park: park, moves: moves }
}

function cornerPlan(selfId, park) {
  var saved = clockPark(park)
  var moves = []
  if (saved) moves.push({ id: "omarchy.clock", section: saved.section, index: saved.index })
  moves.push({ id: String(selfId || ""), section: "right" })
  return moves
}

// One removal can destroy a widget on every monitor. The first claim wins
// for two seconds, which is long enough for those destructions and short
// enough that a later removal can put the clock back again.
var clockRestoreAt = 0
function claimClockRestore(now) {
  var t = Number(now)
  if (!isFinite(t)) return false
  if (clockRestoreAt !== 0 && t - clockRestoreAt < 2000) return false
  clockRestoreAt = t
  return true
}

// Argv for bin/restore-clock. The section and index already passed clockPark,
// and the script path is this plugin's own file, not a setting.
function clockRestoreCommand(park, script) {
  var saved = clockPark(park)
  var file = String(script || "")
  if (!saved || !file || file.indexOf("\u0000") !== -1) return null
  return ["python3", file, saved.section, String(saved.index)]
}

function pointerInCorner(px, py, screenWidth, zoneSize) {
  var x = Number(px)
  var y = Number(py)
  var width = Number(screenWidth) || 0
  var zone = Number(zoneSize) || 0
  if (!isFinite(x) || !isFinite(y) || width <= 0 || zone <= 0) return false
  return x >= width - zone && x <= width && y >= 0 && y <= zone
}

function pointerHeld(px, py, heldX, heldY, slop) {
  var x = Number(px)
  var y = Number(py)
  var hx = Number(heldX)
  var hy = Number(heldY)
  if (!isFinite(x) || !isFinite(y) || !isFinite(hx) || !isFinite(hy)) return false
  var pad = Number(slop)
  if (!isFinite(pad) || pad < 0) pad = 0
  return Math.abs(x - hx) <= pad && Math.abs(y - hy) <= pad
}

function rectHit(px, py, rect, pad) {
  if (!rect) return false
  var x = Number(px)
  var y = Number(py)
  if (!isFinite(x) || !isFinite(y)) return false
  var margin = Number(pad) || 0
  var left = Number(rect.x) - margin
  var top = Number(rect.y) - margin
  var right = Number(rect.x) + Number(rect.width) + margin
  var bottom = Number(rect.y) + Number(rect.height) + margin
  if (!isFinite(left) || !isFinite(top) || !isFinite(right) || !isFinite(bottom)) return false
  return x >= left && x <= right && y >= top && y <= bottom
}

// True on either rectangle, or in the block of space between them. The island
// trigger uses this so the pointer can travel from the clock down onto the card.
function pointerOverLink(px, py, anchor, card, pad) {
  if (rectHit(px, py, anchor, pad) || rectHit(px, py, card, pad)) return true
  if (!anchor || !card) return false
  var x = Number(px)
  var y = Number(py)
  if (!isFinite(x) || !isFinite(y)) return false
  var margin = Number(pad) || 0
  var left = Math.min(Number(anchor.x), Number(card.x)) - margin
  var right = Math.max(Number(anchor.x) + Number(anchor.width), Number(card.x) + Number(card.width)) + margin
  var top = Math.min(Number(anchor.y), Number(card.y)) - margin
  var bottom = Math.max(Number(anchor.y) + Number(anchor.height), Number(card.y) + Number(card.height)) + margin
  if (!isFinite(left) || !isFinite(right) || !isFinite(top) || !isFinite(bottom)) return false
  return x >= left && x <= right && y >= top && y <= bottom
}

// The bar widget's position inside the bar window, moved onto the screen.
// A top bar already reports screen coordinates. The other edges sit against
// the far side of the screen.
function anchorRect(barPos, ax, ay, aw, ah, screenW, screenH, barThickness) {
  var x = Number(ax) || 0
  var y = Number(ay) || 0
  var w = Number(aw) || 0
  var h = Number(ah) || 0
  var sw = Number(screenW) || 0
  var sh = Number(screenH) || 0
  var thick = Number(barThickness) || 0
  var pos = String(barPos || "top")
  if (pos === "bottom") y = Math.max(0, sh - thick) + Math.max(0, Math.min(Number(ay) || 0, thick || Number(ay) || 0))
  else if (pos === "right") x = Math.max(0, sw - thick) + Math.max(0, Math.min(Number(ax) || 0, thick || Number(ax) || 0))
  else if (pos === "left") x = Math.max(0, Math.min(Number(ax) || 0, thick || Number(ax) || 0))
  return { x: x, y: y, width: w, height: h }
}

function pointerOverCard(px, py, card, screenWidth, zoneSize, pad) {
  if (!card || !isFinite(Number(px)) || !isFinite(Number(py))) return false
  var margin = Number(pad) || 0
  var left = Number(card.x) - margin
  var right = Number(card.x) + Number(card.width) + margin
  var top = Number(card.y) - margin
  var bottom = Number(card.y) + Number(card.height) + margin
  if (px >= left && px <= right && py >= top && py <= bottom) return true
  var width = Number(screenWidth) || 0
  var zone = Number(zoneSize) || 0
  var bridgeLeft = Math.min(left, width - zone)
  var bridgeRight = Math.max(right, width)
  return px >= bridgeLeft && px <= bridgeRight && py >= 0 && py < Number(card.y)
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    clip: clip,
    escapeMarkup: escapeMarkup,
    presentationMode: presentationMode,
    hotCornerOn: hotCornerOn,
    prefersDarkInk: prefersDarkInk,
    fractionAt: fractionAt,
    millisUntilNextMinute: millisUntilNextMinute,
    weekStartFromQt: weekStartFromQt,
    monthGrid: monthGrid,
    shiftMonth: shiftMonth,
    parseNightStatus: parseNightStatus,
    parseQuiet: parseQuiet,
    layoutDocument: layoutDocument,
    moveCommand: moveCommand,
    parseBrightness: parseBrightness,
    parseMeminfo: parseMeminfo,
    parseLoadavg: parseLoadavg,
    gigabytes: gigabytes,
    safeArtUrl: safeArtUrl,
    parseAgentSummary: parseAgentSummary,
    defaultModules: defaultModules,
    modulesValue: modulesValue,
    layoutMode: layoutMode,
    moduleKind: moduleKind,
    layoutRows: layoutRows,
    homeTargets: homeTargets,
    moduleEditor: moduleEditor,
    toggleModule: toggleModule,
    moveModule: moveModule,
    placeModule: placeModule,
    removeModule: removeModule,
    shownIds: shownIds,
    textSize: textSize,
    boxSize: boxSize,
    transparency: transparency,
    blur: blur,
    levelFromFraction: levelFromFraction,
    textScale: textScale,
    boxScale: boxScale,
    washAlpha: washAlpha,
    panelColor: panelColor,
    blurGain: blurGain,
    frostOpacity: frostOpacity,
    frostBlurMax: frostBlurMax,
    blurRuleScript: blurRuleScript,
    backgroundLink: backgroundLink,
    safeFrostPath: safeFrostPath,
    fileUrl: fileUrl,
    packPages: packPages,
    pageUnits: pageUnits,
    homePages: homePages,
    moveToPage: moveToPage,
    pageInsertAt: pageInsertAt,
    pageBudget: pageBudget,
    pageIndexFor: pageIndexFor,
    firstTarget: firstTarget,
    pageFromScrub: pageFromScrub,
    cellIndex: cellIndex,
    dropTarget: dropTarget,
    safeThemeName: safeThemeName,
    parseThemeList: parseThemeList,
    safeWallpaperPath: safeWallpaperPath,
    parseWallpaperList: parseWallpaperList,
    pageTargets: pageTargets,
    linkTargets: linkTargets,
    fieldText: fieldText,
    safeSsid: safeSsid,
    safeIface: safeIface,
    safeAddress: safeAddress,
    safeProfileId: safeProfileId,
    parsePowerProfiles: parsePowerProfiles,
    sortWifiRows: sortWifiRows,
    sortBluetoothRows: sortBluetoothRows,
    settingsTargets: settingsTargets,
    moveFocus: moveFocus,
    findEntry: findEntry,
    clockPark: clockPark,
    nextEntry: nextEntry,
    islandPlan: islandPlan,
    cornerPlan: cornerPlan,
    claimClockRestore: claimClockRestore,
    clockRestoreCommand: clockRestoreCommand,
    pointerInCorner: pointerInCorner,
    pointerHeld: pointerHeld,
    pointerOverCard: pointerOverCard,
    pointerOverLink: pointerOverLink,
    anchorRect: anchorRect
  }
}
