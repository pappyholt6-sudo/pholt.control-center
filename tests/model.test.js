const test = require("node:test")
const assert = require("node:assert/strict")
const Model = require("../Model.js")

test("markup in dynamic text is escaped before a shared tooltip", () => {
  const dirty = "<img src='https://example.invalid/tracker'> & \"quote\""
  const safe = Model.escapeMarkup(dirty)
  assert.equal(safe.includes("<"), false)
  assert.equal(safe.includes(">"), false)
  assert.match(safe, /&lt;img/)
  assert.match(safe, /&amp;/)
})

test("hot corner stays off unless the setting explicitly enables it", () => {
  assert.equal(Model.hotCornerOn(undefined), false)
  assert.equal(Model.hotCornerOn(false), false)
  assert.equal(Model.hotCornerOn("off"), false)
  assert.equal(Model.hotCornerOn("on"), true)
  assert.equal(Model.hotCornerOn(true), true)
  assert.equal(Model.presentationMode(undefined), "corner")
  assert.equal(Model.presentationMode("island"), "island")
  assert.equal(Model.presentationMode("nope"), "corner")
})

test("night light and quiet files only accept a boolean flag", () => {
  assert.deepEqual(Model.parseNightStatus('{"enabled":true,"temperature":4000}\n'), { enabled: true })
  assert.equal(Model.parseNightStatus('{"enabled":"yes"}'), null)
  assert.equal(Model.parseNightStatus("<img>"), null)
  assert.deepEqual(Model.parseQuiet('{"dnd":false}\n'), { dnd: false })
  assert.equal(Model.parseQuiet('{"dnd":1}'), null)
  assert.equal(Model.parseQuiet(""), null)
})

test("a facade layout and a bar move stay inside the public command", () => {
  const layout = {
    center: [{ id: "omarchy.clock" }],
    right: [{ id: "pholt.control-center" }]
  }
  const config = Model.layoutDocument(layout)
  assert.equal(config.bar.layout.center[0].id, "omarchy.clock")
  assert.equal(Model.layoutDocument({ bar: { layout: layout } }).bar.layout, layout)
  assert.equal(Model.layoutDocument({ theme: "nope" }), null)
  assert.deepEqual(
    Model.moveCommand("pholt.control-center", "center", 0, "pholt.control-center"),
    ["omarchy", "bar", "move", "pholt.control-center", "--section", "center", "--index", "0"]
  )
  assert.equal(Model.moveCommand("omarchy.clock", "tray", 0, "pholt.control-center")[3], "omarchy.clock")
  assert.equal(Model.moveCommand("omarchy.agents", "center", 0, "pholt.control-center"), null)
  assert.equal(Model.moveCommand("pholt.control-center", "nowhere", 0, "pholt.control-center"), null)
  assert.equal(Model.moveCommand("pholt.control-center", "right", null, "pholt.control-center").includes("--index"), false)
})

test("brightness, memory, and load parsers reject junk and clamp", () => {
  assert.equal(Model.parseBrightness("42\n"), 42)
  assert.equal(Model.parseBrightness("nope\n150%"), 100)
  assert.equal(Model.parseBrightness("<img>"), null)
  const memory = Model.parseMeminfo("MemTotal:       8000000 kB\nMemAvailable:    2000000 kB\n")
  assert.equal(memory.usedKb, 6000000)
  assert.equal(memory.usedFraction, 0.75)
  assert.equal(Model.parseMeminfo("MemTotal: 0 kB"), null)
  assert.equal(Model.parseLoadavg("1.25 0.80 0.50 2/140 100"), 1.25)
  assert.equal(Model.parseLoadavg("not a load"), null)
})

test("agent summary keeps percents and drops markup-shaped ids", () => {
  const raw = JSON.stringify([
    { id: "grok", label: "<img src=x>", percent: 0.49 },
    { id: "codex", label: "720h window", percent: 41 },
    { id: "<script>", label: "nope", percent: 0.2 },
    { id: "grok", label: "again", percent: 0.9 },
    { id: "odd", label: "over", percent: 140 }
  ])
  const rows = Model.parseAgentSummary(raw)
  assert.deepEqual(rows.map((row) => row.id), ["grok", "codex"])
  assert.equal(rows[0].percent, 0.49)
  assert.equal(rows[1].percent, 0.41)
  assert.equal(Model.escapeMarkup(rows[0].label).includes("<"), false)
  assert.deepEqual(Model.parseAgentSummary("not json"), [])
})

test("cover art only accepts http and file urls", () => {
  assert.equal(Model.safeArtUrl("https://example.test/cover.jpg"), "https://example.test/cover.jpg")
  assert.equal(Model.safeArtUrl("file:///tmp/cover.jpg"), "file:///tmp/cover.jpg")
  assert.equal(Model.safeArtUrl("javascript:alert(1)"), "")
  assert.equal(Model.safeArtUrl("<img src=x>"), "")
})

test("keyboard movement stays on the grid", () => {
  const home = Model.homeTargets(null, "grid")
  assert.equal(Model.moveFocus(home, "wifi", 1, 0), "bluetooth")
  assert.equal(Model.moveFocus(home, "bluetooth", 1, 0), "bluetooth")
  assert.equal(Model.moveFocus(home, "wifi", 0, 1), "battery")
  assert.equal(Model.moveFocus(home, "brightness", 0, 1), "volume")
  assert.equal(Model.moveFocus(home, "play", 1, 0), "next")
  assert.equal(Model.moveFocus(home, "play", -1, 0), "previous")
  assert.equal(Model.moveFocus(home, "", 0, 1), "wifi")
  assert.equal(Model.moveFocus(Model.homeTargets(null, "stack"), "wifi", 0, 1), "bluetooth")
})

test("modules can be hidden and reordered without inventing ids", () => {
  assert.equal(Model.toggleModule(null, "bluetooth").includes("bluetooth"), false)
  assert.equal(Model.toggleModule("", "wifi"), "wifi")
  assert.equal(Model.moveModule("wifi,bluetooth,battery", "battery", -1), "wifi,battery,bluetooth")
  assert.equal(Model.moveModule("wifi,bluetooth", "../etc", 1), "wifi,bluetooth")
  assert.equal(Model.modulesValue("wifi,wifi,<img>,battery"), "wifi,battery")
  const rows = Model.layoutRows("wifi,bluetooth,brightness", "grid")
  assert.equal(rows[0].kind, "tiles")
  assert.deepEqual(rows[0].ids, ["wifi", "bluetooth"])
  assert.deepEqual(rows[1], { kind: "block", id: "brightness" })
  assert.equal(Model.layoutRows("wifi,battery", "stack")[1].ids[0], "battery")
})

test("theme and wallpaper lists drop markup and paths outside the wallpaper folders", () => {
  const themes = Model.parseThemeList(JSON.stringify([
    { label: "Catppuccin Latte", current: true },
    { label: "<img src=x>", current: false },
    { label: "a/b", current: false }
  ]))
  assert.deepEqual(themes.map((row) => row.label), ["Catppuccin Latte"])
  const papers = Model.parseWallpaperList(JSON.stringify([
    { label: "Snow", path: "/home/pholt/.local/state/omarchy/current/theme/backgrounds/Snow.jpg" },
    { label: "Nope", path: "/tmp/secret.png" },
    { label: "Slip", path: "/home/pholt/.config/omarchy/backgrounds/../../etc/passwd.png" }
  ]))
  assert.equal(papers.length, 1)
  assert.equal(papers[0].label, "Snow")
})

test("island parks a centered clock and corner puts it back", () => {
  const config = {
    bar: {
      layout: {
        center: [{ id: "omarchy.clock", format: "dddd h:mm AP" }],
        right: [{ id: "pholt.control-center" }],
        tray: []
      }
    }
  }
  const island = Model.islandPlan(config, "pholt.control-center")
  assert.deepEqual(island.park, { section: "center", index: 0 })
  assert.equal(island.moves[0].section, "center")
  assert.equal(island.moves[1].id, "omarchy.clock")
  assert.equal(island.moves[1].section, "tray")
  const back = Model.cornerPlan("pholt.control-center", island.park)
  assert.equal(back[0].id, "omarchy.clock")
  assert.equal(back[0].section, "center")
  assert.equal(back[1].section, "right")
  assert.equal(Model.cornerPlan("pholt.control-center", { section: "../etc", index: 0 }).length, 1)
})

test("removing the island can ask for the clock back once", () => {
  const cmd = Model.clockRestoreCommand({ section: "center", index: 0 }, "/tmp/restore-clock")
  assert.deepEqual(cmd, ["python3", "/tmp/restore-clock", "center", "0"])
  assert.equal(Model.clockRestoreCommand({ section: "../etc", index: 0 }, "/tmp/restore-clock"), null)
  assert.equal(Model.clockRestoreCommand({ section: "center", index: 0 }, ""), null)
  assert.equal(Model.clockRestoreCommand(null, "/tmp/restore-clock"), null)
  assert.equal(Model.claimClockRestore(50000), true)
  assert.equal(Model.claimClockRestore(51000), false)
  assert.equal(Model.claimClockRestore(52000), true)
})

test("a removed island puts the clock back, and a reload leaves it parked", () => {
  const fs = require("node:fs")
  const os = require("node:os")
  const path = require("node:path")
  const { spawnSync } = require("node:child_process")
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "cc-clock-"))
  const config = path.join(dir, "shell.json")
  const log = path.join(dir, "move.log")
  const fake = path.join(dir, "omarchy")
  fs.writeFileSync(fake, "#!/bin/sh\nprintf '%s\\n' \"$*\" >> " + JSON.stringify(log) + "\n")
  fs.chmodSync(fake, 0o755)
  const script = path.join(__dirname, "../bin/restore-clock")
  const clock = { id: "omarchy.clock", format: "dddd h:mm AP", formatAlt: "d MMMM 'W'ww yyyy" }

  const env = { ...process.env, XDG_RUNTIME_DIR: dir, XDG_STATE_HOME: path.join(dir, "state"), HOME: dir }
  function run(attempts) {
    return spawnSync("python3", [script, "center", "0", config, fake, String(attempts)], {
      encoding: "utf8",
      env,
      timeout: 8000
    })
  }

  fs.writeFileSync(config, JSON.stringify({
    bar: { layout: { center: [{ id: "pholt.control-center", presentation: "island" }], tray: [clock] } }
  }))
  assert.equal(run(1).status, 0)
  assert.equal(fs.existsSync(log), false)

  fs.writeFileSync(config, JSON.stringify({ bar: { layout: { center: [], tray: [clock] } } }))
  assert.equal(run(1).status, 0)
  assert.equal(fs.readFileSync(log, "utf8").trim(), "bar move omarchy.clock --section center --index 0")

  fs.writeFileSync(config, JSON.stringify({ bar: { layout: { center: [clock], tray: [] } } }))
  fs.rmSync(log)
  assert.equal(run(1).status, 0)
  assert.equal(fs.existsSync(log), false)

  fs.writeFileSync(config, JSON.stringify({ bar: { layout: { center: [], right: [] } } }))
  assert.equal(spawnSync("python3", [script, "../etc", "0", config, fake, "1"], { encoding: "utf8", env, timeout: 8000 }).status, 0)
  assert.equal(fs.existsSync(log), false)

  const lockDir = path.join(dir, "pholt.control-center")
  const lockFile = path.join(lockDir, "restore-clock.lock")
  assert.equal(fs.statSync(lockDir).isDirectory(), true)
  assert.equal(fs.statSync(lockDir).mode & 0o077, 0)
  assert.equal(fs.statSync(lockFile).isFile(), true)
  assert.equal(fs.statSync(lockFile).mode & 0o777, 0o600)
})

test("a planted lock cannot stall clock restoration", () => {
  const fs = require("node:fs")
  const os = require("node:os")
  const path = require("node:path")
  const { spawn, spawnSync } = require("node:child_process")
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "cc-lock-"))
  const config = path.join(dir, "shell.json")
  const log = path.join(dir, "move.log")
  const fake = path.join(dir, "omarchy")
  const runtime = path.join(dir, "runtime")
  const state = path.join(dir, "state")
  fs.mkdirSync(runtime)
  fs.mkdirSync(state)
  fs.writeFileSync(fake, "#!/bin/sh\nprintf '%s\\n' \"$*\" >> " + JSON.stringify(log) + "\n")
  fs.chmodSync(fake, 0o755)
  const script = path.join(__dirname, "../bin/restore-clock")
  const clock = { id: "omarchy.clock" }
  const env = { ...process.env, XDG_RUNTIME_DIR: runtime, XDG_STATE_HOME: state, HOME: dir }
  fs.writeFileSync(config, JSON.stringify({ bar: { layout: { center: [], tray: [clock] } } }))

  function run() {
    const started = Date.now()
    const result = spawnSync("python3", [script, "center", "0", config, fake, "1"], {
      encoding: "utf8",
      env,
      timeout: 8000
    })
    return { result, elapsed: Date.now() - started }
  }

  const planted = path.join(runtime, "pholt.control-center")
  fs.symlinkSync("/tmp", planted)
  let outcome = run()
  assert.equal(outcome.result.status, 0)
  assert.ok(outcome.elapsed < 4000, String(outcome.elapsed))
  assert.equal(fs.readFileSync(log, "utf8").trim(), "bar move omarchy.clock --section center --index 0")
  assert.equal(fs.existsSync("/tmp/restore-clock.lock"), false)
  const stateLock = path.join(state, "pholt.control-center", "restore-clock.lock")
  assert.equal(fs.statSync(stateLock).isFile(), true)
  fs.rmSync(log)

  fs.rmSync(planted)
  fs.mkdirSync(planted, { mode: 0o700 })
  const fifo = path.join(planted, "restore-clock.lock")
  spawnSync("mkfifo", [fifo])
  fs.writeFileSync(config, JSON.stringify({ bar: { layout: { center: [], tray: [clock] } } }))
  outcome = run()
  assert.equal(outcome.result.status, 0)
  assert.ok(outcome.elapsed < 4000, String(outcome.elapsed))
  assert.equal(fs.readFileSync(log, "utf8").trim(), "bar move omarchy.clock --section center --index 0")
  assert.equal(fs.statSync(fifo).isFile(), true)
  fs.rmSync(log)

  fs.rmSync(fifo)
  const outside = path.join(dir, "outside.fifo")
  spawnSync("mkfifo", [outside])
  fs.symlinkSync(outside, fifo)
  fs.writeFileSync(config, JSON.stringify({ bar: { layout: { center: [], tray: [clock] } } }))
  outcome = run()
  assert.equal(outcome.result.status, 0)
  assert.ok(outcome.elapsed < 4000, String(outcome.elapsed))
  assert.equal(fs.readFileSync(log, "utf8").trim(), "bar move omarchy.clock --section center --index 0")
  assert.equal(fs.lstatSync(fifo).isSymbolicLink(), false)
  assert.equal(fs.statSync(fifo).isFile(), true)
  fs.rmSync(log)

  const ready = path.join(dir, "ready")
  const holder = spawn("python3", ["-c", [
    "import fcntl, os, sys, time",
    "fd = os.open(sys.argv[1], os.O_CREAT | os.O_RDWR, 0o600)",
    "fcntl.flock(fd, fcntl.LOCK_EX)",
    "os.close(os.open(sys.argv[2], os.O_CREAT | os.O_WRONLY, 0o600))",
    "time.sleep(30)"
  ].join("\n"), fifo, ready], { stdio: "ignore" })
  try {
    const readyAt = Date.now()
    while (!fs.existsSync(ready) && Date.now() - readyAt < 2000) {
      spawnSync("sleep", ["0.02"])
    }
    assert.equal(fs.existsSync(ready), true)
    fs.writeFileSync(config, JSON.stringify({ bar: { layout: { center: [], tray: [clock] } } }))
    outcome = run()
    assert.equal(outcome.result.status, 0)
    assert.ok(outcome.elapsed < 6000, String(outcome.elapsed))
    assert.ok(outcome.elapsed >= 1500, String(outcome.elapsed))
    assert.equal(fs.existsSync(log), false)
  } finally {
    holder.kill("SIGKILL")
  }
})

test("settings copy keeps unrelated widget keys and can clear the park", () => {
  const next = Model.nextEntry(
    { id: "pholt.control-center", presentation: "corner", powerbarInstance: "pw" },
    "pholt.control-center",
    { presentation: "island", clockPark: { section: "center", index: 0 } }
  )
  assert.equal(next.powerbarInstance, "pw")
  assert.equal(next.presentation, "island")
  const cleared = Model.nextEntry(next, "pholt.control-center", { presentation: "corner", clockPark: null })
  assert.equal(Object.prototype.hasOwnProperty.call(cleared, "clockPark"), false)
  assert.equal(cleared.presentation, "corner")
})

test("the corner treats the card and the path down from the corner as inside", () => {
  const card = { x: 900, y: 40, width: 360, height: 500 }
  assert.equal(Model.pointerOverCard(1000, 80, card, 1400, 8, 12), true)
  assert.equal(Model.pointerOverCard(1390, 10, card, 1400, 8, 12), true)
  assert.equal(Model.pointerOverCard(100, 100, card, 1400, 8, 12), false)
  assert.equal(Model.pointerInCorner(1396, 2, 1400, 8), true)
  assert.equal(Model.pointerInCorner(1380, 2, 1400, 8), false)
  assert.equal(Model.pointerInCorner(1396, 20, 1400, 8), false)
  assert.equal(Model.pointerHeld(101, 201, 100, 200, 4), true)
  assert.equal(Model.pointerHeld(110, 200, 100, 200, 4), false)
  assert.equal(Model.pointerHeld(100, 200, NaN, 200, 4), false)
})

test("pages pack by height and a drag lands on the chosen index", () => {
  const rows = Model.layoutRows(null, "grid")
  const pages = Model.packPages(rows, 560)
  assert.ok(pages.length >= 2)
  assert.equal(pages.flat().length, rows.length)
  assert.deepEqual(Model.packPages([], 560), [[]])
  const split = Model.packPages([
    { kind: "tiles", ids: ["wifi"] },
    { kind: "block", id: "calendar" }
  ], 100)
  assert.equal(split.length, 2)
  assert.equal(split[1][0].id, "calendar")
  const both = Model.packPages(Model.layoutRows("wifi,sound", "grid"), 560)
  assert.equal(Model.pageIndexFor(both, "volume"), 0)
  assert.equal(Model.pageIndexFor(both, "settings"), -1)
  assert.equal(Model.firstTarget(both[0]), "wifi")
  assert.equal(Model.placeModule("wifi,bluetooth,battery", "battery", 0), "battery,wifi,bluetooth")
  assert.equal(Model.placeModule("wifi,bluetooth,battery", "wifi", 2), "bluetooth,battery,wifi")
  assert.equal(Model.placeModule("wifi,bluetooth", "night", 1), "wifi,night,bluetooth")
  assert.equal(Model.placeModule("wifi", "../etc", 0), "wifi")
  assert.equal(Model.removeModule("wifi,bluetooth", "wifi"), "bluetooth")
  assert.equal(Model.pageFromScrub(0, 100, 3, false), 0)
  assert.equal(Model.pageFromScrub(50, 100, 3, false), 1)
  assert.equal(Model.pageFromScrub(100, 100, 3, false), 2)
  assert.equal(Model.pageFromScrub(0, 100, 3, true), 2)
  assert.equal(Model.cellIndex(10, 10, 2, 40, 20, 6, 4, false), 0)
  assert.equal(Model.cellIndex(50, 10, 2, 40, 20, 6, 4, false), 1)
  assert.equal(Model.cellIndex(10, 30, 2, 40, 20, 6, 4, false), 2)
  const keys = Model.settingsTargets("wifi", "grid").map((row) => row.id)
  assert.equal(keys.includes("text:medium"), true)
  assert.equal(keys.includes("glass"), true)
  assert.equal(keys.includes("frost"), false)
  assert.equal(keys.includes("glass:clear"), false)
  assert.equal(keys.includes("up:wifi"), false)
  assert.equal(keys.includes("down:wifi"), false)
  assert.equal(keys.includes("hide:wifi"), false)
  assert.equal(keys.includes("show:bluetooth"), false)
  assert.equal(keys.includes("chip:wifi"), false)
})

test("a page keeps a drop even past the old budget, and an emptied page goes away", () => {
  assert.equal(Model.modulesValue("wifi|bluetooth,<img>"), "wifi|bluetooth")
  assert.equal(Model.modulesValue("wifi|"), "wifi|")
  assert.equal(Model.modulesValue(""), "")
  assert.equal(Model.modulesValue(null).includes("|"), false)
  assert.deepEqual(Model.shownIds("wifi|bluetooth"), ["wifi", "bluetooth"])
  const parked = Model.homePages("wifi,bluetooth|calendar", "grid", 100)
  assert.equal(parked.length, 2)
  assert.equal(parked[1][0].id, "calendar")
  const piled = Model.moveToPage("wifi,bluetooth,calendar", "calendar", 0, 5, "grid", 100)
  assert.equal(piled, "wifi,bluetooth,calendar|")
  assert.equal(Model.homePages(piled, "grid", 100).length, 1)
  assert.equal(Model.homePages("wifi,bluetooth,calendar", "grid", 100).length, 2)
  assert.equal(Model.moveToPage("wifi,sound|calendar", "calendar", 0, 9, "grid", 100), "wifi,sound,calendar|")
  assert.equal(Model.moveToPage("wifi,bluetooth|sound", "sound", 0, 0, "grid", 50), "sound,wifi,bluetooth|")
  assert.equal(Model.moveToPage("wifi|sound|calendar", "sound", 2, 0, "grid", 100), "wifi|sound,calendar")
  assert.equal(Model.moveToPage("wifi|calendar", "calendar", 0, 1, "grid", 560), "wifi,calendar|")
  assert.equal(Model.moveToPage("wifi|bluetooth", "nope", 0, 0, "grid", 100), "wifi|bluetooth")
  const slots = [
    { id: "wifi", x: 0, y: 0, w: 100, h: 40 },
    { id: "bluetooth", x: 108, y: 0, w: 100, h: 40 },
    { id: "battery", x: 0, y: 48, w: 208, h: 40 }
  ]
  const ontoBluetooth = Model.dropTarget("wifi,bluetooth,battery", "wifi", slots, 150, 10)
  assert.equal(Model.pageInsertAt(slots, "wifi", ontoBluetooth.slot, ontoBluetooth.tail), 1)
  const below = Model.dropTarget("wifi,bluetooth,battery", "wifi", slots, 20, 100)
  assert.equal(Model.pageInsertAt(slots, "wifi", below.slot, below.tail), 2)
  assert.equal(Model.pageInsertAt(slots, "calendar", 0, false), 0)
  assert.equal(Model.pageInsertAt(slots, "calendar", 0, true), 3)
  assert.ok(Model.pageBudget(864, 1, 1) > 560)
  assert.equal(Model.pageBudget(0, 0, 0), Model.pageBudget(864, 1, 1))
  assert.equal(Model.pageBudget(400, 1, 3), 180)
})

test("dragging a home control lands on the widget under the pointer", () => {
  const modules = "wifi,bluetooth,battery"
  const slots = [
    { id: "wifi", x: 0, y: 0, w: 100, h: 40 },
    { id: "bluetooth", x: 108, y: 0, w: 100, h: 40 },
    { id: "battery", x: 0, y: 48, w: 208, h: 40 }
  ]
  const ontoBluetooth = Model.dropTarget(modules, "wifi", slots, 150, 10)
  assert.equal(ontoBluetooth.index, 1)
  assert.equal(ontoBluetooth.tail, false)
  assert.equal(Model.placeModule(modules, "wifi", ontoBluetooth.index), "bluetooth,wifi,battery")
  const ontoWifi = Model.dropTarget(modules, "battery", slots, 20, 10)
  assert.equal(ontoWifi.index, 0)
  assert.equal(Model.placeModule(modules, "battery", ontoWifi.index), "battery,wifi,bluetooth")
  const below = Model.dropTarget(modules, "wifi", slots, 20, 100)
  assert.equal(below.tail, true)
  assert.equal(below.index, 2)
  assert.equal(Model.placeModule(modules, "wifi", below.index), "bluetooth,battery,wifi")
  const stay = Model.dropTarget(modules, "battery", slots, 20, 100)
  assert.equal(stay.index, 2)
  assert.equal(Model.placeModule(modules, "battery", stay.index), modules)
  assert.equal(Model.dropTarget(modules, "nope", slots, 0, 0).index, -1)
  assert.equal(Model.dropTarget("wifi", "wifi", [], 0, 0).index, 0)
})

test("text and box settings fall back to the middle, and glass starts solid", () => {
  assert.equal(Model.textSize("nope"), "medium")
  assert.equal(Model.boxSize("large"), "large")
  assert.equal(Model.transparency(undefined), 0)
  assert.equal(Model.transparency("clear"), 100)
  assert.equal(Model.transparency("regular"), 35)
  assert.equal(Model.transparency("solid"), 0)
  assert.equal(Model.transparency("150"), 100)
  assert.equal(Model.transparency(-4), 0)
  assert.equal(Model.blur(undefined), 0)
  assert.equal(Model.blur("nope"), 0)
  assert.equal(Model.blur(40.6), 41)
  assert.equal(Model.levelFromFraction(1), 100)
  assert.equal(Model.levelFromFraction(0), 0)
  assert.equal(Model.textScale("large") > 1, true)
  assert.equal(Model.boxScale("small") < 1, true)
  assert.equal(Model.washAlpha("clear"), 0.28)
  assert.equal(Model.washAlpha("regular"), 0.28)
  assert.equal(Model.washAlpha("solid"), 0.28)
  assert.equal(Model.washAlpha(undefined), 0.28)
  const clear = Model.panelColor("clear", 0, 0, 0, 0)
  assert.equal(clear.a, 0)
  assert.equal(Model.panelColor("solid", 0, 0, 0, 0).a, 1)
  assert.equal(Math.round(Model.panelColor("regular", 0.1, 0.2, 0.3, 0).a * 100), 65)
  assert.equal(Model.panelColor("regular", 0.1, 0.2, 0.3, 0).r, 0.1)
  assert.equal(Model.panelColor(50, 0, 0, 0, 0).a, 0.5)
  assert.equal(Model.panelColor("clear", 0, 0, 0, 10).a, 0)
  assert.equal(Model.panelColor("solid", 0, 0, 0, 80).a, 1)
  const broken = Model.panelColor("nope", 2, -1, NaN, NaN)
  assert.equal(broken.a, 1)
  assert.equal(broken.r, 1)
  assert.equal(broken.b, 0)
  assert.equal(Model.blurGain(0), 0)
  assert.equal(Model.blurGain(100), 1)
  assert.ok(Model.blurGain(1) > 0.1)
  assert.ok(Model.blurGain(1) < Model.blurGain(50))
  assert.ok(Model.blurGain(50) < 0.6)
  assert.equal(Model.frostOpacity(0), 0)
  assert.ok(Model.frostOpacity(1) > 0.08)
  assert.ok(Model.frostOpacity(1) < 0.2)
  assert.ok(Model.frostOpacity(50) < Model.frostOpacity(100) * 0.6)
  assert.ok(Model.frostOpacity(100) > Model.frostOpacity(10))
  assert.equal(Model.frostBlurMax(0), 0)
  assert.ok(Model.frostBlurMax(1) <= 6)
  assert.ok(Model.frostBlurMax(100) > Model.frostBlurMax(50))
  assert.ok(Model.frostBlurMax(100) > Model.frostBlurMax(10))
  const home = "/home/pholt"
  const picture = home + "/.config/omarchy/themes/cybertruck-snow/backgrounds/Cybertruck-Snow.jpg"
  assert.equal(Model.safeFrostPath(picture, home), true)
  assert.equal(Model.safeFrostPath("/etc/passwd", home), false)
  assert.equal(Model.safeFrostPath(home + "/x.jpg/../../etc/passwd.jpg", home), false)
  assert.equal(Model.safeFrostPath(home + "/pic.png\n.jpg", home), false)
  assert.equal(Model.safeFrostPath(home + "/clip.mp4", home), false)
  assert.equal(Model.fileUrl(home + "/My Wallpaper.jpg", home), "file:///home/pholt/My%20Wallpaper.jpg")
  assert.equal(Model.fileUrl("/etc/passwd", home), "")
  assert.equal(Model.backgroundLink("/home/pholt/.local/state"), "/home/pholt/.local/state/omarchy/current/background")
  assert.equal(Model.backgroundLink("/tmp/../etc"), "")
  const on = Model.blurRuleScript(true)
  assert.equal(on.includes("set_enabled(true)"), true)
  assert.equal(on.includes("^omarchy-keyboard-panel$"), true)
  assert.equal(on.includes("omarchy-keyboard-panel-dismiss"), false)
  const off = Model.blurRuleScript("true; os.execute('rm')")
  assert.equal(off.includes("set_enabled(false)"), true)
  assert.equal(off.includes("os.execute"), false)
})

test("the island holds the pointer from the clock across to the card", () => {
  const island = { x: 700, y: 4, width: 140, height: 36 }
  const card = { x: 580, y: 48, width: 372, height: 400 }
  assert.equal(Model.pointerOverLink(760, 10, island, card, 8), true)
  assert.equal(Model.pointerOverLink(760, 30, island, card, 8), true)
  assert.equal(Model.pointerOverLink(700, 200, island, card, 8), true)
  assert.equal(Model.pointerOverLink(100, 200, island, card, 8), false)
  assert.equal(Model.pointerOverLink(760, 10, island, null, 8), true)
  assert.deepEqual(Model.anchorRect("top", 700, 8, 120, 32, 1536, 864, 40), {
    x: 700, y: 8, width: 120, height: 32
  })
  assert.equal(Model.anchorRect("bottom", 700, 8, 120, 32, 1536, 864, 40).y, 864 - 40 + 8)
})

test("power modes and device lists keep only safe rows", () => {
  const profiles = Model.parsePowerProfiles("performance\t0\nbalanced\t1\nnope name\t0\npower-saver\t0\n")
  assert.deepEqual(profiles.map((row) => row.id), ["performance", "balanced", "power-saver"])
  assert.equal(profiles[1].active, true)
  assert.equal(Model.parsePowerProfiles("Performance\t1").length, 0)
  assert.equal(Model.safeProfileId("balanced"), "balanced")
  assert.equal(Model.safeIface("wlp0s20f3"), "wlp0s20f3")
  assert.equal(Model.safeIface("wlan0;rm"), "")
  assert.equal(Model.safeSsid("My Network"), "My Network")
  assert.equal(Model.safeSsid("bad\nssid"), "")
  assert.equal(Model.fieldText("secret", 128), "secret")
  assert.equal(Model.fieldText("a\nb", 128), "")

  const wifi = Model.sortWifiRows([
    { ssid: "Cafe", signal: 40, connected: false, known: false, secure: true, enterprise: false },
    { ssid: "Home", signal: 10, connected: true, known: true, secure: true, enterprise: false },
    { ssid: "bad\nssid", signal: 90, connected: false, known: false, secure: false, enterprise: false },
    { ssid: "Home", signal: 99, connected: false, known: false, secure: false, enterprise: false }
  ])
  assert.equal(wifi.length, 2)
  assert.equal(wifi[0].ssid, "Home")
  assert.equal(wifi[0].connected, true)
  assert.equal(wifi[0].signal, 10)

  const devices = Model.sortBluetoothRows([
    { address: "aa:bb:cc:dd:ee:ff", name: "soundcore", connected: false, saved: true },
    { address: "11:22:33:44:55:66", name: "00000000-0000-0000-0000-000000000000", connected: false, saved: false },
    { address: "not-a-mac", name: "Nope", connected: false, saved: false },
    { address: "AA:BB:CC:DD:EE:01", name: "Mouse", connected: true, saved: true }
  ])
  assert.equal(devices.length, 2)
  assert.equal(devices[0].name, "Mouse")
  assert.equal(devices[0].connected, true)
  assert.equal(devices[1].address, "aa:bb:cc:dd:ee:ff")
  assert.deepEqual(Model.linkTargets(1).map((row) => row.id), ["back", "radio", "choice:0"])
})

test("a month grid starts on the locale's first day and pads to weeks", () => {
  const grid = Model.monthGrid(2026, 11, 7)
  assert.equal(grid.cells[0].inMonth, false)
  assert.equal(grid.cells.filter((cell) => cell.inMonth).length, 31)
  assert.equal(grid.cells.length % 7, 0)
  assert.deepEqual(Model.shiftMonth(2026, 11, 1), { year: 2027, month: 0 })
  assert.equal(Model.weekStartFromQt(7), 0)
  assert.equal(Model.weekStartFromQt(1), 1)
})
