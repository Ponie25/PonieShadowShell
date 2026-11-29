import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

ShellRoot {
    id: root
    property var cfg: ({ widgets: {}, clock: {}, dock: {}, lock: {} })
    property string cfgText: ""
    property string wallpaper: ""
    property bool locked: false
    readonly property string home: Quickshell.env("HOME")
    // the screen the shell lives on (Settings > System > Screen > Main screen)
    // the widgets' screen (Settings > Monitors > Widgets on: the main one unless you chose another)
    readonly property var scr: Mon.widgetScreen
    readonly property int sw: scr ? scr.width : 1920
    readonly property int sh: scr ? scr.height : 1080
    readonly property string placement: cfg.clock && cfg.clock.placement ? cfg.clock.placement : "draggable"

    function wc(id) { return cfg.widgets && cfg.widgets[id] ? cfg.widgets[id] : ({}) }
    function on(id) { return wc(id).enabled === true }
    function savePos(id, x, y) {
        Quickshell.execDetached([home + "/.local/bin/desktop-set", "pos", id, String(x), String(y)])
    }

    // ---------------- widget editor ----------------
    readonly property bool editing: cfg.editing === true
    // every widget there is (one frame each in Edit mode); free = free width and height instead of scaling
    readonly property var allWidgets: [
        { id: "visualizer", name: "Visualizer", icon: "\udb85\udc7d", free: true,
          styles: [["bars", "Bars"], ["mirror", "Mirror"], ["wave", "Wave"], ["dots", "Dots"], ["liquid", "Liquid"], ["orb", "Orb"]],
          optKey: "color", opts: [["accent", "Theme color"], ["gradient", "Gradient"], ["rainbow", "Rainbow"], ["mono", "White / black"]], optDefault: "accent" },
        { id: "clock", name: "Clock", icon: "\uf017", styles: [["expressive", "Expressive"], ["stacked", "Stacked"], ["shape", "Shape"], ["analog", "Analog"]],
          optKey: "font", opts: [["default", "Font: Default"], ["bebas", "Bebas Neue"], ["orbitron", "Orbitron"], ["outfit", "Outfit"],
                                 ["grotesk", "Space Grotesk"], ["unbounded", "Unbounded"], ["shoulders", "Big Shoulders"]], optDefault: "default" },
        { id: "media", name: "Music", icon: "\uf001", card: true },
        { id: "weather", name: "Weather", icon: "\uf0c2", card: true },
        { id: "calendar", name: "Calendar", icon: "\uf073", card: true },
        { id: "usercard", name: "User", icon: "\uf007", card: true },
        { id: "resources", name: "CPU & RAM", icon: "\uf2db", card: true },
        { id: "battery", name: "Battery", icon: "\uf240", card: true },
        { id: "todo", name: "To-do", icon: "\uf14a", card: true },
        { id: "focus", name: "Focus", icon: "\uf017", card: true },
        { id: "notes", name: "Note", icon: "\uf249", card: true },
        { id: "gauge", name: "Gauge", icon: "\uf4bc", card: true,
          styles: [["water", "Water"], ["pentagon", "Pentagon"], ["cookie", "Cookie"], ["flower", "Flower"], ["clover", "Clover"], ["hexagon", "Hexagon"], ["sun", "Sun"], ["circle", "Circle"]],
          optKey: "metric", opts: [["cpu", "CPU"], ["ram", "RAM"], ["gpu", "GPU"], ["temp", "CPU heat"], ["battery", "Battery"]], optDefault: "cpu" },
        { id: "sky", name: "Sky", icon: "\uf0c2", card: true },
        { id: "nowring", name: "Now playing", icon: "\uf001", card: true },
        { id: "player", name: "Player", icon: "\uf144", card: true },
        { id: "playpill", name: "Play button", icon: "\uf04b", card: true },
        { id: "lyrics", name: "Lyrics", icon: "\uf075", card: true },
        { id: "storage", name: "Storage", icon: "\uf0a0", card: true },
        { id: "trio", name: "CPU · GPU · RAM", icon: "\uf2db", card: true },
        { id: "forecast", name: "Forecast", icon: "\uf0c2", card: true },
        { id: "wpills", name: "Weather pills", icon: "\uf0c2", card: true },
        { id: "progress", name: "Progress", icon: "\uf252", card: true },
        { id: "music", name: "Music card", icon: "\uf001", card: true },
        { id: "datepill", name: "Date & time", icon: "\uf017", card: true },
        { id: "date", name: "Date", icon: "\uf073", card: true,
          styles: [["flower", "Flower"], ["cookie", "Cookie"], ["clover", "Clover"], ["sun", "Sun"], ["square", "Square"], ["circle", "Circle"]] }
    ]
    // V4.93: widgets that were nearly the same are one widget with styles now (its style is which of them shows):
    // [style, widget, name]. A widget of a family that was on stays on; changing the style swaps it in place.
    readonly property var families: ({
        media: [["card", "media", "Card"], ["big", "music", "Big card"], ["ring", "nowring", "Ring"], ["player", "player", "Player"], ["button", "playpill", "Button"]],
        weather: [["card", "weather", "Card"], ["sky", "sky", "Sky"], ["forecast", "forecast", "Forecast"], ["pills", "wpills", "Pills"]],
        resources: [["bars", "resources", "Bars"], ["rings", "trio", "Rings"]],
        date: [["flower", "date", "Flower"], ["cookie", "date", "Cookie"], ["clover", "date", "Clover"], ["sun", "date", "Sun"], ["square", "date", "Square"],
               ["circle", "date", "Circle"], ["pill", "datepill", "Pill"]]
    })
    function famOf(id) { for (const k in families) for (let i = 0; i < families[k].length; i++) if (families[k][i][1] === id || k === id) return k; return "" }
    function rawInfo(id) { for (let i = 0; i < allWidgets.length; i++) if (allWidgets[i].id === id) return allWidgets[i]; return null }
    function famEntry(k, name, icon) { return { id: k, name: name, icon: icon, card: true, styles: families[k].map(function(f) { return [f[0], f[2]] }) } }
    // what the editor's list offers (15 instead of 23)
    readonly property var catalog: [rawInfo("visualizer"), rawInfo("clock"), famEntry("media", "Music", "\uf001"), rawInfo("lyrics"),
        famEntry("weather", "Weather", "\uf0c2"), rawInfo("calendar"), famEntry("date", "Date", "\uf073"), famEntry("resources", "System", "\uf2db"),
        rawInfo("gauge"), rawInfo("progress"), rawInfo("storage"), rawInfo("battery"), rawInfo("todo"), rawInfo("focus"), rawInfo("notes"), rawInfo("usercard")]
    // what a widget is in the editor (a member of a family: the family, with its styles)
    function infoOf(id) { const f = famOf(id); if (f !== "") return catalog.filter(function(c) { return c.id === f })[0]; return rawInfo(id) }
    // the widget of a family that is on ("" when none)
    function memberOn(k) { const l = families[k] || []; for (let i = 0; i < l.length; i++) if (on(l[i][1])) return l[i][1]; return "" }
    property var wins: ({})
    function reg(id, w) { const n = Object.assign({}, wins); n[id] = w; wins = n }
    function unreg(id) { if (!wins[id]) return; const n = Object.assign({}, wins); delete n[id]; wins = n }
    function ds(args) { Quickshell.execDetached([home + "/.local/bin/desktop-set"].concat(args.map(function(a) { return String(a) }))) }
    function enabledOf(id) { return id === "clock" ? !!(cfg.clock && cfg.clock.enabled === true) : (families[id] ? memberOn(id) !== "" : on(id)) }
    function styleOf(id) {
        const f = famOf(id)
        if (f !== "") {
            const mid = families[id] ? memberOn(id) : id
            if (mid !== "date") { const m = families[f].filter(function(x) { return x[1] === mid })[0]; return m ? m[0] : families[f][0][0] }
            id = "date"                 // the date: its shape is its own style
        }
        const w = wins[id]
        if (w && w.sty) return w.sty
        if (id !== "clock" && wc(id).style) return wc(id).style
        return id === "clock" ? (cfg.clock && cfg.clock.style ? cfg.clock.style : "expressive") : (id === "visualizer" ? "bars" : (id === "gauge" ? "pentagon" : (id === "date" ? "flower" : "")))
    }
    // the second choice of a widget (visualizer color, clock font)
    function optOf(id, key, dflt) {
        const w = wins[id]
        if (id === "clock") return cfg.clock && cfg.clock[key] ? cfg.clock[key] : dflt
        if (w && key === "color" && w.vcolor) return w.vcolor
        return wc(id)[key] ? wc(id)[key] : dflt
    }
    function setOpt(id, key, v) {
        const w = wins[id]
        if (w && key === "color") w.vcolor = v
        patch(id, (function() { const o = {}; o[key] = v; return o })())
        wset(id, key, v)
    }
    // optimistic local change, the file follows a moment later
    function patch(id, obj) {
        const c = JSON.parse(JSON.stringify(cfg))
        if (id === "clock") c.clock = Object.assign(c.clock || {}, obj)
        else { c.widgets = c.widgets || {}; c.widgets[id] = Object.assign(c.widgets[id] || {}, obj) }
        cfg = c
    }
    function saveGeom(id) {
        const w = wins[id]
        if (!w) return
        const free = id === "visualizer"
        patch(id, free ? { x: Math.round(w.px), y: Math.round(w.py), w: Math.round(w.fw), h: Math.round(w.fh) }
                       : { x: Math.round(w.px), y: Math.round(w.py), scale: Math.round(w.sc * 1000) / 1000 })
        ds(["geom", id, Math.round(w.px), Math.round(w.py), free ? "-" : (Math.round(w.sc * 1000) / 1000), free ? Math.round(w.fw) : "-", free ? Math.round(w.fh) : "-"])
    }
    function wset(id, key, val) { ds(["wset", id, key, val]) }
    function setStyle(id, v) {
        // a family: the widget of that style takes the place of the one that was there; its id comes back
        const f = famOf(id)
        if (f !== "") {
            const to = families[f].filter(function(x) { return x[0] === v })[0]
            if (!to) return id
            const cur = families[id] ? memberOn(id) : id
            if (to[1] !== cur && cur !== "") {
                const cw = wins[cur], g = wc(cur)
                const x = cw ? Math.round(cw.px) : g.x, y = cw ? Math.round(cw.py) : g.y
                removeWidget(cur, true)
                patch(to[1], { enabled: true, x: x, y: y })
                ds(["widget", to[1], "on"])
                if (x !== undefined) ds(["geom", to[1], x, y])
            } else if (cur === "") addWidget(to[1], true)
            if (to[1] === "date") { const dw = wins.date; if (dw) dw.sty = v; patch("date", { style: v }); wset("date", "style", v) }
            return to[1]
        }
        const w = wins[id]
        if (w) w.sty = v
        if (id === "clock") { patch("clock", { style: v }); ds(["clock", "style", v]) }
        else { patch(id, { style: v }); wset(id, "style", v) }
        return id
    }
    // raw: that very widget (a family's key is also the id of one of its widgets: "media", "weather", "resources",
    // "date"; without raw that one called itself without end and no widget of those families could be added)
    function addWidget(id, raw) {
        if (!raw && families[id]) { if (memberOn(id) === "") addWidget(families[id][0][1], true); return }
        const w = wins[id]
        let geo = {}
        if (w && id !== "visualizer" && !(id === "clock" ? (cfg.clock && cfg.clock.x !== undefined) : (wc(id).x !== undefined))) {
            // a new widget lands in the middle of the screen
            geo = { x: Math.round((sw - w.dispW) / 2), y: Math.round((sh - w.dispH) / 2) }
        }
        if (id === "clock") { patch("clock", Object.assign({ enabled: true, placement: "draggable" }, geo)); ds(["clock", "enabled", "on"]) }
        else { patch(id, Object.assign({ enabled: true }, geo)); ds(["widget", id, "on"]) }
        if (geo.x !== undefined) ds(["geom", id, geo.x, geo.y])
    }
    function removeWidget(id, raw) {
        if (!raw && families[id]) { families[id].forEach(function(m) { if (on(m[1])) removeWidget(m[1], true) }); return }
        if (id === "clock") { patch("clock", { enabled: false }); ds(["clock", "enabled", "off"]) }
        else { patch(id, { enabled: false }); ds(["widget", id, "off"]) }
    }
    function resetWidget(id) {
        const w = wins[id]
        ds(["reset-widget", id])
        if (w) { w.sc = 1; w.op = 1; w.bgv = 1; w.flp = false; w.px = w.defX; w.py = w.defY; w.fw = w.defW; w.fh = w.defH }
    }
    function resetAll() { ds(["reset-pos"]) }
    function finishEditing() { const c = JSON.parse(JSON.stringify(cfg)); c.editing = false; cfg = c; editSec = ""; ds(["edit", "off"]) }
    // V4.89: Edit mode on one of its tabs (the dock's menu: Edit dock, Add apps, Icons): "dock", "dock-add", "icons"
    property string editSec: ""
    function startEditing(sec) {
        editSec = ""; editSec = sec || ""
        if (!editing) { const c = JSON.parse(JSON.stringify(cfg)); c.editing = true; cfg = c; ds(["edit", "on"]) }
    }
    // desktop-set edit on TAB (Settings > Interface: Dock, Icons): the same, from outside
    readonly property string editTab: cfg.editTab || ""
    onEditingChanged: if (editing && editTab !== "") { editSec = ""; editSec = editTab }
    onEditTabChanged: if (editing && editTab !== "") { editSec = ""; editSec = editTab }
    readonly property var dockRef: dockObj
    // how app icons look (Edit mode > Icons): the icon pack goes to Icons, the rest to the dock
    readonly property var iconCfg: cfg.icons ? cfg.icons : ({})
    Binding { target: Icons; property: "theme"; value: root.iconCfg.theme || "" }

    // V4.96: desktop.json, the flat / lite flags and the theme color are read inside the shell (inotify, plus a slow
    // re-read); before, a bash, a cat and a sed were started every 10 seconds and on every change
    function applyCfg(t) {
        if (t.trim().length === 0 || t === root.cfgText) return
        try {
            const j = JSON.parse(t)
            root.cfgText = t
            root.cfg = j
            Look.blur = j.widgetBlur !== false
            Look.widgetAlpha = j.widgetOpacity !== undefined ? Math.max(0.2, Math.min(1, Number(j.widgetOpacity))) : 1
            // one widget style now: Google (Material You cards in your theme color)
            Look.theme = "google"
            Look.fps = j.fps !== undefined ? Math.max(0, Number(j.fps)) : 30   // V4.95: 30 by default (the slow decorative turns look the same, half the redraws)
            Look.adapt = j.widgetAdapt !== false
        } catch (e) { }
    }
    // a flag file there or not (rice-effects writes them): no program needed to look
    FileView { id: flatF; path: root.home + "/.cache/rice/flat"; printErrors: false; watchChanges: true
        onFileChanged: reload(); onLoaded: root.flatFile = true; onLoadFailed: root.flatFile = false }
    // no blur and no transparency: Lite / gaming mode (the flag file), or Minimal mode with solid windows
    property bool flatFile: false
    property bool minSolid: false
    Binding { target: Look; property: "flat"; value: root.flatFile || root.minSolid }
    FileView { id: liteF; path: root.home + "/.cache/rice/lite"; printErrors: false; watchChanges: true
        onFileChanged: reload(); onLoaded: if (!Look.lite) Look.lite = true; onLoadFailed: if (Look.lite) Look.lite = false }
    Trigger {
        path: Wm.niri ? root.home + "/.config/niri/config.kdl" : ""
        every: 10000
        onContent: panelMotionRefresh.restart()
    }
    Timer {
        id: panelMotionRefresh
        interval: 60
        onTriggered: {
            if (panelMotionProc.running) restart()
            else panelMotionProc.running = true
        }
    }
    Process {
        id: panelMotionProc
        command: [root.home + "/.local/bin/rice-niri", "panel-motion"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { Look.panelMotion = JSON.parse(text) } catch (_) { }
            }
        }
    }
    // V4.92: the theme color is taken the moment the new wallpaper's colors are written (it was read every 10 s with
    // the rest, so the colors came long after the wallpaper); it flows in (Look.qml)
    function setAccent(ac) {
        if (!/^#[0-9a-fA-F]{6}$/.test(ac)) return
        root.wallAccent = ac.toLowerCase()
        root.pushAccent()
        // a new wallpaper puts its own border colors on: while a song plays they go back to the cover's
        if (Vibe.active) vibeBorder.restart()
        Look.accentReady = true
    }
    // V6.10 Vibe: while music plays (and Vibe > Colors from the cover is on) the cover's color is the accent of the
    // whole shell; the wallpaper's comes back after it. It flows in either way (Look.qml)
    property string wallAccent: ""
    function pushAccent() {
        const want = Vibe.active ? Vibe.tint.toString() : root.wallAccent
        if (want !== "" && Look.accent.toString() !== want) Look.accent = want
    }
    Connections { target: Vibe; function onActiveChanged() { root.pushAccent(); vibeBorder.restart() } function onTintChanged() { root.pushAccent(); vibeBorder.restart() }
        function onBordersChanged() { vibeBorder.restart() } }
    // the window borders follow (Hyprland; rice-vibe leaves them alone when you picked your own); once per song
    property bool borderVibed: false
    Timer {
        id: vibeBorder
        interval: 900
        onTriggered: {
            const on = Vibe.active && Vibe.borders
            if (on) {
                root.borderVibed = true
                Quickshell.execDetached(["bash", "-c", "\"$HOME/.local/bin/rice-vibe\" border \"$1\" \"$2\"", "_", Vibe.tint.toString(), Vibe.tint2.toString()])
            } else if (root.borderVibed) {
                root.borderVibed = false
                Quickshell.execDetached(["bash", "-c", "\"$HOME/.local/bin/rice-vibe\" border reset"])
            }
        }
    }
    // after a restart in the middle of a song the borders may still have its colors: they go back, unless music plays
    Timer { interval: 6000; running: true; onTriggered: if (!Vibe.active) Quickshell.execDetached(["bash", "-c", "\"$HOME/.local/bin/rice-vibe\" border reset --if-set"]) }
    Trigger { path: root.home + "/.config/rice/vibe.json"; every: 4000
        onContent: function(t) { let j = {}; try { j = t.trim() !== "" ? JSON.parse(t) : {} } catch (e) { j = {} } Vibe.apply(j) } }
    // Settings > Vibe > Try: "1764100000 rain" shows that on the desktop for a minute
    Trigger { name: "vibe-try"; every: 2000
        onFired: function(line) { const w = line.trim().split(/\s+/).pop(); if (["rain", "snow", "storm", "fog", "petals", "fireflies"].indexOf(w) >= 0) { Vibe.tryWeather = w; vibeTry.restart() } } }
    Timer { id: vibeTry; interval: 60000; onTriggered: Vibe.tryWeather = "" }
    // the weather outside for Vibe > Weather on the desktop: rice-weather keeps it for 30 minutes and never asks
    // anything without a place set (Settings > Language & region)
    Process {
        id: vibeSky
        command: ["bash", "-c", "\"$HOME/.local/bin/rice-weather\" json 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: { try { Vibe.sky = Vibe.skyOf(JSON.parse(text).cond) } catch (e) { } } }
    }
    Timer { interval: 15 * 60000; repeat: true; triggeredOnStart: true; running: Vibe.weather && Vibe.weatherMode === "live"; onTriggered: if (!vibeSky.running) vibeSky.running = true }
    Trigger { path: root.home + "/.config/waybar/colors.css"; every: 2000
        onContent: function(t) { const r = /@define-color accent *(#[0-9a-fA-F]{6})/.exec(t); if (r) root.setAccent(r[1]) } }
    // desktop.json is read as soon as it changes (no more starting a program 5 times a second to look at it);
    // the flags (flat, lite) and the accent color every 3 seconds
    // V4.98 Minimal mode (rice-minimal): square corners and plain frames
    Trigger { path: root.home + "/.config/rice/minimal.json"; every: 3000
        onContent: function(t) {
            let j = {}
            try { j = JSON.parse(t) } catch (e) { j = {} }
            Look.sq = j.on === true
            Look.frame = j.frame === "single" || j.frame === "thin" ? j.frame : "double"
            root.minSolid = j.on === true && j.solid === true && (j.v || 1) >= 2
        } }
    Trigger { path: root.home + "/.config/rice/desktop.json"; every: 1500
        onContent: function(t) { root.applyCfg(t) } }
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: { flatF.reload(); liteF.reload() }
    }

    // wavy progress (Settings > Appearance > Components keeps it in settings-app.json)
    Trigger {
        path: root.home + "/.config/rice/settings-app.json"
        every: 4000
        onContent: function(t) {
            let j = {}
            try { j = t.trim() !== "" ? JSON.parse(t) || {} : {} } catch (e) { j = {} }
            Look.applyComponents(j)
            // the language from Settings > System > Languages
            Tr.lang = (typeof j.lang === "string" && /^[a-zA-Z-]{2,6}$/.test(j.lang)) ? j.lang : "en"
        }
    }
    // shell shadows (rice-shadows)
    Trigger {
        path: root.home + "/.config/rice/shadows.json"
        every: 4000
        onContent: function(t) {
            let j = {}
            try { j = t.trim() !== "" ? JSON.parse(t) : {} } catch (e) { j = {} }
            Look.shadowsAll = j.enabled !== false
            Look.shadowBar = j.bar !== false
            Look.shadowPanels = j.panels !== false
            Look.shadowWidgets = j.widgets !== false
            Look.shadowNotif = j.notifications !== false
            Look.shadowSize = j.size !== undefined ? j.size : 18
            Look.shadowStrength = (j.strength !== undefined ? j.strength : 45) / 100
        }
    }

    // the wallpaper comes from the file the wallpaper tools write (inotify: instantly, no process); the awww
    // query is only a safety net for a wallpaper set by something other than this shell
    Trigger { path: root.home + "/.cache/hyprquickpaper-current"; every: 30000
        onContent: function(t) { const w = t.trim(); if (w !== "" && w !== root.wallpaper) root.wallpaper = w } }
    Process {
        id: wpProc
        command: ["bash", "-c", "w=$(awww query 2>/dev/null | grep -o 'image: .*' | head -1 | sed 's/^image: //'); [ -z \"$w\" ] && w=$(cat \"$HOME/.cache/hyprquickpaper-current\" 2>/dev/null); echo \"$w\""]
        stdout: StdioCollector { onStreamFinished: root.wallpaper = text.trim() }
    }
    Timer {
        interval: 180000     // V4.96: 3 minutes (the file above tells at once; this is only for other wallpaper tools)
        running: Look.adapt || Wm.niri || !!(root.placement !== "draggable" && root.cfg.clock && root.cfg.clock.enabled === true)
        repeat: true
        triggeredOnStart: true
        onTriggered: { if (!wpProc.running) wpProc.running = true }
    }

    Process {
        id: lockProc
        command: ["bash", "-c", "{ pgrep -x hyprlock >/dev/null || [ -e \"$HOME/.cache/rice/lock-active\" ]; } && echo 1 || echo 0"]
        stdout: StdioCollector { onStreamFinished: root.locked = text.trim() === "1" }
    }
    Timer {
        interval: 2000
        running: !!(root.cfg.clock && root.cfg.clock.onlyLocked === true)
        repeat: true
        triggeredOnStart: true
        onTriggered: { if (!lockProc.running) lockProc.running = true }
    }

    // ---- auto-hide (Settings > Desktop): widgets fade out while windows are open on this screen
    readonly property bool autoHide: cfg.autoHide === true || Look.lite
    property bool busy: false
    readonly property bool hideWidgets: autoHide && busy && !editing && !locked
    Binding { target: Look; property: "covered"; value: root.busy && !root.editing && !root.locked }
    Process {
        id: busyProc
        command: ["bash", "-c", "exec \"$HOME/.local/bin/rice-busy\" \"$1\"", "_", root.scr ? root.scr.name : ""]
        // always on (it only listens to the window manager's events): auto-hide and the widgets' motion use it
        running: true
        stdout: SplitParser { onRead: function(line) { root.busy = line.trim() === "1" } }
        onRunningChanged: if (!running) root.busy = false
    }

    // ---- the desktop menu (right-click the desktop). Made before the widgets, so they stay on top of its catcher
    DeskMenu { editing: root.editing }

    // ---- clock
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: !!(root.cfg.clock && root.cfg.clock.enabled === true && (root.cfg.clock.onlyLocked !== true || root.locked || root.editing))
        WidgetWindow {
            id: clockWin
            wid: "clock"
            wc: root.placement === "draggable" ? (root.cfg.clock ? root.cfg.clock : ({})) : ({})
            draggable: root.placement === "draggable"
            editing: root.editing
            hidden: root.hideWidgets
            active: !!(root.cfg.clock && root.cfg.clock.enabled === true && (root.cfg.clock.onlyLocked !== true || root.locked || root.editing))
            bw: root.sw
            bh: root.sh
            cw: clk.natW
            ch: clk.natH
            // never moved: in the middle, a little above the center of the screen
            defX: root.placement === "draggable" || clk.fx < 0 ? Math.round((root.sw - cw) / 2) : Math.round(Math.max(30, Math.min(root.sw - cw - 30, clk.fx * root.sw - cw / 2)))
            defY: root.placement === "draggable" || clk.fy < 0 ? Math.round(root.sh * 0.23) : Math.round(Math.max(60, Math.min(root.sh - ch - 30, clk.fy * root.sh - ch / 2)))
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg("clock", clockWin)
            Component.onDestruction: root.unreg(wid)
            ClockWidget {
                id: clk
                anchors.fill: parent
                clockStyle: clockWin.sty !== "" ? clockWin.sty : (root.cfg.clock && root.cfg.clock.style ? root.cfg.clock.style : "expressive")
                mode: root.placement
                wallpaper: root.wallpaper
                bw: root.sw
                bh: root.sh
                pal: clockWin.pal
                fontKey: root.cfg.clock && root.cfg.clock.font ? root.cfg.clock.font : "default"
            }
        }
    }

    // ---- widgets (positions, sizes and looks come from the widget editor)
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("weather")
        WidgetWindow {
            id: weatherWin
            wid: "weather"; wc: root.wc("weather"); active: root.on("weather"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 300; ch: 120; defX: 40; defY: 370
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, weatherWin)
            Component.onDestruction: root.unreg(wid)
            WeatherWidget { anchors.fill: parent; pal: weatherWin.pal; running: root.on("weather") && !root.hideWidgets; bg: weatherWin.bgv }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("media")
        WidgetWindow {
            id: mediaWin
            wid: "media"; wc: root.wc("media"); active: root.on("media"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 400; ch: 120; defX: root.sw - 440; defY: 60
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, mediaWin)
            Component.onDestruction: root.unreg(wid)
            MediaWidget { anchors.fill: parent; pal: mediaWin.pal; bg: mediaWin.bgv; running: root.on("media") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("calendar")
        WidgetWindow {
            id: calWin
            wid: "calendar"; wc: root.wc("calendar"); active: root.on("calendar"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 340; ch: 340; defX: root.sw - 380; defY: 200
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, calWin)
            Component.onDestruction: root.unreg(wid)
            CalendarWidget { anchors.fill: parent; pal: calWin.pal; bg: calWin.bgv }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("usercard")
        WidgetWindow {
            id: userWin
            wid: "usercard"; wc: root.wc("usercard"); active: root.on("usercard"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 340; ch: 120; defX: root.sw - 380; defY: 560
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, userWin)
            Component.onDestruction: root.unreg(wid)
            UserCard { anchors.fill: parent; pal: userWin.pal; bg: userWin.bgv }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("resources")
        WidgetWindow {
            id: resWin
            wid: "resources"; wc: root.wc("resources"); active: root.on("resources"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 160; ch: 380; defX: 40; defY: root.sh - 440
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, resWin)
            Component.onDestruction: root.unreg(wid)
            ResourcesWidget { anchors.fill: parent; pal: resWin.pal; running: root.on("resources") && !root.hideWidgets; bg: resWin.bgv }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("battery")
        WidgetWindow {
            id: batWin
            wid: "battery"; wc: root.wc("battery"); active: root.on("battery"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 280; ch: 110; defX: 40; defY: 520
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, batWin)
            Component.onDestruction: root.unreg(wid)
            BatteryWidget { anchors.fill: parent; pal: batWin.pal; running: root.on("battery") && !root.hideWidgets; bg: batWin.bgv }
        }
    }
    // to-do list, focus timer, note (click them to type)
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("todo")
        WidgetWindow {
            id: todoWin
            wid: "todo"; wc: root.wc("todo"); active: root.on("todo"); editing: root.editing; hidden: root.hideWidgets; keys: true; typing: todoW.typing
            bw: root.sw; bh: root.sh; cw: 330; ch: 390; defX: 440; defY: 200
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, todoWin)
            Component.onDestruction: root.unreg(wid)
            TodoWidget { id: todoW; anchors.fill: parent; pal: todoWin.pal; running: root.on("todo") && !root.hideWidgets; bg: todoWin.bgv }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("focus")
        WidgetWindow {
            id: focusWin
            wid: "focus"; wc: root.wc("focus"); active: root.on("focus"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 260; ch: 300; defX: 800; defY: 200
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, focusWin)
            Component.onDestruction: root.unreg(wid)
            FocusWidget {
                anchors.fill: parent; pal: focusWin.pal; bg: focusWin.bgv
                focusMin: root.wc("focus").focus !== undefined ? root.wc("focus").focus : 25
                onSetFocus: function(m) { root.patch("focus", { focus: m }); root.wset("focus", "focus", m) }
            }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("notes")
        WidgetWindow {
            id: notesWin
            wid: "notes"; wc: root.wc("notes"); active: root.on("notes"); editing: root.editing; hidden: root.hideWidgets; keys: true; typing: notesW.typing
            bw: root.sw; bh: root.sh; cw: 300; ch: 260; defX: 800; defY: 540
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, notesWin)
            Component.onDestruction: root.unreg(wid)
            NotesWidget { id: notesW; anchors.fill: parent; pal: notesWin.pal; bg: notesWin.bgv }
        }
    }
    // audio visualizer: see-through, at the bottom of the screen by default, never takes clicks
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("gauge")
        WidgetWindow {
            id: gaugeWin
            wid: "gauge"; wc: root.wc("gauge"); active: root.on("gauge"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 220; ch: 220; defX: 40; defY: 140
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, gaugeWin)
            Component.onDestruction: root.unreg(wid)
            GaugeWidget { anchors.fill: parent; pal: gaugeWin.pal; bg: gaugeWin.bgv; running: root.on("gauge") && !root.hideWidgets
                shape: gaugeWin.sty !== "" ? gaugeWin.sty : (root.wc("gauge").style || "pentagon")
                metric: root.optOf("gauge", "metric", "cpu") }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("date")
        WidgetWindow {
            id: dateWin
            wid: "date"; wc: root.wc("date"); active: root.on("date"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 190; ch: 190; defX: 290; defY: 140
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, dateWin)
            Component.onDestruction: root.unreg(wid)
            DateWidget { anchors.fill: parent; pal: dateWin.pal; bg: dateWin.bgv; running: root.on("date") && !root.hideWidgets
                shape: dateWin.sty !== "" ? dateWin.sty : (root.wc("date").style || "flower") }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("sky")
        WidgetWindow {
            id: skyWin
            wid: "sky"; wc: root.wc("sky"); active: root.on("sky"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 220; ch: 220; defX: 40; defY: 60
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, skyWin)
            Component.onDestruction: root.unreg(wid)
            SkyWidget { anchors.fill: parent; pal: skyWin.pal; bg: skyWin.bgv; running: root.on("sky") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("nowring")
        WidgetWindow {
            id: nowringWin
            wid: "nowring"; wc: root.wc("nowring"); active: root.on("nowring"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 210; ch: 210; defX: 380; defY: 380
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, nowringWin)
            Component.onDestruction: root.unreg(wid)
            NowRingWidget { anchors.fill: parent; pal: nowringWin.pal; bg: nowringWin.bgv; running: root.on("nowring") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("player")
        WidgetWindow {
            id: playerWin
            wid: "player"; wc: root.wc("player"); active: root.on("player"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 320; ch: 380; defX: root.sw - 360; defY: root.sh - 470
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, playerWin)
            Component.onDestruction: root.unreg(wid)
            PlayerWidget { anchors.fill: parent; pal: playerWin.pal; bg: playerWin.bgv; running: root.on("player") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("playpill")
        WidgetWindow {
            id: playpillWin
            wid: "playpill"; wc: root.wc("playpill"); active: root.on("playpill"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 430; ch: 150; defX: 440; defY: root.sh - 240
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, playpillWin)
            Component.onDestruction: root.unreg(wid)
            PlayPillWidget { anchors.fill: parent; pal: playpillWin.pal; bg: playpillWin.bgv; running: root.on("playpill") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("lyrics")
        WidgetWindow {
            id: lyricsWin
            wid: "lyrics"; wc: root.wc("lyrics"); active: root.on("lyrics"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 320; ch: 320; defX: 40; defY: root.sh - 420
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, lyricsWin)
            Component.onDestruction: root.unreg(wid)
            LyricsWidget { anchors.fill: parent; pal: lyricsWin.pal; bg: lyricsWin.bgv; running: root.on("lyrics") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("wpills")
        WidgetWindow {
            id: wpillsWin
            wid: "wpills"; wc: root.wc("wpills"); active: root.on("wpills"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 260; ch: 290; defX: 80; defY: 420
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, wpillsWin)
            Component.onDestruction: root.unreg(wid)
            WeatherPillsWidget { anchors.fill: parent; pal: wpillsWin.pal; bg: wpillsWin.bgv; running: root.on("wpills") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("progress")
        WidgetWindow {
            id: progressWin
            wid: "progress"; wc: root.wc("progress"); active: root.on("progress"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 300; ch: 214; defX: 1500; defY: 420
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, progressWin)
            Component.onDestruction: root.unreg(wid)
            ProgressWidget { anchors.fill: parent; pal: progressWin.pal; bg: progressWin.bgv; running: root.on("progress") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("storage")
        WidgetWindow {
            id: storageWin
            wid: "storage"; wc: root.wc("storage"); active: root.on("storage"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 330; ch: 76; defX: 660; defY: 440
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, storageWin)
            Component.onDestruction: root.unreg(wid)
            StorageWidget { anchors.fill: parent; pal: storageWin.pal; bg: storageWin.bgv; running: root.on("storage") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("trio")
        WidgetWindow {
            id: trioWin
            wid: "trio"; wc: root.wc("trio"); active: root.on("trio"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 330; ch: 104; defX: 660; defY: 530
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, trioWin)
            Component.onDestruction: root.unreg(wid)
            TrioWidget { anchors.fill: parent; pal: trioWin.pal; bg: trioWin.bgv; running: root.on("trio") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("forecast")
        WidgetWindow {
            id: forecastWin
            wid: "forecast"; wc: root.wc("forecast"); active: root.on("forecast"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: 360; ch: 240; defX: root.sw - 400; defY: 90
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, forecastWin)
            Component.onDestruction: root.unreg(wid)
            ForecastWidget { anchors.fill: parent; pal: forecastWin.pal; bg: forecastWin.bgv; running: root.on("forecast") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("music")
        WidgetWindow {
            id: musicWin
            wid: "music"; wc: root.wc("music"); active: root.on("music"); editing: root.editing; hidden: root.hideWidgets
            // it grows when you open the lyrics
            bw: root.sw; bh: root.sh; cw: 420; ch: Math.ceil(musW.wantH); defX: 40; defY: root.sh - 520
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, musicWin)
            Component.onDestruction: root.unreg(wid)
            MusicCardWidget { id: musW; anchors.fill: parent; pal: musicWin.pal; bg: musicWin.bgv; running: root.on("music") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("datepill")
        WidgetWindow {
            id: datepillWin
            wid: "datepill"; wc: root.wc("datepill"); active: root.on("datepill"); editing: root.editing; hidden: root.hideWidgets
            bw: root.sw; bh: root.sh; cw: Math.max(160, Math.ceil(dpW.wantW)); ch: 52; defX: 40; defY: 300
            onMoved: function(id, x, y) { root.savePos(id, x, y) }
            Component.onCompleted: root.reg(wid, datepillWin)
            Component.onDestruction: root.unreg(wid)
            DatePillWidget { id: dpW; anchors.fill: parent; pal: datepillWin.pal; bg: datepillWin.bgv; running: root.on("datepill") && !root.hideWidgets }
        }
    }
    // made only while it is on (an off widget takes no memory)
    LazyLoader { active: root.on("visualizer")
        WidgetWindow {
            id: vizWin
            wid: "visualizer"; wc: root.wc("visualizer"); active: root.on("visualizer"); editing: root.editing; hidden: root.hideWidgets
            free: true; passive: true
            bw: root.sw; bh: root.sh
            defW: root.sw; defH: 180; defX: 0; defY: root.sh - 180
            Component.onCompleted: root.reg(wid, vizWin)
            Component.onDestruction: root.unreg(wid)
            VizWidget { anchors.fill: parent; running: root.on("visualizer") && !root.hideWidgets && !Look.lite; style: vizWin.sty !== "" ? vizWin.sty : "bars"; flip: vizWin.flp; pal: vizWin.pal; colorMode: vizWin.vcolor !== "" ? vizWin.vcolor : "accent"
                nBars: Number(root.optOf("visualizer", "bars", 64)); shape: root.optOf("visualizer", "shape", "square"); spacing: root.optOf("visualizer", "gap", "normal")
                gain: Number(root.optOf("visualizer", "gain", "1.4")) }
        }
    }

    // reads how bright the wallpaper is in each part of the screen, so every widget can pick dark or light text
    WallLum { path: root.wallpaper; sw: root.sw; sh: root.sh }
    // V6.10 Vibe: the cover's colors, the light along the bottom edge and the weather on the desktop
    VibeCover { }
    Variants {
        model: Vibe.edge ? Quickshell.screens : []
        VibeEdge { required property var modelData; screen: modelData }
    }
    // V6.11: the window is there only while something falls (it used to sit there empty on a clear day)
    Variants {
        model: Vibe.fall !== "" ? Quickshell.screens : []
        VibeWeather { required property var modelData; screen: modelData }
    }
    Variants {
        model: Vibe.lyrics ? [Mon.widgetScreen] : []
        VibeLyrics { required property var modelData; screen: modelData }
    }
    // niri: the blurred wallpaper behind the workspaces in the overview (SUPER + Tab)
    NiriBackdrop { path: root.wallpaper }
    // Infinite Desktop: the wallpaper moves with the canvas (Hyprland); every screen is a part of it
    WallCanvas { path: root.wallpaper }
    Variants {
        model: Mon.others
        WallCanvas { required property var modelData; scr: modelData; path: root.wallpaper }
    }

    // V4.96: the widget editor (and its big side panel) is made when Edit mode starts and let go when it ends; it sat
    // in memory all the time before
    // (deskRoot, not "root: root": made by the loader, that bound EditorWindow's own root to itself, so it was empty
    // and Edit mode showed nothing)
    readonly property var deskRoot: root
    LazyLoader { active: root.editing; EditorWindow { root: deskRoot } }

    // ---- dashboard (middle of the bar edge, SUPER + W for wallpapers)
    // made when it is first opened, let go after 10 minutes closed (V4.84: it held every app's icon from the start)
    LazyPanel { name: "launcher-open"; keep: 600000; Launcher { } }
    // SUPER + Tab: every workspace with its windows; ALT + Tab: the window switcher (rice-taskview)
    TaskView { }
    // the clipboard history (SUPER + V)
    LazyPanel { name: "clip-open"; ClipboardPanel { } }
    LazyPanel { name: "walls-open"; WallPicker { } }
    Bar { id: mainBar; nf: notifs }
    // the bar on the left or right edge (Settings > DarkShadow bar > Position)
    // V4.96: the side bar only while the bar is on the left or right (and a moment after, for its way out)
    property bool vbAlive: false
    readonly property bool vbWant: mainBar.vertical && mainBar.bc.enabled !== false
    onVbWantChanged: { if (vbWant) { vbOff.stop(); vbAlive = true } else vbOff.restart() }
    Timer { id: vbOff; interval: 2500; onTriggered: root.vbAlive = false }
    LazyLoader { id: sideBar; active: root.vbAlive; VBar { } }
    // Settings > System > Monitors > Bar on every screen: the same bar on the other screens too
    Variants {
        model: Mon.everywhere ? Mon.others : []
        Bar { required property var modelData; scr: modelData; nf: notifs }
    }
    // a click on the desktop closes the bar's open card or tray menu (it lies under the windows, over the wallpaper)
    PanelWindow {
        screen: Mon.screen
        visible: mainBar.sticky
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "rice-island-catch"
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: mainBar.closeCards() }
    }
    LazyPanel { name: "wifi-open"; WifiMenu { } }
    LazyPanel { name: "bluetooth-open"; BluetoothMenu { } }
    LazyPanel { name: "power-open"; PowerMenu { } }
    // Print: the screenshot tool (the screen frozen, then Region / Window / Screen / Color), and the record menu
    LazyPanel { name: "snip-open"; Snip { } }
    // what the screenshot tool read (text, a translation, a color)
    LazyPanel { name: "snip-result"; SnipResult { } }
    // V6.55: after a screenshot: the preview card, the editor, and pictures pinned on the screen
    LazyPanel { name: "shot-card"; ShotCard { } }
    LazyPanel { name: "shot-edit"; ShotEditor { } }
    LazyPanel { name: "shot-pin"; keep: 600000; ShotPin { } }
    LazyPanel { name: "theme-wave"; keep: 20000; ThemeWave { } }
    LazyPanel { name: "rec-card"; RecCard { } }
    // SUPER + /: every key on one sheet
    LazyPanel { name: "keys-open"; Cheatsheet { } }
    LazyPanel { name: "volume-open"; VolumeMenu { } }
    VolumeOsd { islandTakes: mainBar.islandVolume }
    LazyPanel { name: "gamebar-open"; GamePanel { gb: root.cfg.gamebar ? root.cfg.gamebar : ({}) } }
    Notifs {
        id: notifs
        islandEdge: mainBar.islandNotifs ? (mainBar.atBottom ? "bottom" : "top") : ""
    }
    // made only when opened, let go two minutes after it closed (less memory from the start)
    LazyPanel { name: "cc-open"; ControlCenter { nf: notifs } }

    Dock {
        id: dockObj
        dc: root.cfg.dock ? root.cfg.dock : ({})
        ic: root.iconCfg; desk: root; editing: root.editing
        barFill: (root.vbWant && sideBar.item ? sideBar.item : mainBar).bg
        barLine: (root.vbWant && sideBar.item ? sideBar.item : mainBar).line
    }


}
