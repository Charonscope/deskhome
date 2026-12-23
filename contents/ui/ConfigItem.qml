import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQControls
import org.kde.iconthemes as KIconThemes

import "components"
import "../code/formatter.mjs" as Formatter
import "../code/attributesBlacklist.mjs" as Ab
import "../code/i18n.mjs" as I18n

Kirigami.FormLayout {
    id: form
    function tr(key, ...args) { return I18n.tr(plasmoid.configuration.language, key, ...args) }
    property var item
    readonly property var source: item.entity_id && entities[item.entity_id] || {}
    readonly property list<string> itemServiceNames: services.getNames(item.domain)
    // Suggestions with display name and area, so entities can be found without knowing their id
    function entityChoices(filter) {
        const areaOf = entityAreas?.areaOf || {}
        return Object.keys(entities).filter(id => !filter || filter(id)).sort().map(id => ({
            value: id,
            title: entities[id].attributes?.friendly_name || id,
            subtitle: areaOf[id] ? `${id} · ${areaOf[id]}` : id
        }))
    }

    TextField {
        Kirigami.FormData.label: tr("item.entity")
        text: item.entity_id
        placeholderText: tr("item.entitySearch")
        onEditingFinished: {
            item.entity_id = text
            itemChanged()
        }
        Autocompletion {
            model: form.entityChoices()
        }
    }

    HelpRow {
        Kirigami.FormData.label: tr("item.precision")
        visible: !isNaN(+source.state) && !attributeSelector.enabled
        help: tr("help.item.precision")
        RestorableComboBox {
            readonly property int steps: 7
            // undefined = automatic (about three significant digits), -1 = exactly as HA sends it
            model: [{
                text: tr("item.precisionAuto", Formatter.formatIfNumber(source.state, Formatter.getDefaultPrecision(String(source.state ?? "")))),
                value: undefined
            }, {
                text: tr("item.precisionRaw", source.state),
                value: -1
            }, ...Array.from({ length: steps }, (_, i) => ({
                text: Formatter.formatIfNumber(source.state, i),
                value: i
            }))]
            textRole: "text"
            valueRole: "value"
            onActivated: item.value_number_precision = currentValue
            initialValue: item.value_number_precision
        }
    }

    CheckableFormControl {
        Kirigami.FormData.label: tr("item.attribute")
        visible: attributeSelector.model?.length > 0
        checked: ~attributeSelector.currentIndex
        RestorableComboBox {
            id: attributeSelector
            model: source.attributes ? Ab.filter(Object.keys(source.attributes)).sort() : []
            onActivated: index => item.attribute = model[index]
            initialValue: item.attribute
            onEnabledChanged: !enabled && activated(-1)
        }
    }

    TextField {
        text: item.name || ''
        placeholderText: source.attributes?.friendly_name || ''
        onTextChanged: item.name = text
        Kirigami.FormData.label: tr("item.name")
    }

    HelpRow {
        Kirigami.FormData.label: tr("item.heading")
        help: tr("help.item.heading")
        TextField {
            text: item.heading || ''
            placeholderText: tr("item.headingPlaceholder")
            onTextChanged: item.heading = text.trim() || undefined
        }
    }

    Row {
        Kirigami.FormData.label: tr("item.icon")
        spacing: Kirigami.Units.smallSpacing
        TextField {
            id: iconName
            text: item.icon || ''
            placeholderText: source.attributes?.icon || 'mdi: | plasma:'
            onTextChanged: item.icon = text
        }
        DynamicIcon {
            name: iconName.text || iconName.placeholderText
            height: iconName.height
            width: height
        }
        // pick from the bundled Material Design icons …
        ToolButton {
            icon.name: "view-list-icons"
            text: tr("icon.pick")
            display: AbstractButton.IconOnly
            ToolTip.text: text
            ToolTip.visible: hovered
            onClicked: {
                iconPicker.current = iconName.text
                iconPicker.open()
            }
        }
        // … or from the system icon theme (KDE's own icon dialog, created on first use)
        ToolButton {
            icon.name: "preferences-desktop-icons"
            text: tr("icon.pickSystem")
            display: AbstractButton.IconOnly
            ToolTip.text: text
            ToolTip.visible: hovered
            onClicked: {
                systemIcons.active = true
                systemIcons.item.open()
            }
        }
        IconPicker {
            id: iconPicker
            onPicked: icon => iconName.text = icon
        }
        Loader {
            id: systemIcons
            active: false
            sourceComponent: KIconThemes.IconDialog {
                onIconNameChanged: name => {
                    if (name) iconName.text = "plasma:" + name
                }
            }
        }
    }

    HelpRow {
        Kirigami.FormData.label: tr("item.notify")
        help: tr("help.item.notify")
        CheckBox {
            checked: !!item.notify
            onCheckedChanged: item.notify = checked
        }
    }

    // --- Tile options (DeskHome) ---
    readonly property bool sourceIsNumber: source.state !== undefined && source.state !== '' && !isNaN(+source.state)

    function parseNumber(text) {
        const t = text.trim().replace(',', '.')
        return t === '' || isNaN(+t) ? undefined : +t
    }

    component NumberField: TextField {
        property string key
        text: form.item[key] ?? ''
        placeholderText: '–'
        implicitWidth: Kirigami.Units.gridUnit * 5
        validator: RegularExpressionValidator { regularExpression: /^-?\d*([.,]\d*)?$/ }
        onTextChanged: form.item[key] = form.parseNumber(text)
    }

    Item {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: tr("item.tile")
    }

    HelpRow {
        Kirigami.FormData.label: tr("item.tileType")
        help: tr("help.item.tileType")
        ComboBox {
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "auto", text: tr("item.type.auto") },
                { value: "sensor", text: tr("item.type.sensor") },
                { value: "combo", text: tr("item.type.combo") },
                { value: "switch", text: tr("item.type.switch") },
                { value: "status", text: tr("item.type.status") },
                { value: "thermostat", text: tr("item.type.thermostat") },
                { value: "gauge", text: tr("item.type.gauge") },
                { value: "simple", text: tr("item.type.simple") }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(item.tile || "auto"))
            onActivated: {
                item.tile = currentValue === "auto" ? undefined : currentValue
                form.tileType = currentValue
            }
        }
    }

    property string tileType: item.tile || "auto"

    // status and switch tiles look like the simple tile: state on top, name below
    HelpRow {
        Kirigami.FormData.label: tr("item.layout")
        visible: form.tileType === "switch" || form.tileType === "status" || (form.tileType === "auto" && !sourceIsNumber)
        help: tr("help.item.stateFirst")
        CheckBox {
            text: tr("item.stateFirst")
            checked: !!item.state_first
            onCheckedChanged: item.state_first = checked || undefined
        }
    }

    // right under the tile type, so the full-scale value is easy to find
    HelpRow {
        Kirigami.FormData.label: tr("item.gaugeScale")
        visible: form.tileType === "gauge"
        help: tr("help.item.gaugeScale")
        NumberField { key: "gauge_min" }
        Label { text: "–" }
        NumberField { key: "gauge_max" }
    }

    HelpRow {
        Kirigami.FormData.label: tr("item.secondEntity")
        visible: form.tileType === "combo"
        help: tr("item.secondHint")
        TextField {
            text: item.second_entity_id || ""
            placeholderText: "sensor.…"
            onTextChanged: item.second_entity_id = text.trim() || undefined
            Autocompletion {
                model: form.entityChoices(e => e.startsWith("sensor.") || e.startsWith("number.") || e.startsWith("input_number."))
            }
        }
    }

    HelpRow {
        Kirigami.FormData.label: tr("item.width")
        help: tr("item.widthHint")
        ComboBox {
            textRole: "text"
            valueRole: "value"
            model: [
                { value: 0.5, text: tr("item.widthHalf") },
                { value: 1, text: "1" },
                { value: 2, text: "2" },
                { value: 3, text: "3" },
                { value: 4, text: "4" }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(+item.colspan || 1))
            onActivated: item.colspan = currentValue === 1 ? undefined : currentValue
        }
    }

    HelpRow {
        Kirigami.FormData.label: tr("item.history")
        visible: sourceIsNumber
        help: tr("help.item.history")
        ComboBox {
            textRole: "text"
            valueRole: "value"
            model: [
                { value: 0, text: tr("item.historyOff") },
                { value: 1, text: tr("item.hour") },
                { value: 6, text: tr("item.hours", 6) },
                { value: 12, text: tr("item.hours", 12) },
                { value: 24, text: tr("item.hours", 24) },
                { value: 48, text: tr("item.hours", 48) },
                { value: 168, text: tr("item.days", 7) }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(item.history_hours ?? 24))
            onActivated: item.history_hours = currentValue === 24 ? undefined : currentValue
        }
    }

    CheckBox {
        visible: sourceIsNumber
        text: tr("item.graphLog")
        checked: !!item.graph_log
        onCheckedChanged: item.graph_log = checked || undefined
    }

    Item {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: tr("item.statusTitle")
    }

    HelpRow {
        Kirigami.FormData.label: tr("item.warn")
        visible: sourceIsNumber
        help: tr("help.item.thresholds")
        NumberField { key: "warn_below" }
        NumberField { key: "warn_above" }
    }

    Row {
        Kirigami.FormData.label: tr("item.crit")
        visible: sourceIsNumber
        spacing: Kirigami.Units.smallSpacing
        NumberField { key: "crit_below" }
        NumberField { key: "crit_above" }
    }

    HelpRow {
        Kirigami.FormData.label: tr("item.okStates")
        visible: !sourceIsNumber
        help: tr("help.item.okStates")
        TextField {
            text: item.ok_states || ''
            placeholderText: sourceIsNumber ? "" : tr("item.okStatesHint")
            onTextChanged: item.ok_states = text.trim() || undefined
        }
    }

    HelpRow {
        Kirigami.FormData.label: tr("item.hideWhenOk")
        help: tr("help.item.hideWhenOk")
        CheckBox {
            checked: !!item.hide_when_ok
            onCheckedChanged: item.hide_when_ok = checked || undefined
        }
    }

    // Status shown in the colors instead of (or besides) the border, e.g. a price in three colors
    HelpRow {
        Kirigami.FormData.label: tr("item.statusShow")
        help: tr("item.statusHint")
        CheckBox {
            text: tr("item.levelOk")
            checked: !!item.level_ok
            onCheckedChanged: item.level_ok = checked || undefined
        }
    }
    CheckBox {
        text: tr("item.levelLabel")
        checked: !!item.level_label
        onCheckedChanged: item.level_label = checked || undefined
    }
    CheckBox {
        text: tr("item.blink")
        checked: !!item.blink
        onCheckedChanged: item.blink = checked || undefined
    }

    // Color ranges: from–to with a color each; they color value, line and gauge arc
    Item {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: tr("item.rangesTitle")
    }

    // edited as a copy; every change is written back to the tile (empty list = no ranges)
    property var rangeList: (item.ranges || []).map(r => Object.assign({}, r))
    function setRanges(list) {
        rangeList = list
        item.ranges = list.length ? list.map(r => Object.assign({}, r)) : undefined
    }
    function updateRange(i, changes) {
        const list = rangeList.map(r => Object.assign({}, r))
        Object.assign(list[i], changes)
        setRanges(list)
    }

    Repeater {
        model: form.rangeList.length
        delegate: RowLayout {
            required property int index
            readonly property var range: form.rangeList[index] || {}
            Kirigami.FormData.label: index === 0 ? tr("item.ranges") : ""
            spacing: Kirigami.Units.smallSpacing
            TextField {
                text: range.from ?? ""
                placeholderText: tr("item.rangeOpen")
                implicitWidth: Kirigami.Units.gridUnit * 5
                validator: RegularExpressionValidator { regularExpression: /^-?\d*([.,]\d*)?$/ }
                onEditingFinished: form.updateRange(index, { from: form.parseNumber(text) })
            }
            Label { text: "–" }
            TextField {
                text: range.to ?? ""
                placeholderText: tr("item.rangeOpen")
                implicitWidth: Kirigami.Units.gridUnit * 5
                validator: RegularExpressionValidator { regularExpression: /^-?\d*([.,]\d*)?$/ }
                onEditingFinished: form.updateRange(index, { to: form.parseNumber(text) })
            }
            KQControls.ColorButton {
                color: range.color || "#4caf50"
                showAlphaChannel: false
                onAccepted: c => form.updateRange(index, { color: c.toString() })
            }
            ToolButton {
                icon.name: "list-remove"
                text: tr("item.removeRange")
                display: AbstractButton.IconOnly
                ToolTip.text: text
                ToolTip.visible: hovered
                onClicked: form.setRanges(form.rangeList.filter((_, i) => i !== index))
            }
        }
    }

    HelpRow {
        Kirigami.FormData.label: form.rangeList.length ? "" : tr("item.ranges")
        help: tr("help.item.ranges")
        Button {
            icon.name: "list-add"
            text: tr("item.addRange")
            // new ranges follow on from the last one: green, then orange, then red
            onClicked: {
                const colors = ["#4caf50", "#ff9800", "#e53935"]
                const last = form.rangeList[form.rangeList.length - 1]
                form.setRanges(form.rangeList.concat([{ from: last?.to, color: colors[Math.min(form.rangeList.length, 2)] }]))
            }
        }
    }

    // Own colors of this tile; unticked = the global colors from Appearance
    Item {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: tr("item.colors")
    }

    component ColorOverride: HelpRow {
        property string key
        // starting color when the own color is switched on
        property color fallback: Kirigami.Theme.textColor
        CheckBox {
            id: own
            text: tr("look.customColor")
            checked: !!item[key]
            onToggled: item[key] = checked ? button.color.toString() : undefined
        }
        KQControls.ColorButton {
            id: button
            enabled: own.checked
            showAlphaChannel: false
            color: item[key] || fallback
            onColorChanged: if (own.checked) item[key] = color.toString()
        }
    }

    ColorOverride {
        key: "value_color"
        Kirigami.FormData.label: tr("look.valueColor")
        help: tr("item.colorsHint")
    }
    ColorOverride {
        key: "label_color"
        Kirigami.FormData.label: tr("look.labelColor")
    }
    ColorOverride {
        key: "second_color"
        visible: form.tileType === "combo"
        Kirigami.FormData.label: tr("look.secondColor")
    }
    ColorOverride {
        key: "second_graph_color"
        visible: form.tileType === "combo"
        Kirigami.FormData.label: tr("item.secondLineColor")
    }
    ColorOverride {
        key: "graph_color"
        Kirigami.FormData.label: tr("look.lineColor")
    }
    ColorOverride {
        key: "bg_color"
        fallback: Kirigami.Theme.backgroundColor
        Kirigami.FormData.label: tr("look.bgColor")
    }
    RowLayout {
        Kirigami.FormData.label: tr("look.opacity")
        CheckBox {
            id: ownOpacity
            text: tr("item.ownValue")
            checked: item.bg_opacity !== undefined && item.bg_opacity !== null
            onToggled: item.bg_opacity = checked ? opacitySlider.value : undefined
        }
        Slider {
            id: opacitySlider
            enabled: ownOpacity.checked
            from: 0
            to: 100
            stepSize: 5
            snapMode: Slider.SnapAlways
            value: item.bg_opacity ?? plasmoid.configuration.tileOpacity ?? 78
            onMoved: item.bg_opacity = value
            Layout.preferredWidth: Kirigami.Units.gridUnit * 8
        }
        Label {
            text: Math.round(opacitySlider.value) + " %"
            opacity: ownOpacity.checked ? 1 : 0.5
        }
    }

    component ServiceSelector: CheckableFormControl {
        visible: !!serviceSelector.count
        checked: ~serviceSelector.currentIndex
        property alias service: serviceSelector.currentValue
        property alias initialValue: serviceSelector.initialValue
        property var serviceFilter
        RestorableComboBox {
            id: serviceSelector
            model: serviceFilter ? itemServiceNames.filter(serviceFilter) : itemServiceNames
            onEnabledChanged: if (!enabled) currentIndex = -1
        }
    }

    function assignAction(action, part) {
        item[action] = Object.assign({}, item[action], part)
    }

    Item {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: tr("item.controlTitle")
    }

    HelpRow {
        help: tr("help.item.actions")
        CheckBox {
            text: tr("item.readOnlyText")
            checked: !!item.read_only
            onCheckedChanged: item.read_only = checked || undefined
        }
    }

    HelpRow {
        help: tr("help.item.confirm")
        CheckBox {
            text: tr("item.confirmText")
            checked: !!item.confirm
            enabled: !item.read_only
            onCheckedChanged: item.confirm = checked || undefined
        }
    }

    ServiceSelector {
        Kirigami.FormData.label: tr("item.click")
        initialValue: item.default_action?.service
        onServiceChanged: assignAction('default_action', { service })
    }

    ServiceSelector {
        Kirigami.FormData.label: tr("item.dclick")
        initialValue: item.dclick_action?.service
        onServiceChanged: assignAction('dclick_action', { service })
    }

    ServiceSelector {
        id: scrollActionSelector
        Kirigami.FormData.label: tr("item.scroll")
        serviceFilter: k => getNumberFields(k).length
        initialValue: item.scroll_action?.service
        onServiceChanged: assignAction('scroll_action', { service })

        RestorableComboBox {
            model: getNumberFields(scrollActionSelector.service).map(e => e.name)
            onCurrentValueChanged: assignAction('scroll_action', { data_field: currentValue })
            initialValue: item.scroll_action?.data_field
            fallbackIndex: 0
        }
    }

    function getNumberFields(serviceName) {
        if (!serviceName) return []
        return services.getService(item.domain, serviceName)
            .filterFields(f => f.isNumber() && f.isApplicableTo(source) && f.hasCorrespondingAttribute(source), true)
    }
}