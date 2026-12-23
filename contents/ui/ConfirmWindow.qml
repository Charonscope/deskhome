import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window

import org.kde.kirigami as Kirigami

import "../code/i18n.mjs" as I18n

// Failsafe: asks before a tile with "Ask before triggering" runs its action.
// "Yes" stays disabled for a moment, so a double click (or a click too many) on the
// tile cannot confirm it; the focus starts on "Cancel", so Enter cancels too.
Window {
    id: window
    property string name
    property string actionText
    // seconds until "Yes" can be clicked
    property int waitSeconds: 2
    signal confirmed()

    function tr(key, ...args) { return I18n.tr(plasmoid.configuration.language, key, ...args) }

    title: tr("confirm.title")
    width: Kirigami.Units.gridUnit * 24
    height: layout.implicitHeight + 2 * Kirigami.Units.largeSpacing
    minimumWidth: Kirigami.Units.gridUnit * 18
    // application colors, not the Plasma theme (see TileEditWindow)
    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.inherit: false
    color: Kirigami.Theme.backgroundColor
    flags: Qt.Dialog | Qt.WindowStaysOnTopHint
    modality: Qt.ApplicationModal

    Shortcut {
        sequences: [StandardKey.Cancel]
        onActivated: window.close()
    }

    Timer {
        interval: 1000
        repeat: true
        running: window.waitSeconds > 0
        onTriggered: window.waitSeconds--
    }

    ColumnLayout {
        id: layout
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
                text: window.tr("confirm.question", window.name, window.actionText)
                wrapMode: Text.Wrap
                font.weight: Font.DemiBold
                Layout.fillWidth: true
                Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: Kirigami.Units.smallSpacing
            Button {
                id: cancelButton
                text: window.tr("confirm.cancel")
                icon.name: "dialog-cancel"
                focus: true
                onClicked: window.close()
            }
            Button {
                text: window.waitSeconds > 0 ? window.tr("confirm.yesWait", window.waitSeconds) : window.tr("confirm.yes")
                icon.name: "dialog-ok"
                enabled: window.waitSeconds <= 0
                onClicked: {
                    window.confirmed()
                    window.close()
                }
            }
        }
    }

    Component.onCompleted: cancelButton.forceActiveFocus()
}
