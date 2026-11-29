import Quickshell
import QtQuick

// Blur behind parts of a window on niri (26.04 and newer): the window asks niri to blur exactly behind `items`
// (rounded by `radius`, or one radius per item in `radii`), through Quickshell's BackgroundEffect
// (ext-background-effect, Quickshell 0.3 and newer). Put it straight into the window (not inside another item).
// Hyprland blurs the shell's layers with its own rules, so this does nothing there; an older Quickshell has no
// BackgroundEffect: then there is simply no blur, nothing breaks.
// followTransforms uses painted coordinates. Each popup controls when the compositor blur is active.
Item {
    id: nb
    property var win: null
    property var items: []
    property real radius: 0
    property var radii: []
    property bool on: true
    property bool followTransforms: false
    property int maxItems: 8
    readonly property bool want: Wm.niri && on && !Look.flat && win !== null && (!followTransforms || win.visible) && !!items && items.length > 0
    x: 0; y: 0; width: 0; height: 0
    visible: true
    enabled: false

    function itemTransforms(item) {
        const result = []
        for (let part = item; part && part !== nb.parent; part = part.parent) {
            const transforms = part.transform
            for (let i = 0; i < transforms.length; ++i) result.push(transforms[i])
        }
        return result
    }

    function geometry(item, transforms) {
        let x = 0, y = 0, scale = 1, opacity = 1
        for (let part = item; part && part !== nb.parent; part = part.parent) {
            if (followTransforms) {
                // mapToItem does not subscribe to changes in the item's transform by itself.
                part.x; part.y; part.width; part.height; part.scale; part.rotation; part.transformOrigin
                opacity *= part.opacity
            } else {
                const k = part.transformOrigin === Item.TopLeft && part.scale > 0 ? part.scale : 1
                x = part.x + x * k
                y = part.y + y * k
                scale *= k
            }
        }
        if (!followTransforms)
            return Qt.rect(x, y, item.width * scale, item.height * scale)
        for (const transform of transforms) {
            if (!transform) continue
            transform.x; transform.y; transform.xScale; transform.yScale; transform.origin
        }
        // A compositor blur region has no opacity. Drop it at the tail of the card's fade.
        return opacity > 0.1 ? item.mapToItem(nb.parent, 0, 0, item.width, item.height) : Qt.rect(0, 0, 0, 0)
    }
    readonly property int count: Math.min(maxItems, items ? items.length : 0)
    property int steps: 6
    property int inset: 0
    Repeater {
        id: mirrors
        model: nb.count
        delegate: Item {
            id: mirror
            required property int index
            readonly property var src: nb.items && nb.items.length > index ? nb.items[index] : null
            property var transforms: []
            function syncTransforms() { transforms = nb && nb.followTransforms && src ? nb.itemTransforms(src) : [] }
            // The transform list itself is not bindable. The individual transform properties are.
            onSrcChanged: syncTransforms()
            Component.onCompleted: syncTransforms()
            Connections { target: mirror.src; function onParentChanged() { mirror.syncTransforms() } }
            readonly property rect g: nb.want && src && src.visible ? nb.geometry(src, transforms) : Qt.rect(0, 0, 0, 0)
            x: g.x; y: g.y
            width: g.width; height: g.height
            // Approximate the rounded corners with overlapping rectangles inside the card.
            readonly property real corner: src ? Math.min(src.width / 2, src.height / 2,
                nb.radii && nb.radii.length > index ? nb.radii[index] : nb.radius) : 0
            readonly property real rx: src && src.width > 0 ? corner * width / src.width : 0
            readonly property real ry: src && src.height > 0 ? corner * height / src.height : 0
            Repeater {
                id: steps
                model: nb.steps
                delegate: Item {
                    required property int index
                    readonly property real th: index / (nb.steps - 1) * Math.PI / 2
                    readonly property real dx: (nb.inset ? Math.ceil(parent.rx * (1 - Math.cos(th))) : Math.round(parent.rx * (1 - Math.cos(th)))) + nb.inset
                    readonly property real dy: (nb.inset ? Math.ceil(parent.ry * (1 - Math.sin(th))) : Math.round(parent.ry * (1 - Math.sin(th)))) + nb.inset
                    x: dx; y: dy
                    width: Math.max(0, parent.width - 2 * dx); height: Math.max(0, parent.height - 2 * dy)
                    readonly property int regionLeft: Math.ceil(parent.x + x)
                    readonly property int regionTop: Math.ceil(parent.y + y)
                    readonly property int regionWidth: Math.max(0, Math.floor(parent.x + x + width) - regionLeft)
                    readonly property int regionHeight: Math.max(0, Math.floor(parent.y + y + height) - regionTop)
                }
            }
            function step(j) { return steps.itemAt(j) }
        }
    }

    property var helper: null
    property int madeSteps: 0
    property int made: -1          // for how many items the helper was made

    function rebuild() {
        if (!Wm.niri || win === null) return
        const n = count
        if (helper && made === n && madeSteps === steps) return
        if (helper) { try { helper.clear(); helper.destroy() } catch (e) { } helper = null }
        let regs = ""
        const m = n * nb.steps
        for (let i = 0; i < m; i++)
            regs += "Region { property var box: h.want && h.boxes.length > " + i + " ? h.boxes[" + i + "] : null; " +
                "item: h.following ? null : box; x: h.following && box ? box.regionLeft : 0; y: h.following && box ? box.regionTop : 0; " +
                "width: h.following && box ? box.regionWidth : 0; height: h.following && box ? box.regionHeight : 0 }\n"
        try {
            helper = Qt.createQmlObject(
                "import Quickshell\nimport Quickshell.Wayland\nimport QtQuick\n" +
                "QtObject { id: h\n property var win: null\n property var boxes: []\n property bool want: false\n property bool following: false\n" +
                " property var reg: Region {\n" + regs + " }\n" +
                " function apply() { if (!win) return true; try { win.BackgroundEffect.blurRegion = reg; return true } catch (e) { return false } }\n" +
                " function clear() { try { if (win) win.BackgroundEffect.blurRegion = null } catch (e) { } }\n}", nb, "niriblur")
        } catch (e) { helper = null; made = -2; return }      // this Quickshell cannot blur
        made = n
        madeSteps = steps
        helper.win = Qt.binding(() => nb.win)
        helper.boxes = Qt.binding(() => { const l = []; for (let i = 0; i < mirrors.count; i++) { const it = mirrors.itemAt(i); for (let j = 0; j < nb.steps; j++) l.push(it ? it.step(j) : null) } return l })
        helper.want = Qt.binding(() => nb.want)
        helper.following = Qt.binding(() => nb.followTransforms)
        if (!helper.apply()) { helper.destroy(); helper = null; made = -2 }      // no BackgroundEffect here
    }
    // a window that was hidden (the launcher, menus) is a new surface for niri when it shows again: the blur
    // region is sent again, or the window came back without blur
    Connections {
        target: nb.win
        ignoreUnknownSignals: true
        function onVisibleChanged() { if (nb.win && nb.win.visible && nb.helper) Qt.callLater(nb.reapply) }
    }
    onWantChanged: if (want && helper) Qt.callLater(reapply)
    function reapply() { if (!helper) return; try { helper.clear() } catch (e) { } if (!helper.apply()) { helper.destroy(); helper = null; made = -2 } }
    onWinChanged: if (made !== -2) Qt.callLater(rebuild)
    onStepsChanged: if (made !== -2) Qt.callLater(rebuild)
    onCountChanged: if (made !== -2) Qt.callLater(rebuild)
    Component.onCompleted: if (made !== -2) Qt.callLater(rebuild)
}
