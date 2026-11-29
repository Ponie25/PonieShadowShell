import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Controls

Column {
    id: mixer
    required property var pal
    spacing: 5

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var streams: Pipewire.nodes.values.filter(n => n.audio && n.isStream && n.isSink)
    PwObjectTracker { objects: [mixer.sink].concat(mixer.sinks, mixer.streams) }

    readonly property var apps: {
        const groups = new Map()
        for (const node of streams) {
            if (!node.ready) continue
            const p = node.properties
            if (node.name === "quickshell" && p["media.role"] === "Notification") continue
            const name = p["application.name"] || node.description || node.name
            const key = p["application.id"] || JSON.stringify([p["application.process.binary"] || node.name, name])
            if (!groups.has(key)) groups.set(key, {
                key, name, icon: p["application.icon-name"] || p["application.id"] || p["application.process.binary"] || "", nodes: []
            })
            groups.get(key).nodes.push(node)
        }
        return Array.from(groups.values()).sort((a, b) => a.name.localeCompare(b.name))
    }
    property bool devicesOpen: false
    property string appOpen: ""
    property bool routeError: false

    function deviceName(node) { return node.nickname || node.description || node.name }
    function currentOutput(nodes) {
        const links = Pipewire.linkGroups.values
        const targets = nodes.map(node => links.find(link => link.source === node && link.target && link.target.isSink && !link.target.isStream)?.target)
        return targets.every(target => target === targets[0]) ? targets[0] : null
    }
    function route(nodes, device) {
        const serial = device ? device.properties["object.serial"] : "-1"
        if (!serial || routeProc.running) return
        routeError = false
        routeProc.command = ["sh", "-c",
            'target=$1; shift\nstatus=0\nfor stream do\n    pw-metadata -n default -- "$stream" target.object "$target" Spa:Id >/dev/null || status=1\ndone\nexit "$status"',
            "audio-route", serial, ...nodes.map(node => String(node.id))]
        routeProc.running = true
    }
    Process { id: routeProc; onExited: code => mixer.routeError = code !== 0 }

    component Divider: Rectangle {
        width: mixer.width
        height: 1
        color: mixer.pal.track
    }
    component Heading: Text {
        color: mixer.pal.fg
        font.family: Fonts.main
        font.pixelSize: 13
        font.weight: Font.DemiBold
    }
    component Caption: Text {
        color: mixer.pal.dim
        font.family: Fonts.main
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }
    component MixerButton: AbstractButton {
        id: button
        property string symbol: ""
        property string glyph: ""
        property bool selected: false
        readonly property bool highlighted: hovered || visualFocus || pressed
        readonly property color ink: highlighted || selected ? mixer.pal.fg : mixer.pal.dim
        hoverEnabled: true
        padding: 0
        Accessible.name: text
        background: Rectangle {
            radius: Look.sq ? 0 : 8
            color: button.highlighted ? mixer.pal.track : "transparent"
        }
        contentItem: MIcon {
            name: button.symbol; glyph: button.glyph; color: button.ink; size: 16
        }
    }
    component DeviceButton: MixerButton {
        id: deviceButton
        implicitHeight: 30
        property string endIcon: ""
        property string endGlyph: ""
        property bool alignRight: false
        contentItem: Item {
            Text {
                anchors.left: parent.left; anchors.leftMargin: 9
                anchors.right: indicator.left; anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: deviceButton.alignRight ? Text.AlignRight : Text.AlignLeft
                elide: Text.ElideRight
                text: deviceButton.text; color: deviceButton.ink
                font.family: Fonts.main; font.pixelSize: 12
            }
            MIcon {
                id: indicator
                anchors.right: parent.right; anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                width: deviceButton.endIcon.length ? 16 : 0
                name: deviceButton.endIcon; glyph: deviceButton.endGlyph
                color: deviceButton.selected ? mixer.pal.primary : deviceButton.ink
                size: 15
            }
        }
    }
    component DeviceList: Item {
        default property alias choices: rows.data
        implicitHeight: rows.implicitHeight + 8
        Rectangle {
            anchors.fill: parent
            radius: Look.sq ? 0 : 12
            color: mixer.pal.card
            border.width: 1; border.color: mixer.pal.line
        }
        Column {
            id: rows
            x: 4; y: 4
            width: parent.width - 8
        }
    }
    component VolumeLine: Item {
        id: line
        required property var nodes
        property string label: ""
        property string appIcon: ""
        property bool showRoute: false
        property bool routeOpen: false
        signal toggleRoute()
        readonly property real level: nodes.reduce((level, n) => Math.max(level, Vol.of(n)), 0)
        readonly property bool muted: nodes.length > 0 && nodes.every(n => n.audio.muted)
        implicitHeight: label ? 38 : 30

        Item {
            id: identity
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            width: line.label ? Math.min(line.width * 0.37, 156) : 0
            height: parent.height
            visible: line.label !== ""
            Item {
                id: appBadge
                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                width: 23; height: 23
                Image {
                    id: artwork
                    anchors.centerIn: parent
                    width: 17; height: 17
                    asynchronous: true
                    fillMode: Image.PreserveAspectFit
                    source: line.appIcon
                    visible: status === Image.Ready
                }
                MIcon {
                    anchors.centerIn: parent; visible: !artwork.visible
                    name: "graphic_eq"; glyph: "󰑐"; size: 15; color: mixer.pal.dim
                }
            }
            Text {
                anchors.left: appBadge.right; anchors.leftMargin: 6
                anchors.right: parent.right; anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: line.label; color: mixer.pal.fg
                font.family: Fonts.main; font.pixelSize: 12; font.weight: Font.Medium
            }
        }
        MixerButton {
            id: muteButton
            anchors.left: identity.right; anchors.verticalCenter: parent.verticalCenter
            width: 26; height: 30
            text: line.muted ? Tr.t("Unmute") : Tr.t("Mute")
            symbol: line.muted ? "volume_off" : "volume_up"
            glyph: line.muted ? "󰖁" : "󰕾"
            onClicked: {
                const mute = !line.muted
                for (const node of line.nodes) node.audio.muted = mute
            }
            ToolTip.visible: hovered
            ToolTip.delay: 600
            ToolTip.text: text
        }
        Slider {
            id: slider
            anchors.left: muteButton.right; anchors.leftMargin: 7
            anchors.right: percent.left; anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            height: 30
            padding: 0
            wheelEnabled: false
            value: line.level
            Accessible.name: line.label || Tr.t("Output volume")
            onMoved: {
                for (const node of line.nodes) Vol.set(node, value)
            }
            background: Rectangle {
                x: slider.leftPadding; y: slider.height / 2 - height / 2
                width: slider.availableWidth; height: 3 * Look.sliderThick
                radius: Look.sq ? 0 : height / 2
                color: mixer.pal.track
                Rectangle {
                    width: parent.width * slider.visualPosition; height: parent.height
                    radius: parent.radius; color: line.muted ? mixer.pal.dim : mixer.pal.primary
                }
            }
            handle: Rectangle {
                x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                y: slider.height / 2 - height / 2
                width: slider.visualFocus || slider.pressed ? 10 : 7; height: width
                radius: Look.sq ? 0 : width / 2
                color: line.muted ? mixer.pal.dim : mixer.pal.primary
            }
        }
        Text {
            id: percent
            anchors.right: routeButton.visible ? routeButton.left : parent.right
            anchors.rightMargin: routeButton.visible ? 4 : 5
            anchors.verticalCenter: slider.verticalCenter
            width: 36; horizontalAlignment: Text.AlignRight
            text: Math.round(slider.value * 100) + "%"; color: mixer.pal.dim
            font.family: Fonts.numbers; font.pixelSize: 11
        }
        MixerButton {
            id: routeButton
            visible: line.showRoute
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            width: 28; height: 30
            text: Tr.t("App output")
            symbol: line.routeOpen ? "expand_less" : "swap_horiz"
            glyph: line.routeOpen ? "󰅃" : "󰓡"
            selected: line.routeOpen
            onClicked: line.toggleRoute()
            ToolTip.visible: hovered
            ToolTip.delay: 600
            ToolTip.text: text
        }
    }

    Divider { visible: Player.has }
    Item {
        width: mixer.width; height: 32
        Heading {
            id: outputLabel
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            text: Tr.t("Output")
        }
        DeviceButton {
            anchors.left: outputLabel.right; anchors.leftMargin: 12
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            alignRight: true
            selected: mixer.devicesOpen
            text: mixer.sink ? mixer.deviceName(mixer.sink) : Tr.t("No audio output")
            enabled: mixer.sinks.length > 1 || (mixer.sinks.length === 1 && !mixer.sink)
            endIcon: enabled ? (mixer.devicesOpen ? "expand_less" : "expand_more") : ""
            endGlyph: enabled ? (mixer.devicesOpen ? "󰅃" : "󰅀") : ""
            onClicked: {
                mixer.devicesOpen = !mixer.devicesOpen
                mixer.appOpen = ""
            }
        }
    }
    DeviceList {
        visible: mixer.devicesOpen && mixer.sinks.length > 0
        width: mixer.width
        Repeater {
            model: mixer.devicesOpen ? mixer.sinks : []
            delegate: DeviceButton {
                required property var modelData
                width: parent.width
                text: mixer.deviceName(modelData)
                selected: modelData === mixer.sink
                endIcon: selected ? "check" : ""
                endGlyph: selected ? "󰄬" : ""
                onClicked: {
                    Pipewire.preferredDefaultAudioSink = modelData
                    mixer.devicesOpen = false
                }
            }
        }
    }
    VolumeLine { visible: !!mixer.sink; width: mixer.width; nodes: mixer.sink ? [mixer.sink] : [] }

    Divider { }
    Heading { topPadding: 3; text: Tr.t("Apps") }
    Caption { visible: mixer.apps.length === 0; width: mixer.width; text: Tr.t("No apps playing audio") }
    Caption { visible: mixer.routeError; width: mixer.width; text: Tr.t("Could not change app output") }
    Repeater {
        model: mixer.apps
        delegate: Column {
            id: app
            required property var modelData
            width: mixer.width
            spacing: 4
            readonly property bool expanded: mixer.appOpen === modelData.key
            readonly property var routable: modelData.nodes.filter(n => n.properties["node.dont-move"] !== "true" && n.properties["node.dont-reconnect"] !== "true")
            readonly property var output: expanded ? mixer.currentOutput(routable) : null
            VolumeLine {
                width: app.width
                nodes: app.modelData.nodes
                label: app.modelData.name
                appIcon: app.modelData.icon ? Icons.get(app.modelData.icon) : ""
                showRoute: app.routable.length > 0 && mixer.sinks.length > 0
                routeOpen: app.expanded
                onToggleRoute: {
                    mixer.appOpen = app.expanded ? "" : app.modelData.key
                    mixer.devicesOpen = false
                }
            }
            DeviceList {
                x: Math.min(app.width * 0.37, 156)
                visible: app.expanded
                width: app.width - x
                DeviceButton {
                    width: parent.width
                    text: Tr.t("Use system default")
                    enabled: !routeProc.running
                    onClicked: mixer.route(app.routable, null)
                }
                Repeater {
                    model: app.expanded ? mixer.sinks : []
                    delegate: DeviceButton {
                        required property var modelData
                        width: parent.width
                        text: mixer.deviceName(modelData)
                        selected: app.output === modelData
                        endIcon: selected ? "check" : ""
                        endGlyph: selected ? "󰄬" : ""
                        enabled: !routeProc.running
                        onClicked: mixer.route(app.routable, modelData)
                    }
                }
            }
        }
    }
}
