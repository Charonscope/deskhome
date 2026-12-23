import QtQuick
import QtQuick.Effects

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

import "."
import "../code/defaults.mjs" as Defaults
import "../code/i18n.mjs" as I18n
import "../code/backup.mjs" as Backup
import "../code/timeago.mjs" as TimeAgo
import "components"

PlasmoidItem {
    id: root
    compactRepresentation: CompactRepresentation {}
    fullRepresentation: FullRepresentation {}
    Plasmoid.backgroundHints: PlasmaCore.Types.StandardBackground | PlasmaCore.Types.ConfigurableBackground
    Plasmoid.configurationRequired: !ClientFactory.error && !(url && ha?.token && store.items.length)
    Plasmoid.busy: !ClientFactory.error && !plasmoid.configurationRequired && !store.initialized
    toolTipMainText: ""
    toolTipSubText: connectionLost ? connectionMessage : ""
    
    readonly property string url: plasmoid.configuration.url
    readonly property var look: plasmoid.configuration
    readonly property string lang: I18n.resolve(plasmoid.configuration.language)
    function tr(key, ...args) { return I18n.tr(lang, key, ...args) }
    readonly property color tileFillColor: tileBackgrounds ? Qt.rgba(palette.background.r, palette.background.g, palette.background.b, look.tileOpacity / 100) : "transparent"

    Palette {
        id: palette
        look: root.look
    }
    readonly property alias accentColor: palette.accent
    readonly property alias textColor: palette.text
    readonly property alias mutedColor: palette.muted
    readonly property alias okColor: palette.ok
    readonly property alias warnColor: palette.warn
    readonly property alias critColor: palette.crit
    readonly property alias valueColor: palette.value
    readonly property alias labelColor: palette.label
    readonly property alias labelOpacity: palette.labelOpacity
    readonly property alias graphLineColor: palette.graph
    function levelColor(level, okColor) { return palette.levelColor(level, okColor) }
    readonly property alias secondColor: palette.second
    readonly property alias valueWeight: palette.valueWeight
    function tileValueColor(e) { return palette.tileValue(e) }
    function tileLabelColor(e) { return palette.tileLabel(e) }
    function tileLabelOpacity(e) { return palette.tileLabelOpacity(e) }
    function tileGraphColor(e) { return palette.tileGraph(e) }
    function tileSecondColor(e) { return palette.tileSecond(e) }
    function tileSecondGraphColor(e) { return palette.tileSecondGraph(e) }
    function tileLevelValueColor(e) { return palette.tileLevelValue(e) }
    // a tile's own background color and opacity (own tile style only)
    function tileFill(e) {
        if (!tileBackgrounds) return "transparent"
        const c = Qt.color(e?.bg_color || palette.background)
        const opacity = e?.bg_opacity >= 0 ? e.bg_opacity : look.tileOpacity
        return Qt.rgba(c.r, c.g, c.b, opacity / 100)
    }

    // Home Assistant themes are loaded only when they are the color source
    function loadThemes() {
        if (!palette.useHaTheme || !ha?.ready) return
        ha.getThemes().then(result => palette.haThemes = result, () => {})
    }
    Connections {
        target: palette
        function onUseHaThemeChanged() { root.loadThemes() }
    }
    Connections {
        target: root.ha
        function onReadyChanged() { root.loadThemes() }
    }
    // Transitions follow Plasma's animation speed (0 when animations are off there)
    readonly property int animationDuration: look.animations ? Kirigami.Units.longDuration : 0
    readonly property real tileScale: look.tileScale / 100
    // "5 min ago" texts, refreshed every 30 s; empty when the option is off
    property double now: Date.now()
    Timer {
        interval: 30000
        repeat: true
        // also for the problem list ("unavailable · 3 h ago")
        running: !!root.look.showLastChanged || problemWatch.enabled
        onTriggered: root.now = Date.now()
    }
    function ago(ms) { return look.showLastChanged ? TimeAgo.ago(lang, ms, now) : "" }
    // Label font size; above 100 % the tiles grow with it
    readonly property real labelScale: look.labelScale / 100
    readonly property real labelGrow: Math.max(1, labelScale)
    readonly property real defaultPt: Kirigami.Theme.defaultFont.pointSize * labelScale
    readonly property real smallPt: Kirigami.Theme.smallFont.pointSize * labelScale
    // Own tile style (default): DeskHome draws the tiles itself, so opacity, color, radius
    // and borders apply. Otherwise Plasma's button frames are used (fixed corners).
    readonly property bool tileBackgrounds: look.flat
    // Tile style (own tiles only, Appearance → Tile style), drawn by TileFrame
    readonly property string tileStyle: tileBackgrounds ? (look.tileStyle || "flat") : "flat"
    readonly property bool minimalStyle: tileStyle === "minimal" || tileStyle === "minimalDark"
    // round icon plates on glass, solid colored chips on bento
    readonly property string iconPlate: tileStyle === "glass" ? "round" : tileStyle === "bento" ? "chip" : ""
    // cockpit: fixed-width font for the tile content
    readonly property string tileFont: tileStyle === "cockpit" ? Kirigami.Theme.fixedWidthFont.family : ""
    // Shadow (glass) or halo (minimal) under the content. It is a shader effect; with software
    // rendering it would hide the content, so it is left out there.
    readonly property bool contentEffectOn: (tileStyle === "glass" || minimalStyle) && GraphicsInfo.api !== GraphicsInfo.Software
    readonly property Component contentEffect: Component {
        MultiEffect {
            shadowEnabled: true
            shadowColor: root.tileStyle === "minimalDark" ? "white" : "black"
            shadowOpacity: root.minimalStyle ? 1 : 0.9
            shadowBlur: root.minimalStyle ? 0.5 : 0.12
            shadowVerticalOffset: root.minimalStyle ? 0 : 1
            shadowHorizontalOffset: 0
        }
    }
    property Client ha

    // Connection banner: only after a short grace period, so a normal start or a brief
    // network hiccup does not flash it. A rejected token is reported right away.
    property bool connectionLost: false
    readonly property string connectionMessage: !ha ? ""
        : ha.authFailed ? tr("conn.auth")
        : tr("conn.lost", Qt.formatTime(ha.disconnectedSince || new Date(), "HH:mm"))

    function updateConnection() {
        if (!ha || ha.ready || !ha.configured) {
            connectionLost = false
            lostTimer.stop()
        } else if (ha.authFailed) {
            connectionLost = true
        } else if (!connectionLost && !lostTimer.running) {
            lostTimer.restart()
        }
    }

    Timer {
        id: lostTimer
        interval: 8000
        onTriggered: root.connectionLost = !!root.ha && root.ha.configured && !root.ha.ready
    }

    Connections {
        target: root.ha
        function onReadyChanged() { root.updateConnection() }
        function onAuthFailedChanged() { root.updateConnection() }
        function onConfiguredChanged() { root.updateConnection() }
    }

    onHaChanged: updateConnection()
    onUrlChanged: initClient(url)

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: tr("menu.open", url)
            icon.name: "open-link-symbolic"
            onTriggered: Qt.openUrlExternally(url)
        }
    ]

    Store {
        id: store
        items: Defaults.applyItemDefaults(JSON.parse(plasmoid.configuration.items))
        language: root.lang
        // the "yesterday" line needs one more day of history
        extraHistoryHours: plasmoid.configuration.graphYesterday ? 24 : 0
    }

    UpdateCheck {
        id: updates
        enabled: plasmoid.configuration.checkUpdates
        current: plasmoid.metaData.version
    }
    readonly property alias updates: updates
    // a closed hint stays closed until an even newer version appears
    readonly property bool updateHintVisible: updates.available && plasmoid.configuration.dismissedUpdate !== updates.latest
    function dismissUpdate() { plasmoid.configuration.dismissedUpdate = updates.latest }

    BatteryWatch {
        id: batteries
        client: root.ha
        threshold: plasmoid.configuration.batteryThreshold
    }
    readonly property alias batteries: batteries

    ProblemWatch {
        id: problemWatch
        client: root.ha
        unavailableMinutes: plasmoid.configuration.problemUnavailableMinutes
        stuckHours: plasmoid.configuration.problemStuckHours
        ignore: plasmoid.configuration.problemIgnore
    }
    readonly property alias problems: problemWatch
    // right-click on a problem: never list these entities again
    function ignoreProblem(entityIds) {
        const list = (plasmoid.configuration.problemIgnore || "").split(/[\s,;]+/).filter(p => p)
        for (const id of entityIds) if (!list.includes(id)) list.push(id)
        plasmoid.configuration.problemIgnore = list.join(", ")
    }

    HaMessages {
        id: haMessages
        client: root.ha
        showCounts: plasmoid.configuration.haCounts
        popups: plasmoid.configuration.haPopups
        notify: (title, message) => notifications.createNotification(message, title)
    }
    readonly property alias haMessages: haMessages

    // "Seen": a tile in warning/critical stays quiet (no border, pulse or blinking) until its
    // value has been OK again; kept across restarts
    readonly property var acknowledged: { try { return JSON.parse(plasmoid.configuration.acknowledged || "[]") } catch (e) { return [] } }
    function isAcknowledged(entityId) { return acknowledged.includes(entityId) }
    function setAcknowledged(entityId, on) {
        const list = acknowledged.filter(id => id !== entityId)
        if (on) list.push(entityId)
        plasmoid.configuration.acknowledged = JSON.stringify(list)
    }
    function releaseAcknowledged() {
        if (!acknowledged.length) return
        const stillBad = acknowledged.filter(id => {
            for (let i = 0; i < store.itemModel.count; i++) {
                const e = store.itemModel.get(i)
                if (e.entity_id === id) return e.level > 0
            }
            // tile removed: forget it
            return false
        })
        if (stillBad.length !== acknowledged.length) plasmoid.configuration.acknowledged = JSON.stringify(stillBad)
    }
    Connections {
        target: store.itemModel
        function onDataChanged() { if (store.initialized) root.releaseAcknowledged() }
    }

    Notifications {
        id: notifications
    }

    // Desk Status (beta): reports this computer to Home Assistant, runs the quick rules
    DeskStatus {
        id: deskStatus
        client: root.ha
        configuration: plasmoid.configuration
        lang: root.lang
        version: plasmoid.metaData.version
        notify: (title, text, urls) => notifications.createNotification(text, title, urls)
    }
    readonly property alias deskStatus: deskStatus

    // Changes from the tiles' right-click menu go straight into the tile list
    function tileConfigs() {
        return JSON.parse(plasmoid.configuration.items || "[]")
    }
    function saveTileConfigs(items) {
        // same format as the settings page: empty values are left out
        plasmoid.configuration.items = JSON.stringify(items, (_, value) => value || (value === 0 ? 0 : undefined))
        // keep the automatic backup file current, as the settings dialog does when saving
        if (plasmoid.configuration.autoBackupFile) {
            backupFile.writeKeepingCopies(plasmoid.configuration.autoBackupFile, Backup.backupData(plasmoid.configuration, JSON.parse(plasmoid.configuration.items)))
        }
    }
    File {
        id: backupFile
    }
    function updateTile(index, changes) {
        const items = tileConfigs()
        if (!items[index]) return
        items[index] = Object.assign({}, items[index], changes)
        saveTileConfigs(items)
    }
    function removeTile(index) {
        const items = tileConfigs()
        if (!items[index]) return
        items.splice(index, 1)
        saveTileConfigs(items)
    }
    function editTile(index) {
        const config = tileConfigs()[index]
        if (!config) return
        const component = Qt.createComponent("TileEditWindow.qml")
        if (component.status === Component.Error) {
            console.warn(component.errorString())
            return
        }
        const window = component.createObject(root, { index, config, ha })
        window.accepted.connect((i, changed) => {
            const items = tileConfigs()
            items[i] = changed
            saveTileConfigs(items)
        })
        window.closing.connect(() => window.destroy())
        window.show()
        window.requestActivate()
    }

    // failsafe: asks in its own window before a tile triggers its action;
    // only one window at a time, a second click just raises it again
    property var confirmWindow: null
    // (the action is sent from here: the tile may be rebuilt while the window is open)
    function confirmAction(name, actionText, action) {
        if (confirmWindow) {
            confirmWindow.raise()
            confirmWindow.requestActivate()
            return
        }
        const component = Qt.createComponent("ConfirmWindow.qml")
        if (component.status === Component.Error) {
            console.warn(component.errorString())
            return
        }
        const window = component.createObject(root, { name, actionText })
        confirmWindow = window
        window.confirmed.connect(() => ha?.callService(action))
        window.closing.connect(() => {
            confirmWindow = null
            window.destroy()
        })
        window.show()
        window.raise()
        window.requestActivate()
    }

    function initClient(url) {
        ha = url ? ClientFactory.getClient(root, url) : null
        store.setClient(ha)
        loadThemes()
    }
}