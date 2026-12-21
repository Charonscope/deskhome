// Checks the Desk Status logic without Plasma: reading the system values, the messages for
// Home Assistant's mobile app interface, lock events and the quick rules.
// Usage: QT_QPA_PLATFORM=offscreen qml tests/deskstatus.qml
import QtQuick

import "../contents/code/deskstatus.mjs" as DS

Item {
    property int failed: 0
    function check(name, actual, expected) {
        const ok = JSON.stringify(actual) === JSON.stringify(expected)
        console.log((ok ? "PASS " : "FAIL ") + name + (ok ? "" : ": got " + JSON.stringify(actual) + ", expected " + JSON.stringify(expected)))
        if (!ok) failed++
    }

    Component.onCompleted: {
        // ---- parse ----
        const first = DS.parse("SS=b false\nLH=no\nVOL=Volume: 0.45\nCPU=cpu  100 0 100 800 0 0 0 0 0 0\nMEM=1000 250 \n", null)
        check("unlocked", first.values.locked, false)
        check("status active", first.values.status, "active")
        check("volume", first.values.volume, 45)
        check("not muted", first.values.muted, false)
        check("no cpu on first call", first.values.cpu, undefined)
        check("memory", first.values.memory, 75)
        const second = DS.parse("SS=b false\nLH=no\nCPU=cpu  150 0 150 900 0 0 0 0 0 0", first.cpu)
        check("cpu from difference", second.values.cpu, 50)
        check("no volume without wpctl", second.values.volume, undefined)
        check("locked by screen saver", DS.parse("SS=b true\nLH=no", null).values.status, "locked")
        check("locked by logind", DS.parse("SS=\nLH=yes", null).values.locked, true)
        check("lock unknown", DS.parse("SS=\nLH=", null).values.locked, undefined)
        check("muted", DS.parse("VOL=Volume: 0.30 [MUTED]", null).values.muted, true)
        check("garbage", DS.parse("nonsense\n=x\nCPU=cpu a b", null).values, {})

        // ---- messages ----
        const reg = DS.registration({ deviceId: "id1", deviceName: "pc", version: "1.7.0" })
        check("registration", [reg.device_id, reg.app_id, reg.device_name, reg.supports_encryption], ["id1", "io.github.deskhome", "pc", false])
        const sensor = DS.registerSensor(DS.SENSORS.find(s => s.key === "cpu"), "pc CPU", 12)
        check("register cpu", sensor, { type: "register_sensor", data: { unique_id: "cpu", type: "sensor", name: "pc CPU", icon: "mdi:cpu-64-bit", state: 12, unit_of_measurement: "%", state_class: "measurement", entity_category: "diagnostic" } })
        check("register binary default", DS.registerSensor(DS.SENSORS.find(s => s.key === "locked"), "pc Locked").data.state, false)
        const upd = DS.updateStates({ status: "locked", locked: true, volume: 5 }, ["status", "locked", "cpu"])
        check("update", upd, { type: "update_sensor_states", data: [
            { unique_id: "status", type: "sensor", state: "locked", icon: "mdi:monitor-lock" },
            { unique_id: "locked", type: "binary_sensor", state: true, icon: "mdi:monitor-lock" }] })
        check("registration without push", reg.app_data, {})
        check("registration with push", DS.registration({ deviceId: "id1", deviceName: "pc", notify: true }).app_data, { push_websocket_channel: true })
        check("update registration", DS.updateRegistration({ deviceName: "pc", version: "1.9.0", notify: true }), { type: "update_registration", data: {
            app_data: { push_websocket_channel: true }, app_version: "1.9.0", device_name: "pc", manufacturer: "DeskHome", model: "Linux PC", os_version: "" } })
        check("push channel", DS.pushChannel("abc"), { type: "mobile_app/push_notification_channel", webhook_id: "abc", support_confirm: false })

        // ---- notifications ----
        check("notification", DS.notification({ message: " Waschmaschine fertig ", title: "Haushalt" }, "Home Assistant"), { title: "Haushalt", text: "Waschmaschine fertig", image: "" })
        check("notification without title", DS.notification({ message: "Hallo" }, "Home Assistant"), { title: "Home Assistant", text: "Hallo", image: "" })
        check("notification TTS", DS.notification({ message: "TTS", data: { tts_text: "Essen ist fertig" } }), { title: "Home Assistant", text: "Essen ist fertig", image: "" })
        check("notification image", DS.notification({ message: "Es klingelt", data: { image: "/api/camera_proxy/camera.tuer" } }).image, "/api/camera_proxy/camera.tuer")
        check("notification attachment", DS.notification({ message: "x", data: { attachment: { url: "/media/local/a.jpg" } } }).image, "/media/local/a.jpg")
        check("notification attachment video", DS.notification({ message: "x", data: { attachment: { url: "/media/local/a.mp4", "content-type": "mp4" } } }).image, "")
        check("image source path", DS.imageSource("/api/camera_proxy/camera.tuer", "http://ha:8123"), { path: "/api/camera_proxy/camera.tuer" })
        check("image source own url", DS.imageSource("http://ha:8123/media/local/a.jpg", "http://ha:8123/"), { path: "/media/local/a.jpg" })
        check("image source web", DS.imageSource("https://example.org/a.png", "http://ha:8123"), { url: "https://example.org/a.png" })
        check("image source other", [DS.imageSource("file:///etc/passwd"), DS.imageSource("//evil/x"), DS.imageSource("")], [null, null, null])
        check("sign path", DS.signPath("/media/local/a.jpg"), { type: "auth/sign_path", path: "/media/local/a.jpg", expires: 60 })
        // ---- inbox ----
        let inbox = DS.parseInbox("nonsense")
        check("inbox broken", inbox, [])
        for (let i = 0; i < 12; i++) inbox = DS.addToInbox(inbox, { title: "t" + i, text: "m" + i, image: "" }, 1000 + i)
        check("inbox size", inbox.length, DS.INBOX_SIZE)
        check("inbox newest first", [inbox[0].text, inbox[9].text], ["m11", "m2"])
        check("inbox unread", DS.unreadCount(inbox), 10)
        check("inbox mark one", DS.unreadCount(DS.markRead(inbox, 0)), 9)
        check("inbox mark all", DS.unreadCount(DS.markRead(inbox, -1)), 0)
        check("inbox round trip", DS.parseInbox(JSON.stringify(inbox)), inbox)
        check("inbox drops empty", DS.parseInbox(JSON.stringify([{ title: "x" }, null, { text: "ok", read: 1 }])), [{ time: 0, title: "", text: "ok", image: "", read: true }])
        check("download quotes url", DS.downloadCommand("http://x/a'b", "n-1").includes("'http://x/a'\\''b'"), true)
        check("notification clear", DS.notification({ message: "clear_notification", data: { tag: "x" } }), null)
        check("notification command", DS.notification({ message: "command_volume_level" }), null)
        check("notification empty", DS.notification({ title: "x" }), null)
        check("notify service", DS.notifyService("Büro PC (Straße)"), "notify.mobile_app_buro_pc_strasse")
        check("notify service empty", DS.notifyService(""), "notify.mobile_app_…")
        check("changed keys", DS.changedKeys({ status: "active", volume: 5 }, { status: "active", volume: 4 }, ["status", "volume", "cpu"]), ["volume"])

        // ---- events ----
        check("start unlocked", DS.events(undefined, false), ["start"])
        check("start locked", DS.events(undefined, true), [])
        check("unlock", DS.events(true, false), ["unlock"])
        check("lock", DS.events(false, true), ["lock"])
        check("no change", DS.events(false, false), [])
        check("unknown", DS.events(false, undefined), [])

        // ---- rules ----
        const rules = DS.parseRules(JSON.stringify([
            { trigger: "unlock", entity: "light.desk", action: "on", brightness: 60, condEntity: "sensor.lux", condOp: "below", condValue: "15" },
            { trigger: "weird", entity: "switch.fan", action: "off", enabled: false },
            null, 5
        ]))
        check("rules parsed", rules.length, 2)
        check("bad trigger -> unlock", rules[1].trigger, "unlock")
        check("disabled kept", rules[1].enabled, false)
        check("broken json", DS.parseRules("{oops"), [])
        check("dark enough", DS.conditionMet(rules[0], { state: "10" }), true)
        check("too bright", DS.conditionMet(rules[0], { state: "40" }), false)
        check("unavailable sensor", DS.conditionMet(rules[0], { state: "unavailable" }), false)
        check("no condition", DS.conditionMet(rules[1], undefined), true)
        check("light on with brightness", DS.serviceCall(rules[0]), { domain: "light", service: "turn_on", target: { entity_id: "light.desk" }, data: { brightness_pct: 60 } })
        check("switch off", DS.serviceCall(rules[1]), { domain: "switch", service: "turn_off", target: { entity_id: "switch.fan" }, data: {} })
        check("scene always on", DS.serviceCall({ entity: "scene.evening", action: "off", brightness: 0 }).service, "turn_on")
        check("sensor name without device", DS.sensorName(" Status "), "Status")
        check("device id", /^deskhome-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}$/.test(DS.newDeviceId()), true)

        Qt.exit(failed ? 1 : 0)
    }
}
