import Quickshell
import Quickshell.Io
import QtQuick

Item {
    id: edits
    visible: false
    property var saved: ({})
    property var previewValues: ({})
    property var written: ({})
    property var queue: []
    property var current: null
    readonly property var config: {
        const result = Object.assign({}, saved, written)
        if (current) apply(result, current)
        for (const write of queue) apply(result, write)
        return Object.assign(result, previewValues)
    }

    function apply(result, write) {
        if (write.pin === undefined) result[write.key] = write.value
        else {
            const apps = result.apps || []
            const present = apps.includes(write.value)
            if (write.pin && !present) result.apps = apps.concat([write.value]).slice(0, 24)
            else if (!write.pin && present) result.apps = apps.filter(id => id !== write.value)
        }
    }

    function preview(key, value) {
        const next = Object.assign({}, previewValues)
        next[key] = value
        previewValues = next
    }

    function commit(write) {
        queue = queue.concat([write])
        if (previewValues[write.key] !== undefined) {
            const next = Object.assign({}, previewValues)
            delete next[write.key]
            previewValues = next
        }
        send()
    }

    function setKey(key, value) {
        let stored = value
        if (key === "mods") stored = value === "none" || value === "" ? [] : String(value).split(",")
        if (key === "groupOpacity" && value === "auto") stored = null
        else if (key.endsWith("Opacity") || key === "opacity") stored = Number(value)
        // The command uses on/off for booleans and none when an icon has no shape.
        const arg = typeof value === "boolean" ? (value ? "on" : "off") : (value === "" ? "none" : String(value))
        commit({ key: key, value: stored, args: ["dock", key, arg] })
    }

    function setApps(items) {
        const apps = Array.from(new Set(items)).slice(0, 24)
        commit({ key: "apps", value: apps, args: ["dock-apps", JSON.stringify(apps)] })
    }

    function setPin(id, pinned) {
        if (!id || (pinned && (config.apps || []).length >= 24)) return
        commit({ key: "apps", value: id, pin: pinned, args: [pinned ? "dock-pin" : "dock-unpin", id] })
    }

    function setGroups(groups) {
        commit({ key: "pillGroups", value: groups, args: ["dock-layout", groups === null ? "auto" : JSON.stringify(groups)] })
    }

    function reconcile() {
        const next = Object.assign({}, written)
        for (const key of Object.keys(next)) {
            if (JSON.stringify(saved[key]) === JSON.stringify(next[key])) delete next[key]
        }
        if (Object.keys(next).length !== Object.keys(written).length) written = next
    }

    onSavedChanged: reconcile()

    function send() {
        if (current || !queue.length) return
        current = queue[0]
        queue = queue.slice(1)
        writer.command = [Quickshell.env("HOME") + "/.local/bin/desktop-set"].concat(current.args)
        writer.running = true
    }

    Process {
        id: writer
        onExited: function(code, status) {
            if (code === 0 && status === 0) {
                const result = Object.assign({}, edits.saved, edits.written)
                edits.apply(result, edits.current)
                const committed = Object.assign({}, edits.written)
                committed[edits.current.key] = result[edits.current.key]
                edits.written = committed
                edits.reconcile()
                reloadGrace.restart()
            } else console.warn("Could not save the dock setting", edits.current.key)
            edits.current = null
            Qt.callLater(edits.send)
        }
    }

    // A fresh file snapshot supersedes optimistic writes even if another editor changed the same setting.
    Timer { id: reloadGrace; interval: 1800; onTriggered: edits.written = ({}) }
}
