.pragma library

var SLOTS = 10      // Omarchy numbers workspaces in blocks of ten per monitor.
var MIN_ROWS = 3

// Everything has a limit. What is over one is left out, never drawn or sent.
var ROWS_MAX = 14            // A monitor's ten, and four visiting.
var WINDOWS_MAX = 64         // Per workspace; also bounds the swaps of one drop.
var STACK_MAX = 8            // Icons in the collapsed strip.
var WIDGETS_MAX = 64
var MONITORS_MAX = 64
var TEXT_MAX = 160
var URL_MAX = 2048
var HISTORY_CHARS_MAX = 4 * 1024 * 1024

// For mistakes in this plugin only; bad data from outside is handled, not
// asserted. In QML a throw ends the one binding or handler, not the shell.
function assert(condition, what) { if (!condition) throw new Error("puddle: assertion failed: " + what) }
function isCount(value) { return Number.isInteger(value) && value >= 0 }

assert(MIN_ROWS <= SLOTS, "minimum rows fit a block")
assert(SLOTS <= ROWS_MAX, "a block fits the rows")

// ---- Outside text. Titles, app ids, names and URLs are whatever an app says.

// One line of bounded text, for display with Text.PlainText.
function line(value) {
  if (typeof value !== "string") return ""
  var text = value.slice(0, TEXT_MAX * 2).replace(/[\u0000-\u001f\u007f-\u009f\u2028-\u202e\u2066-\u2069]+/g, " ").trim()
  return text.length > TEXT_MAX ? text.slice(0, TEXT_MAX - 1) + "\u2026" : text
}

// An icon theme name: no path, and no "?" that an image provider would parse.
function iconName(value) {
  return typeof value === "string" && /^[\w.+ -]{1,200}$/.test(value) ? value : ""
}

// Album art: a picture on disk or over https, never a device or another scheme.
function artUrl(value) {
  var url = String(value || "")
  if (url.length > URL_MAX) return ""
  if (/^https:\/\/[^\/]/i.test(url)) return url
  if (!/^file:\/\/\/[^\/]/i.test(url)) return ""
  var path
  try { path = decodeURIComponent(url.slice(7)) } catch (error) { return "" }
  if (/(^|\/)\.\.(\/|$)/.test(path)) return ""
  return /^\/+(dev|proc|sys)(\/|$)/.test(path) ? "" : url
}

// ---- Hyprland commands. They are Lua source, so only values that match
// exactly go in; anything else gives "", which is not sent.

function windowRef(window) {
  var address = window ? String(window.address || "") : ""
  return /^[0-9a-f]{1,16}$/i.test(address) ? 'window = "address:0x' + address + '"' : ""
}
function isWorkspaceId(id) { return Number.isInteger(id) && id > 0 && id <= 0x7fffffff }

function focusWindow(window) {
  var ref = windowRef(window)
  return ref ? "hl.dsp.focus({ " + ref + " })" : ""
}
function focusWorkspace(id, block, monitor) {
  if (!isWorkspaceId(id)) return ""
  if (blockOf(id) === block && /^[\w.:-]{1,64}$/.test(String(monitor)))
    return "o.workspaces.focus(" + slotOf(id) + ', "' + monitor + '")'
  return 'hl.dsp.focus({ workspace = "' + id + '" })'
}
function moveWindow(window, id) {
  var ref = windowRef(window)
  if (!ref || !isWorkspaceId(id)) return ""
  return 'hl.dsp.window.move({ workspace = "' + id + '", follow = false, ' + ref + " })"
}
// By target, not direction: Hyprland finds no neighbour on a workspace that isn't shown.
function swapWindow(window, target) {
  var ref = windowRef(window), other = windowRef(target)
  return ref && other ? "hl.dsp.window.swap({ " + other.replace("window", "target") + ", " + ref + " })" : ""
}

// ---- Layout.

function blockOf(id) { return Math.floor((id - 1) / SLOTS) }
function slotOf(id) {
  assert(isWorkspaceId(id), "slotOf takes a workspace id")
  return (id - 1) % SLOTS + 1
}

function parseBlocks(text) {
  var blocks = Object.create(null)
  String(text || "").split("\n", MONITORS_MAX).forEach(function(row) {
    var fields = row.split("\t"), block = Number(fields[0])
    if (fields.length >= 3 && fields[1] !== "" && isCount(block) && block <= 1e6) blocks[fields[1]] = block
  })
  return blocks
}

// A monitor's rows: its workspaces that are in use or shown, one empty one to
// grow into, and at least three. `existing` is [{ id, monitor, windows }].
function rowIds(existing, monitor, block, activeId) {
  assert(Array.isArray(existing), "rowIds takes a list")
  assert(isCount(block), "rowIds takes a block")
  var base = block * SLOTS, own = [], guests = []
  existing.forEach(function(ws) {
    if (!isWorkspaceId(ws.id)) return
    if (blockOf(ws.id) === block) {
      if (ws.windows > 0 || ws.id === activeId) own.push(ws.id)
    } else if (ws.monitor === monitor) { if (guests.indexOf(ws.id) === -1) guests.push(ws.id) }
  })
  var last = own.length ? slotOf(Math.max.apply(null, own)) : 0
  var count = Math.min(SLOTS, Math.max(MIN_ROWS, last + 1))
  var ids = []
  for (var i = 1; i <= count; i++) ids.push(base + i)
  ids = ids.concat(guests.sort(function(a, b) { return a - b })).slice(0, ROWS_MAX)
  assert(ids.length >= MIN_ROWS, "rowIds gives the minimum")
  return ids
}

// Left to right, then top to bottom, as the windows sit on screen.
function byPosition(a, b) {
  var p = at(a), q = at(b)
  return p[0] - q[0] || p[1] - q[1]
}
function at(window) {
  var place = window && window.at
  return place && Number.isFinite(place[0]) && Number.isFinite(place[1]) ? place : [0, 0]
}

// First window shown in a row of `columns`, keeping the active one in view.
function firstShown(count, active, columns) {
  assert(isCount(count), "firstShown takes a count")
  assert(active < count || count === 0, "the active window is in the row")
  var first = Math.max(0, Math.min(active - columns + 1, count - columns))
  assert(first === 0 || first + columns <= count, "the row shown is full")
  return first
}

// How far to scroll a list so the span [top, top + size) is in a view.
function scrollTo(top, size, content, view) {
  return clamp(top + size - view, 0, Math.max(0, content - view))
}

function clamp(value, low, high) {
  assert(low <= high, "clamp takes a range")
  return Math.max(low, Math.min(high, value))
}

// What dropping window `from` of a row on slot `to` takes: swaps, signed.
function swaps(from, to, count) {
  assert(count > 0 && count <= WINDOWS_MAX, "swaps takes a filled row")
  assert(isCount(from) && from < count, "swaps starts in the row")
  return clamp(to, 0, count - 1) - from
}

function unread(text, since) {
  if (typeof text !== "string" || text.length > HISTORY_CHARS_MAX) return 0
  var rows
  try { rows = JSON.parse(text || "[]") } catch (error) { return 0 }  // Half-written; the next change reads it again.
  if (!Array.isArray(rows)) return 0
  return rows.filter(function(row) { return row && Number(row.ts) > since }).length
}

// Every widget in the user's bar layout except those the sidebar draws itself.
// `key` tells apart two of the same widget, which a layout may hold.
function hostedEntries(layout, drawn) {
  var out = [], seen = Object.create(null)
  ;["left", "centerBegin", "center", "centerEnd", "right"].forEach(function(section) {
    var entries = layout && Array.isArray(layout[section]) ? layout[section] : []
    entries.forEach(function(entry) {
      var item = typeof entry === "string" ? { id: entry } : entry
      if (!item || typeof item.id !== "string" || item.id === "" || drawn.indexOf(item.id) !== -1) return
      if (out.length === WIDGETS_MAX) return
      seen[item.id] = (seen[item.id] || 0) + 1
      out.push({ key: item.id + "#" + seen[item.id], entry: item })
    })
  })
  return out
}

function entryFor(layout, id) {
  var found = hostedEntries(layout, []).filter(function(item) { return item.entry.id === id })[0]
  return found ? found.entry : { id: id }
}
