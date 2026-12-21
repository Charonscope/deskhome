import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.components as PlasmaComponents3

import org.kde.kirigami as Kirigami

import QtQuick.Window

import "components"
import "../code/timeago.mjs" as TimeAgo

PlasmaExtras.Representation {
    Column {
        id: banners
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        spacing: Kirigami.Units.smallSpacing

        // Shown only while the connection is lost; the tiles are dimmed because their values are stale
        Kirigami.InlineMessage {
            id: connectionBanner
            width: parent.width
            visible: root.connectionLost
            type: ha?.authFailed ? Kirigami.MessageType.Error : Kirigami.MessageType.Warning
            text: root.connectionMessage
        }

        // A newer DeskHome release exists (UpdateCheck); closing it hides this version
        Kirigami.InlineMessage {
            width: parent.width
            visible: !!root.updateHintVisible
            type: Kirigami.MessageType.Information
            text: root.tr("update.available", root.updates?.latest ?? "")
            showCloseButton: true
            onVisibleChanged: if (!visible && root.updateHintVisible) root.dismissUpdate()
            actions: [
                Kirigami.Action {
                    text: root.tr("update.changelog")
                    icon.name: "documentinfo"
                    onTriggered: Qt.openUrlExternally(root.updates.releaseUrl || plasmoid.metaData.website + "/releases")
                },
                Kirigami.Action {
                    text: root.tr("update.store")
                    icon.name: "plasmadiscover"
                    onTriggered: Qt.openUrlExternally("https://store.kde.org/p/2380223/")
                }
            ]
        }
    }

    Loader {
        id: gridLoader
        sourceComponent: gridComponent
        active: store.initialized && root.expanded
        anchors {
            top: banners.height > 0 ? banners.bottom : parent.top
            topMargin: banners.height > 0 ? Kirigami.Units.smallSpacing : 0
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        opacity: root.connectionLost ? 0.45 : 1
        Behavior on opacity {
            NumberAnimation { duration: Kirigami.Units.longDuration }
        }
    }

    Layout.preferredWidth: Kirigami.Units.gridUnit * 24
    Layout.preferredHeight: Kirigami.Units.gridUnit * 14
    Layout.minimumWidth: Kirigami.Units.gridUnit * 8
    Layout.minimumHeight: Kirigami.Units.gridUnit * 4

    Component {
        id: gridComponent
        ScrollView {
            id: scroll
            // fixed implicit size, otherwise a binding loop via the column count
            implicitWidth: Kirigami.Units.gridUnit * 24
            implicitHeight: Kirigami.Units.gridUnit * 14
            contentWidth: availableWidth
            contentHeight: tileGrid.implicitHeight
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            // Tiles are positioned by hand instead of with a GridLayout: GridLayout refuses
            // tiles that arrive at runtime on an occupied cell and then sometimes never lays
            // them out (tiles went missing), and it distributes mixed spans unevenly.
            Item {
                id: tileGrid
                readonly property int minTileWidth: Kirigami.Units.gridUnit * 9 * root.tileScale * (1 + (root.labelGrow - 1) * 0.5)
                readonly property int tileHeight: Kirigami.Units.gridUnit * 4 * root.tileScale * (1 + (root.labelGrow - 1) * 0.6)
                readonly property int compactTileHeight: Kirigami.Units.gridUnit * 2.5 * root.tileScale * root.labelGrow
                // sensors without a graph: header plus the large value (font 1.8 grid units)
                readonly property int valueTileHeight: Math.ceil(Kirigami.Units.smallSpacing * 2
                    + Kirigami.Units.iconSizes.small * root.labelGrow
                    + Kirigami.Units.gridUnit * 1.8 * root.tileScale * root.look.valueScale / 100 * 1.4)
                readonly property int headingHeight: Math.ceil(Kirigami.Units.gridUnit * 1.6 * root.labelGrow)
                readonly property int spacing: root.look.tileSpacing
                width: scroll.availableWidth
                implicitHeight: contentHeight
                // Every normal tile takes two columns so half tiles are possible
                readonly property int tileColumns: Math.max(1, Math.floor((width + spacing) / (minTileWidth + spacing)))
                readonly property int columns: tileColumns * 2
                readonly property real cellWidth: (width - (columns - 1) * spacing) / columns
                function spanWidth(span) {
                    const s = Math.min(span, columns)
                    return s * cellWidth + (s - 1) * spacing
                }

                // How many "only when abnormal" tiles are currently ok (and therefore hidden)
                property int hiddenOkCount: 0
                // weak batteries (BatteryWatch); all fine counts as one more passed check
                readonly property var weakBatteries: root.batteries?.low ?? []
                readonly property bool batteriesOk: !!root.batteries?.enabled && root.batteries.total > 0 && !weakBatteries.length
                // devices gone / sensors hanging (ProblemWatch); a clean check counts as passed
                readonly property var problemList: root.problems?.problems ?? []
                // long lists are cut; a click on "… more" shows all
                readonly property int problemRowsShown: 8
                property bool problemsExpanded: false
                readonly property var problemRows: problemsExpanded ? problemList : problemList.slice(0, problemRowsShown)
                readonly property int problemsHidden: problemList.length - problemRows.length
                readonly property bool problemsOk: !!root.problems?.enabled && !!root.problems?.checked && !problemList.length
                // received Home Assistant notifications (Desk Status), newest first
                readonly property var inboxList: root.deskStatus?.inboxShown ? root.deskStatus.inbox : []
                readonly property int inboxRowsShown: 5
                property bool inboxExpanded: false
                readonly property var inboxRows: inboxExpanded ? inboxList : inboxList.slice(0, inboxRowsShown)
                property var inboxPosition: ({ x: 0, y: 0, width: 0, height: 0 })
                // Home Assistant's notifications, repairs and updates (HaMessages)
                readonly property bool showHaMessages: !!root.haMessages?.showCounts && root.haMessages.total > 0
                readonly property int okCount: hiddenOkCount + (batteriesOk ? 1 : 0) + (problemsOk ? 1 : 0)
                readonly property int batteryRowHeight: Math.ceil(Kirigami.Units.gridUnit * 1.2 * root.labelGrow)
                property var batteryPosition: ({ x: 0, y: 0, width: 0, height: 0 })
                property var problemPosition: ({ x: 0, y: 0, width: 0, height: 0 })
                property var haPosition: ({ x: 0, y: 0, width: 0, height: 0 })
                function recountHidden() {
                    let n = 0
                    for (let i = 0; i < store.itemModel.count; i++) {
                        const e = store.itemModel.get(i)
                        if (e.hide_when_ok && e.level === 0 && (e.display & DisplayFilterModel.Full)) n++
                    }
                    hiddenOkCount = n
                }

                // Geometry of every visible tile ({x, y, width, height}) plus the summary tile
                property var positions: []
                property var okPosition: ({ x: 0, y: 0, width: 0, height: 0 })
                // headings above tiles: { text, x, y, width, height }
                property var headings: []
                property real contentHeight: 0

                function place() {
                    const result = []
                    const headingList = []
                    let column = 0, y = 0, rowHeight = 0, previousRow = -1
                    const put = (span, height) => {
                        if (column + span > columns) {
                            y += rowHeight + spacing
                            column = 0
                            rowHeight = 0
                        }
                        const p = { x: column * (cellWidth + spacing), y: y, width: spanWidth(span), height: height }
                        column += span
                        rowHeight = Math.max(rowHeight, height)
                        return p
                    }
                    for (let i = 0; i < visibleTiles.count; i++) {
                        const row = visibleTiles.mapToSource(visibleTiles.index(i, 0)).row
                        const e = store.itemModel.get(row) || {}
                        // a heading of a hidden tile moves on to the next visible one
                        let heading = ""
                        for (let r = previousRow + 1; r <= row; r++) heading = store.itemModel.get(r)?.heading || heading
                        previousRow = row
                        if (heading) {
                            if (column > 0 || rowHeight > 0) y += rowHeight + spacing
                            headingList.push({ text: heading, x: 0, y: y, width: width, height: headingHeight })
                            y += headingHeight
                            column = 0
                            rowHeight = 0
                        }
                        const span = Math.min(Math.round((e.colspan || 1) * 2), columns)
                        // only sensors with a graph need the full height
                        // a gauge needs more height for a readable arc
                        const height = e.kind === "gauge" ? Math.round(tileHeight * 1.5)
                            : (e.kind === "sensor" || e.kind === "combo") && e.history_hours > 0 || e.kind === "thermostat" ? tileHeight
                            : e.kind === "sensor" || e.kind === "combo" ? Math.max(compactTileHeight, valueTileHeight)
                            : compactTileHeight
                        result.push(put(span, height))
                    }
                    if (weakBatteries.length) {
                        if (column > 0) {
                            y += rowHeight + spacing
                            column = 0
                            rowHeight = 0
                        }
                        batteryPosition = put(columns, Kirigami.Units.smallSpacing * 2 + batteryRowHeight * (weakBatteries.length + 1))
                    }
                    if (problemList.length) {
                        if (column > 0) {
                            y += rowHeight + spacing
                            column = 0
                            rowHeight = 0
                        }
                        const rows = problemRows.length + 1 + (problemList.length > problemRowsShown ? 1 : 0)
                        problemPosition = put(columns, Kirigami.Units.smallSpacing * 2 + batteryRowHeight * rows)
                    }
                    if (inboxList.length) {
                        if (column > 0) {
                            y += rowHeight + spacing
                            column = 0
                            rowHeight = 0
                        }
                        const rows = inboxRows.length + 1 + (inboxList.length > inboxRowsShown ? 1 : 0)
                        inboxPosition = put(columns, Kirigami.Units.smallSpacing * 2 + batteryRowHeight * rows)
                    }
                    if (showHaMessages) haPosition = put(Math.min(4, columns), compactTileHeight)
                    if (okCount > 0) okPosition = put(Math.min(2, columns), compactTileHeight)
                    positions = result
                    headings = headingList
                    contentHeight = column === 0 && rowHeight === 0 ? 0 : y + rowHeight
                }

                // a timer instead of Qt.callLater: it dies with the view, so no placement runs
                // on a view that was already destroyed (the grid is rebuilt when tiles change)
                function schedulePlace() { placeTimer.restart() }
                Timer {
                    id: placeTimer
                    interval: 0
                    onTriggered: tileGrid.place()
                }
                onWidthChanged: schedulePlace()
                onTileHeightChanged: schedulePlace()
                onCompactTileHeightChanged: schedulePlace()
                onValueTileHeightChanged: schedulePlace()
                onSpacingChanged: schedulePlace()
                onOkCountChanged: schedulePlace()
                onWeakBatteriesChanged: schedulePlace()
                onProblemListChanged: schedulePlace()
                onProblemsExpandedChanged: schedulePlace()
                onInboxListChanged: schedulePlace()
                onInboxExpandedChanged: schedulePlace()
                onShowHaMessagesChanged: schedulePlace()
                Component.onCompleted: {
                    recountHidden()
                    place()
                }

                Connections {
                    target: store.itemModel
                    function onDataChanged() { tileGrid.recountHidden() }
                    function onCountChanged() { tileGrid.recountHidden() }
                }
                Connections {
                    target: visibleTiles
                    function onRowsInserted() { tileGrid.schedulePlace() }
                    function onRowsRemoved() { tileGrid.schedulePlace() }
                    function onModelReset() { tileGrid.schedulePlace() }
                    function onLayoutChanged() { tileGrid.schedulePlace() }
                    function onDataChanged() { tileGrid.schedulePlace() }
                }

                Repeater {
                    model: DisplayFilterModel {
                        id: visibleTiles
                        sourceModel: store.itemModel
                        filterItems: DisplayFilterModel.Full
                    }
                    delegate: EntityWrapper {
                        id: wrapper
                        sourceIndex: visibleTiles.mapToSource(visibleTiles.index(index, 0)).row
                        onContextMenuRequested: (x, y) => tileMenu.openFor(wrapper, sourceIndex, model.entity_id, model.name, model.colspan, model.level, x, y)
                        readonly property var geometry: tileGrid.positions[index]
                        visible: !!geometry
                        x: geometry?.x ?? 0
                        y: geometry?.y ?? 0
                        width: geometry?.width ?? 0
                        height: geometry?.height ?? 0
                        // fade in when shown; slide when other tiles come or go (not on the first placement)
                        opacity: geometry ? 1 : 0
                        property bool placed: false
                        onGeometryChanged: if (geometry && !placed) Qt.callLater(() => placed = true)
                        Behavior on opacity {
                            enabled: root.animationDuration > 0
                            NumberAnimation { duration: root.animationDuration }
                        }
                        Behavior on x {
                            enabled: wrapper.placed && root.animationDuration > 0
                            NumberAnimation { duration: root.animationDuration; easing.type: Easing.OutCubic }
                        }
                        Behavior on y {
                            enabled: wrapper.placed && root.animationDuration > 0
                            NumberAnimation { duration: root.animationDuration; easing.type: Easing.OutCubic }
                        }
                        flat: plasmoid.configuration.flat
                        showBackground: true
                        // full name as a tooltip in case it is shortened in the tile
                        tooltipTitle: model.name

                        Loader {
                            id: tileContent
                            anchors.fill: parent
                            layer.enabled: root.contentEffectOn
                            layer.effect: root.contentEffect
                            // "blinks on warning/critical": the content fades in and out
                            readonly property bool blinking: !!model.blink && model.level > 0 && !!root.look.animations && !wrapper.quiet
                            onBlinkingChanged: if (!blinking) opacity = 1
                            SequentialAnimation on opacity {
                                running: tileContent.blinking
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.2; duration: 500; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1; duration: 500; easing.type: Easing.InOutSine }
                            }
                            source: {
                                switch (model.kind) {
                                    case "sensor": return "tiles/SensorTile.qml"
                                    case "combo": return "tiles/ComboTile.qml"
                                    case "switch": return "tiles/SwitchTile.qml"
                                    case "status": return "tiles/StatusTile.qml"
                                    case "thermostat": return "tiles/ThermostatTile.qml"
                                    case "gauge": return "tiles/GaugeTile.qml"
                                }
                                return "EntityDelegateTile.qml"
                            }
                        }
                    }
                }

                // Weak batteries, lowest first; a click opens the history in Home Assistant
                Rectangle {
                    visible: opacity > 0
                    opacity: tileGrid.weakBatteries.length ? 1 : 0
                    Behavior on opacity {
                        enabled: root.animationDuration > 0
                        NumberAnimation { duration: root.animationDuration }
                    }
                    x: tileGrid.batteryPosition.x
                    y: tileGrid.batteryPosition.y
                    width: tileGrid.batteryPosition.width
                    height: tileGrid.batteryPosition.height
                    radius: root.look.tileRadius
                    color: "transparent"
                    TileFrame {
                        anchors.fill: parent
                        borderWidth: root.look.levelBorder ? 1.5 : 0
                        borderColor: root.warnColor
                        level: root.look.levelBorder ? 1 : 0
                        levelColor: root.warnColor
                    }
                    Column {
                        layer.enabled: root.contentEffectOn
                        layer.effect: root.contentEffect
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.smallSpacing
                        RowLayout {
                            width: parent.width
                            height: tileGrid.batteryRowHeight
                            spacing: Kirigami.Units.smallSpacing
                            DynamicIcon {
                                name: "mdi:battery-alert"
                                color: root.warnColor
                                plate: root.iconPlate
                                Layout.leftMargin: platePad
                                Layout.rightMargin: platePad
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small * root.labelGrow
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small * root.labelGrow
                            }
                            PlasmaComponents3.Label {
                                text: root.tr("battery.title")
                                font.pointSize: root.smallPt
                                font.weight: Font.DemiBold
                                color: root.labelColor
                                Layout.fillWidth: true
                            }
                        }
                        Repeater {
                            model: tileGrid.weakBatteries
                            delegate: MouseArea {
                                width: parent.width
                                height: tileGrid.batteryRowHeight
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.openUrlExternally(`${root.url}/history?entity_id=${encodeURIComponent(modelData.entity_id)}`)
                                RowLayout {
                                    anchors.fill: parent
                                    spacing: Kirigami.Units.smallSpacing
                                    PlasmaComponents3.Label {
                                        text: modelData.name
                                        elide: Text.ElideRight
                                        font.pointSize: root.defaultPt
                                        color: root.labelColor
                                        Layout.fillWidth: true
                                    }
                                    PlasmaComponents3.Label {
                                        // -1: a sensor that only reports "low" (no percentage)
                                        text: modelData.level < 0 ? root.tr("battery.low") : Math.round(modelData.level) + " %"
                                        font.pointSize: root.defaultPt
                                        font.weight: Font.Bold
                                        // half the threshold or less is critical
                                        color: modelData.level < 0 || modelData.level <= root.batteries.threshold / 2 ? root.critColor : root.warnColor
                                    }
                                }
                            }
                        }
                    }
                }

                // Devices that are gone and sensors that hang (ProblemWatch). A click opens the
                // device (or the history) in Home Assistant, a right-click ignores the entry for good.
                Rectangle {
                    visible: opacity > 0
                    opacity: tileGrid.problemList.length ? 1 : 0
                    Behavior on opacity {
                        enabled: root.animationDuration > 0
                        NumberAnimation { duration: root.animationDuration }
                    }
                    x: tileGrid.problemPosition.x
                    y: tileGrid.problemPosition.y
                    width: tileGrid.problemPosition.width
                    height: tileGrid.problemPosition.height
                    radius: root.look.tileRadius
                    color: "transparent"
                    TileFrame {
                        anchors.fill: parent
                        borderWidth: root.look.levelBorder ? 1.5 : 0
                        borderColor: root.critColor
                        level: root.look.levelBorder ? 2 : 0
                        levelColor: root.critColor
                    }
                    Column {
                        layer.enabled: root.contentEffectOn
                        layer.effect: root.contentEffect
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.smallSpacing
                        RowLayout {
                            width: parent.width
                            height: tileGrid.batteryRowHeight
                            spacing: Kirigami.Units.smallSpacing
                            DynamicIcon {
                                name: "mdi:lan-disconnect"
                                color: root.critColor
                                plate: root.iconPlate
                                Layout.leftMargin: platePad
                                Layout.rightMargin: platePad
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small * root.labelGrow
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small * root.labelGrow
                            }
                            PlasmaComponents3.Label {
                                text: root.tr("problems.title")
                                font.pointSize: root.smallPt
                                font.weight: Font.DemiBold
                                color: root.labelColor
                                Layout.fillWidth: true
                            }
                        }
                        Repeater {
                            model: tileGrid.problemRows
                            delegate: MouseArea {
                                width: parent.width
                                height: tileGrid.batteryRowHeight
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                hoverEnabled: true
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) root.ignoreProblem(modelData.entity_ids)
                                    else Qt.openUrlExternally(modelData.device_id
                                        ? `${root.url}/config/devices/device/${modelData.device_id}`
                                        : `${root.url}/history?entity_id=${encodeURIComponent(modelData.entity_ids[0])}`)
                                }
                                PlasmaCore.ToolTipArea {
                                    anchors.fill: parent
                                    mainText: modelData.name
                                    subText: modelData.entity_ids.join("\n") + "\n\n" + root.tr("problems.tip")
                                }
                                RowLayout {
                                    anchors.fill: parent
                                    spacing: Kirigami.Units.smallSpacing
                                    PlasmaComponents3.Label {
                                        text: modelData.name
                                        elide: Text.ElideRight
                                        font.pointSize: root.defaultPt
                                        color: root.labelColor
                                        Layout.fillWidth: true
                                    }
                                    PlasmaComponents3.Label {
                                        // gone since HA started: how long before is unknown
                                        text: modelData.sinceStart ? root.tr("problems.unavailableStart")
                                            : root.tr(modelData.kind === "stuck" ? "problems.stuck" : "problems.unavailable",
                                                      TimeAgo.ago(root.lang, modelData.since, root.now))
                                        font.pointSize: root.smallPt
                                        font.weight: Font.DemiBold
                                        color: modelData.kind === "stuck" ? root.warnColor : root.critColor
                                    }
                                }
                            }
                        }
                        MouseArea {
                            visible: tileGrid.problemList.length > tileGrid.problemRowsShown
                            width: parent.width
                            height: tileGrid.batteryRowHeight
                            cursorShape: Qt.PointingHandCursor
                            onClicked: tileGrid.problemsExpanded = !tileGrid.problemsExpanded
                            PlasmaComponents3.Label {
                                anchors.fill: parent
                                text: tileGrid.problemsExpanded ? root.tr("problems.less") : root.tr("problems.more", tileGrid.problemsHidden)
                                font.pointSize: root.smallPt
                                color: root.labelColor
                                opacity: 0.8
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }

                // Recent notifications from Home Assistant (Desk Status). A click marks one as read
                // (and opens its picture); the header marks all as read or empties the list.
                Rectangle {
                    visible: opacity > 0
                    opacity: tileGrid.inboxList.length ? 1 : 0
                    Behavior on opacity {
                        enabled: root.animationDuration > 0
                        NumberAnimation { duration: root.animationDuration }
                    }
                    x: tileGrid.inboxPosition.x
                    y: tileGrid.inboxPosition.y
                    width: tileGrid.inboxPosition.width
                    height: tileGrid.inboxPosition.height
                    radius: root.look.tileRadius
                    color: "transparent"
                    TileFrame {
                        anchors.fill: parent
                    }
                    Column {
                        layer.enabled: root.contentEffectOn
                        layer.effect: root.contentEffect
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.smallSpacing
                        RowLayout {
                            width: parent.width
                            height: tileGrid.batteryRowHeight
                            spacing: Kirigami.Units.smallSpacing
                            DynamicIcon {
                                name: (root.deskStatus?.unread ?? 0) > 0 ? "mdi:bell-badge" : "mdi:bell"
                                color: (root.deskStatus?.unread ?? 0) > 0 ? Kirigami.Theme.highlightColor : root.labelColor
                                plate: root.iconPlate
                                Layout.leftMargin: platePad
                                Layout.rightMargin: platePad
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small * root.labelGrow
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small * root.labelGrow
                            }
                            PlasmaComponents3.Label {
                                text: (root.deskStatus?.unread ?? 0) > 0
                                    ? root.tr("inbox.titleUnread", root.deskStatus.unread) : root.tr("inbox.title")
                                font.pointSize: root.smallPt
                                font.weight: Font.DemiBold
                                color: root.labelColor
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Repeater {
                                model: [
                                    { icon: "mdi:check-all", tip: "inbox.markAll", run: () => root.deskStatus.markRead(-1), shown: (root.deskStatus?.unread ?? 0) > 0 },
                                    { icon: "mdi:delete-sweep-outline", tip: "inbox.clear", run: () => root.deskStatus.clearInbox(), shown: true }
                                ]
                                delegate: MouseArea {
                                    required property var modelData
                                    visible: modelData.shown
                                    Layout.preferredWidth: Kirigami.Units.iconSizes.small * root.labelGrow
                                    Layout.preferredHeight: Kirigami.Units.iconSizes.small * root.labelGrow
                                    cursorShape: Qt.PointingHandCursor
                                    hoverEnabled: true
                                    onClicked: modelData.run()
                                    PlasmaCore.ToolTipArea {
                                        anchors.fill: parent
                                        mainText: root.tr(modelData.tip)
                                    }
                                    DynamicIcon {
                                        anchors.fill: parent
                                        name: modelData.icon
                                        color: root.labelColor
                                        opacity: parent.containsMouse ? 1 : 0.6
                                    }
                                }
                            }
                        }
                        Repeater {
                            model: tileGrid.inboxRows
                            delegate: MouseArea {
                                id: inboxRow
                                required property var modelData
                                required property int index
                                width: parent.width
                                height: tileGrid.batteryRowHeight
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true
                                onClicked: {
                                    root.deskStatus.markRead(index)
                                    if (modelData.image) Qt.openUrlExternally("file://" + modelData.image)
                                }
                                PlasmaCore.ToolTipArea {
                                    anchors.fill: parent
                                    mainText: modelData.title
                                    subText: modelData.text + "\n\n" + new Date(modelData.time).toLocaleString(Qt.locale(root.lang), Locale.ShortFormat)
                                        + (modelData.image ? "\n" + root.tr("inbox.tipImage") : "")
                                }
                                RowLayout {
                                    anchors.fill: parent
                                    spacing: Kirigami.Units.smallSpacing
                                    // unread: a dot in the highlight color
                                    Rectangle {
                                        Layout.preferredWidth: Kirigami.Units.smallSpacing * 1.5
                                        Layout.preferredHeight: Kirigami.Units.smallSpacing * 1.5
                                        radius: width / 2
                                        color: Kirigami.Theme.highlightColor
                                        opacity: inboxRow.modelData.read ? 0 : 1
                                    }
                                    Image {
                                        visible: !!inboxRow.modelData.image && status !== Image.Error
                                        source: inboxRow.modelData.image ? "file://" + inboxRow.modelData.image : ""
                                        asynchronous: true
                                        fillMode: Image.PreserveAspectCrop
                                        sourceSize.height: height * 2
                                        Layout.preferredHeight: tileGrid.batteryRowHeight - 2
                                        Layout.preferredWidth: Layout.preferredHeight * 4 / 3
                                    }
                                    PlasmaComponents3.Label {
                                        text: inboxRow.modelData.title
                                        visible: !!text
                                        font.pointSize: root.defaultPt
                                        font.weight: inboxRow.modelData.read ? Font.Normal : Font.DemiBold
                                        color: root.labelColor
                                        Layout.maximumWidth: parent.width * 0.35
                                        elide: Text.ElideRight
                                    }
                                    PlasmaComponents3.Label {
                                        text: inboxRow.modelData.text
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        textFormat: Text.PlainText
                                        font.pointSize: root.defaultPt
                                        color: root.labelColor
                                        opacity: inboxRow.modelData.read ? 0.7 : 1
                                        Layout.fillWidth: true
                                    }
                                    PlasmaComponents3.Label {
                                        text: TimeAgo.ago(root.lang, inboxRow.modelData.time, root.now)
                                        font.pointSize: root.smallPt
                                        color: root.labelColor
                                        opacity: 0.7
                                    }
                                }
                            }
                        }
                        MouseArea {
                            visible: tileGrid.inboxList.length > tileGrid.inboxRowsShown
                            width: parent.width
                            height: tileGrid.batteryRowHeight
                            cursorShape: Qt.PointingHandCursor
                            onClicked: tileGrid.inboxExpanded = !tileGrid.inboxExpanded
                            PlasmaComponents3.Label {
                                anchors.fill: parent
                                text: tileGrid.inboxExpanded ? root.tr("problems.less") : root.tr("problems.more", tileGrid.inboxList.length - tileGrid.inboxRows.length)
                                font.pointSize: root.smallPt
                                color: root.labelColor
                                opacity: 0.8
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }

                // Home Assistant's notifications, repairs and updates; each count opens its page
                Rectangle {
                    visible: opacity > 0
                    opacity: tileGrid.showHaMessages ? 1 : 0
                    Behavior on opacity {
                        enabled: root.animationDuration > 0
                        NumberAnimation { duration: root.animationDuration }
                    }
                    x: tileGrid.haPosition.x
                    y: tileGrid.haPosition.y
                    width: tileGrid.haPosition.width
                    height: tileGrid.haPosition.height
                    radius: root.look.tileRadius
                    color: "transparent"
                    TileFrame {
                        anchors.fill: parent
                    }
                    RowLayout {
                        layer.enabled: root.contentEffectOn
                        layer.effect: root.contentEffect
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.smallSpacing
                        spacing: Kirigami.Units.largeSpacing
                        DynamicIcon {
                            name: "mdi:home-assistant"
                            color: root.accentColor
                            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                        }
                        Repeater {
                            model: [
                                { count: root.haMessages?.notificationCount ?? 0, key: "ha.notifications", path: "" },
                                { count: root.haMessages?.repairCount ?? 0, key: "ha.repairs", path: "/config/repairs" },
                                { count: root.haMessages?.updateCount ?? 0, key: "ha.updates", path: "/config/updates" }
                            ].filter(m => m.count > 0)
                            delegate: PlasmaComponents3.Label {
                                text: root.tr(modelData.key, modelData.count)
                                font.pointSize: root.defaultPt
                                color: root.labelColor
                                font.underline: countArea.containsMouse
                                MouseArea {
                                    id: countArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.openUrlExternally(root.url + modelData.path)
                                }
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }
                }

                Repeater {
                    model: tileGrid.headings
                    delegate: Item {
                        x: modelData.x
                        y: modelData.y
                        width: modelData.width
                        height: modelData.height
                        PlasmaComponents3.Label {
                            id: headingLabel
                            anchors.left: parent.left
                            anchors.leftMargin: Kirigami.Units.smallSpacing
                            anchors.bottom: headingLine.top
                            anchors.bottomMargin: 2
                            text: modelData.text
                            font.pointSize: root.defaultPt * 1.1
                            font.weight: Font.DemiBold
                            color: root.labelColor
                            elide: Text.ElideRight
                            width: parent.width - Kirigami.Units.smallSpacing
                        }
                        Rectangle {
                            id: headingLine
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Kirigami.Units.smallSpacing
                            height: 1
                            color: root.labelColor
                            opacity: 0.25
                        }
                    }
                }

                Rectangle {
                    visible: opacity > 0
                    opacity: tileGrid.okCount > 0 ? 1 : 0
                    Behavior on opacity {
                        enabled: root.animationDuration > 0
                        NumberAnimation { duration: root.animationDuration }
                    }
                    x: tileGrid.okPosition.x
                    y: tileGrid.okPosition.y
                    width: tileGrid.okPosition.width
                    height: tileGrid.okPosition.height
                    radius: root.look.tileRadius
                    color: root.tileBackgrounds ? "transparent"
                        : Qt.rgba(root.okColor.r, root.okColor.g, root.okColor.b, 0.12)
                    TileFrame {
                        visible: root.tileBackgrounds
                        anchors.fill: parent
                    }
                    RowLayout {
                        layer.enabled: root.contentEffectOn
                        layer.effect: root.contentEffect
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.smallSpacing
                        Kirigami.Icon {
                            source: "checkmark"
                            color: root.okColor
                            isMask: true
                            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                        }
                        PlasmaComponents3.Label {
                            text: tileGrid.okCount === 1 ? root.tr("ok.one") : root.tr("ok.many", tileGrid.okCount)
                            font.pointSize: root.defaultPt
                            color: root.okColor
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }
    }

    // Right-click menu of a tile; created when first needed (it is a native menu)
    QtObject {
        id: tileMenu
        property var menu: null
        function openFor(visualParent, index, entityId, name, colspan, level, x, y) {
            if (!menu) menu = tileMenuComponent.createObject(tileMenu)
            menu.index = index
            menu.entityId = entityId
            menu.name = name
            menu.colspan = colspan
            menu.level = level ?? 0
            menu.visualParent = visualParent
            menu.open(x, y)
        }
    }

    Component {
        id: tileMenuComponent
        PlasmaExtras.Menu {
            id: menu
            property int index: -1
            property string entityId
            property string name
            property real colspan: 1
            property int level: 0
            readonly property bool acknowledged: { root.acknowledged; return root.isAcknowledged(entityId) }
            // locked widgets (Plasma "Lock widgets") cannot be changed
            readonly property bool editable: !plasmoid.immutable

            // only while the tile warns: quiet it until it was OK again
            PlasmaExtras.MenuItem {
                visible: menu.level > 0 || menu.acknowledged
                text: menu.acknowledged ? root.tr("menu.unacknowledge") : root.tr("menu.acknowledge")
                icon: menu.acknowledged ? "notifications" : "checkmark"
                onClicked: root.setAcknowledged(menu.entityId, !menu.acknowledged)
            }
            PlasmaExtras.MenuItem {
                text: root.tr("menu.edit")
                icon: "document-edit"
                enabled: menu.editable
                onClicked: root.editTile(menu.index)
            }
            PlasmaExtras.MenuItem {
                text: root.tr("menu.width")
                section: true
            }
            PlasmaExtras.MenuItem {
                text: root.tr("item.widthHalf")
                checkable: true
                checked: menu.colspan === 0.5
                enabled: menu.editable
                onClicked: root.updateTile(menu.index, { colspan: 0.5 })
            }
            PlasmaExtras.MenuItem {
                text: root.tr("menu.width1")
                checkable: true
                checked: menu.colspan === 1
                enabled: menu.editable
                onClicked: root.updateTile(menu.index, { colspan: undefined })
            }
            PlasmaExtras.MenuItem {
                text: root.tr("menu.width2")
                checkable: true
                checked: menu.colspan === 2
                enabled: menu.editable
                onClicked: root.updateTile(menu.index, { colspan: 2 })
            }
            PlasmaExtras.MenuItem {
                separator: true
            }
            PlasmaExtras.MenuItem {
                text: root.tr("menu.history")
                icon: "view-history"
                enabled: !!root.url
                onClicked: Qt.openUrlExternally(`${root.url}/history?entity_id=${encodeURIComponent(menu.entityId)}`)
            }
            PlasmaExtras.MenuItem {
                text: root.tr("menu.remove")
                icon: "edit-delete"
                enabled: menu.editable
                onClicked: {
                    const w = removeWindowComponent.createObject(root, {
                        index: menu.index,
                        question: root.tr("menu.removeQuestion", menu.name || menu.entityId)
                    })
                    w.closing.connect(() => w.destroy())
                    w.show()
                    w.requestActivate()
                }
            }
            PlasmaExtras.MenuItem {
                separator: true
            }
            PlasmaExtras.MenuItem {
                text: root.tr("menu.configure")
                icon: "configure"
                enabled: menu.editable
                onClicked: plasmoid.internalAction("configure").trigger()
            }
        }
    }

    // Own confirmation window: Qt's MessageDialog shows every button twice under KDE
    Component {
        id: removeWindowComponent
        Window {
            id: removeWindow
            property int index: -1
            property string question
            title: root.tr("menu.removeTitle")
            // application colors, not the Plasma theme (see TileEditWindow)
            Kirigami.Theme.colorSet: Kirigami.Theme.Window
            Kirigami.Theme.inherit: false
            flags: Qt.Dialog
            modality: Qt.ApplicationModal
            color: Kirigami.Theme.backgroundColor
            width: Kirigami.Units.gridUnit * 24
            height: content.implicitHeight + Kirigami.Units.largeSpacing * 2
            minimumWidth: width
            minimumHeight: height

            Shortcut {
                sequences: [StandardKey.Cancel]
                onActivated: removeWindow.close()
            }

            ColumnLayout {
                id: content
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing
                RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: "dialog-warning"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.large
                        Layout.preferredHeight: Kirigami.Units.iconSizes.large
                        Layout.alignment: Qt.AlignTop
                    }
                    Label {
                        text: removeWindow.question
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
                DialogButtonBox {
                    Layout.fillWidth: true
                    Button {
                        text: root.tr("menu.removeYes")
                        icon.name: "edit-delete"
                        DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
                    }
                    Button {
                        text: root.tr("menu.removeNo")
                        icon.name: "dialog-cancel"
                        DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
                    }
                    onAccepted: {
                        root.removeTile(removeWindow.index)
                        removeWindow.close()
                    }
                    onRejected: removeWindow.close()
                }
            }
        }
    }

    Loader {
        width: parent.width
        anchors.centerIn: parent
        active: ClientFactory.error
        sourceComponent: PlasmaExtras.PlaceholderMessage {
            text: root.tr("error.ws")
            explanation: ClientFactory.errorString().split(/\d+:\s+/)?.[1]
            iconName: "error"
            helpfulAction: Action {
                icon.name: "link"
                text: root.tr("error.requirements")
                onTriggered: Qt.openUrlExternally(`${plasmoid.metaData.website}/tree/v${plasmoid.metaData.version}#requirements`)
            }
        }
    }

    Loader {
        anchors.centerIn: parent
        active: plasmoid.configurationRequired
            && (plasmoid.formFactor === PlasmaCore.Types.Vertical
            || plasmoid.formFactor === PlasmaCore.Types.Horizontal)
        sourceComponent: PlasmaComponents3.Button {
            icon.name: "configure"
            text: root.tr("configure")
            onClicked: plasmoid.internalAction("configure").trigger()
        }
    }
}
