pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import "../theme"

Item {
    id: root

    property int size: 16
    property bool profilesAvailable: false
    property string profileError: ""

    readonly property var battery: UPower.displayDevice
    readonly property bool available: UPower.devices.values.some(device => device.ready && device.isLaptopBattery && device.isPresent) && battery.ready
    readonly property int percent: Math.round(battery.percentage * 100)
    readonly property string iconName: `battery-${String(Math.max(0, Math.min(100, Math.round(percent / 10) * 10))).padStart(3, "0")}` + (UPower.onBattery ? "" : "-charging")
    readonly property string stateLabel: {
        switch (battery.state) {
        case UPowerDeviceState.Charging:
            return "Charging";
        case UPowerDeviceState.Discharging:
            return "Discharging";
        case UPowerDeviceState.FullyCharged:
            return "Fully charged";
        case UPowerDeviceState.Empty:
            return "Empty";
        case UPowerDeviceState.PendingCharge:
            return "Waiting to charge";
        case UPowerDeviceState.PendingDischarge:
            return "Waiting to discharge";
        default:
            return "Unknown";
        }
    }
    readonly property real remaining: battery.state === UPowerDeviceState.Charging ? battery.timeToFull : battery.state === UPowerDeviceState.Discharging ? battery.timeToEmpty : 0
    readonly property string status: `Battery: ${percent}% (${stateLabel})` + (remaining > 0 ? `\n${duration(remaining)} until ${battery.state === UPowerDeviceState.Charging ? "full" : "empty"}` : "")

    function duration(seconds: real): string {
        const minutes = Math.max(1, Math.round(seconds / 60));
        const hours = Math.floor(minutes / 60);
        const rest = minutes % 60;
        return hours > 0 ? `${hours}h ${rest}m` : `${rest}m`;
    }

    function selectProfile(profile: string) {
        if (setProfile.running)
            return;
        profileError = "";
        setProfile.command = ["busctl", "--system", "set-property", "org.freedesktop.UPower.PowerProfiles", "/org/freedesktop/UPower/PowerProfiles", "org.freedesktop.UPower.PowerProfiles", "ActiveProfile", "s", profile];
        setProfile.running = true;
    }

    visible: available
    implicitWidth: TrayStyle.barLabels ? barLabel.implicitWidth : size
    implicitHeight: size
    onAvailableChanged: {
        if (!available)
            popup.visible = false;
    }

    Process {
        id: checkProfiles
        command: ["busctl", "--system", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner", "s", "org.freedesktop.UPower.PowerProfiles"]
        stdout: StdioCollector {
            onStreamFinished: root.profilesAvailable = text.trim() === "b true"
        }
        onExited: exitCode => {
            if (exitCode !== 0)
                root.profilesAvailable = false;
        }
    }

    Process {
        id: setProfile
        onExited: exitCode => {
            root.profileError = exitCode === 0 ? "" : "Could not change power profile";
            if (exitCode !== 0)
                checkProfiles.running = true;
        }
    }

    TrayIcon {
        visible: !TrayStyle.barLabels
        anchors.fill: parent
        implicitSize: root.size
        name: root.iconName
        tint: TrayStyle.barIconTint
    }

    Text {
        id: barLabel
        visible: TrayStyle.barLabels
        anchors.verticalCenter: parent.verticalCenter
        text: `Bat:${root.percent}%`
        color: area.containsMouse || popup.visible ? TrayStyle.barHighlight : TrayStyle.barIconTint
        font.family: TrayStyle.font
        font.pixelSize: TrayStyle.fontSize
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            if (!popup.visible) {
                root.profileError = "";
                checkProfiles.running = true;
            }
            popup.toggle();
        }
    }

    TrayTooltip {
        trigger: root
        text: root.status
        hovered: area.containsMouse && !popup.visible
    }

    TrayPopup {
        id: popup
        trigger: root
        onVisibleChanged: {
            if (!visible)
                root.profileError = "";
        }

        Text {
            width: parent.width
            leftPadding: 6
            text: root.status
            color: TrayStyle.text
            font.family: TrayStyle.font
            font.pixelSize: TrayStyle.fontSize
            wrapMode: Text.Wrap
        }

        Loader {
            width: parent.width
            active: root.profilesAvailable
            sourceComponent: Column {
                width: parent.width
                spacing: 2

                Rectangle {
                    width: parent.width
                    height: Theme.lineWidth
                    color: TrayStyle.separator
                }

                Text {
                    leftPadding: 6
                    text: "Power profile"
                    color: TrayStyle.text
                    font.family: TrayStyle.font
                    font.pixelSize: TrayStyle.fontSize
                }

                Repeater {
                    model: [
                        {
                            label: "Power saver",
                            value: "power-saver",
                            profile: PowerProfile.PowerSaver
                        },
                        {
                            label: "Balanced",
                            value: "balanced",
                            profile: PowerProfile.Balanced
                        },
                        ...(PowerProfiles.hasPerformanceProfile ? [
                                {
                                    label: "Performance",
                                    value: "performance",
                                    profile: PowerProfile.Performance
                                }
                            ] : [])]

                    TrayRow {
                        required property var modelData
                        width: parent.width
                        label: modelData.label
                        radio: true
                        checked: PowerProfiles.profile === modelData.profile
                        onActivated: root.selectProfile(modelData.value)
                    }
                }
            }
        }

        Text {
            visible: root.profileError !== ""
            width: parent.width
            leftPadding: 6
            text: root.profileError
            color: TrayStyle.textMuted
            font.family: TrayStyle.font
            font.pixelSize: Theme.textSize(-1)
            wrapMode: Text.Wrap
        }
    }
}
