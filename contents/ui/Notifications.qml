import QtQuick

import org.kde.notification

import "components"

BaseObject {
    Component {
        id: notificationComponent
        Notification {
            componentName: "plasma_workspace"
            eventId: "notification"
            title: plasmoid.title
            iconName: plasmoid.icon
            autoDelete: true
        }
    }

    // `urls`: files to show with the notification (Plasma shows a picture as a preview)
    function createNotification(text, title, urls) {
        const props = title ? { text, title } : { text }
        if (urls?.length) props.urls = urls
        notificationComponent.createObject(root, props)?.sendEvent()
    }
}