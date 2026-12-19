// SPDX-FileCopyrightText: 2020 Open Mobile Platform LLC.
// SPDX-FileCopyrightText: 2021 - 2024 Jolla Ltd.
// SPDX-FileCopyrightText: 2025 Jolla Mobile Ltd
//
// SPDX-License-Identifier: BSD-3-Clause

import QtQuick 2.0
import Sailfish.Silica 1.0
import Sailfish.Silica.private 1.0 as SilicaPrivate
import Connman 0.2

Page {
    id: root
    property alias text: label.plainText

    readonly property var wifiPayload: text.indexOf("WIFI:") === 0 ? parseWifiPayload(text) : null

    property var _targetService: null
    property int _scanAttempts: 0
    property bool _busy: scanTimer.running
                         || (_targetService !== null
                             && (_targetService.state === "association"
                                 || _targetService.state === "configuration"))
    property string _status: ""

    SilicaPrivate.BackgroundRectangle {
        anchors.fill: parent
    }

    // Parses the Wi-Fi payload of the ZXing WIFI: QR-code format,
    // e.g. WIFI:T:WPA;S:MyNetwork;P:My\;Passphrase;H:false;;
    function parseWifiPayload(payload) {
        var fields = {}
        var key = ""
        var value = ""
        var escaped = false
        for (var i = 0; i < payload.length; ++i) {
            var ch = payload.charAt(i)
            if (!escaped && ch === "\\") {
                escaped = true
            } else if (!escaped && ch === ":") {
                key = value
                value = ""
            } else if (!escaped && ch === ";") {
                if (key !== "") {
                    fields[key] = value
                }
                key = ""
                value = ""
            } else {
                value += ch
                escaped = false
            }
        }
        if (key !== "") {
            fields[key] = value
        }
        if (fields["S"] === undefined || fields["S"].length === 0) {
            return null
        }
        return {
            "ssid": fields["S"],
            "passphrase": fields["P"] !== undefined ? fields["P"] : "",
            "hidden": fields["H"] === "true"
        }
    }

    TechnologyServiceModel {
        id: wifiServices

        filter: TechnologyServiceModel.AvailableServices
    }

    Timer {
        id: scanTimer

        interval: 2000
        repeat: true
        onTriggered: root._findService()
    }

    function _findService() {
        for (var i = 0; i < wifiServices.count; ++i) {
            var service = wifiServices.get(i)
            if (service && service.name === root.wifiPayload.ssid) {
                scanTimer.stop()
                root._connect(service)
                return
            }
        }
        if (root._scanAttempts >= 5) {
            scanTimer.stop()
            root._status = qsTrId("camera-la-wifi_network_not_found")
        } else if (wifiServices.available) {
            root._scanAttempts++
            root._status = qsTrId("camera-la-wifi_searching")
            wifiServices.requestScan()
        }
    }

    function _connect(service) {
        _targetService = service
        if (service.securityType !== NetworkService.SecurityNone
                && wifiPayload.passphrase.length > 0) {
            service.passphrase = wifiPayload.passphrase
        }
        root._status = qsTrId("camera-la-wifi_connecting")
        service.requestConnect()
    }

    Connections {
        target: root._targetService

        onStateChanged: {
            var state = root._targetService.state
            if (state === "online" || state === "ready") {
                root._status = qsTrId("camera-la-wifi_connected")
            } else if (state === "failure") {
                root._status = root._targetService.error.length !== 0
                               ? root._targetService.error
                               : qsTrId("camera-la-wifi_connect_failed")
            }
        }
        onConnectRequestFailed: {
            root._status = error.length !== 0
                           ? error
                           : qsTrId("camera-la-wifi_connect_failed")
        }
    }

    SilicaFlickable {
        id: flickable

        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column

            property int internalPadding: Math.max(flickable.height
                                                   - header.height - label.height - button.height - Theme.paddingLarge*2,
                                                   Theme.paddingLarge*2) / 2

            width: parent.width

            PageHeader {
                id: header
                //% "QR-code"
                title: qsTrId("jolla-camera-la-qr_code_header")
            }

            Item {
                width: 1
                height: column.internalPadding
            }

            LinkedLabel {
                id: label

                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                color: highlighted ? Theme.highlightColor : Theme.primaryColor
                linkColor: Theme.highlightColor
                shortenUrl: true
                horizontalAlignment: lineCount > 5 ? Text.AlignLeft : Text.AlignHCenter
            }

            Item {
                width: 1
                height: column.internalPadding
            }

            Column {
                visible: root.wifiPayload !== null && !root.wifiPayload.hidden
                width: parent.width
                spacing: Theme.paddingMedium

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2*x
                    color: Theme.highlightColor
                    font.pixelSize: Theme.fontSizeLarge
                    horizontalAlignment: Text.AlignHCenter
                    text: root.wifiPayload !== null ? root.wifiPayload.ssid : ""
                }

                Label {
                    visible: root._status.length !== 0
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2*x
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeSmall
                    horizontalAlignment: Text.AlignHCenter
                    text: root._status
                }

                Button {
                    preferredWidth: Screen.sizeCategory < Screen.Large && isPortrait
                                                        ? parent.width - Theme.horizontalPageMargin*2
                                                        : Theme.buttonWidthLarge
                    enabled: wifiServices.available && !root._busy
                    //% "Connect to Wi-Fi network"
                    text: qsTrId("camera-la-wifi_connect")
                    anchors.horizontalCenter: parent.horizontalCenter
                    onClicked: {
                        root._scanAttempts = 0
                        root._targetService = null
                        root._status = ""
                        root._findService()
                        scanTimer.start()
                    }
                }
            }

            Button {
                id: button

                //% "Copy"
                text: qsTrId("jolla-camera-la-qr_code_copy")
                preferredWidth: Screen.sizeCategory < Screen.Large && isPortrait
                                                    ? parent.width - Theme.horizontalPageMargin*2
                                                    : Theme.buttonWidthLarge
                onClicked: Clipboard.text = root.text
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }

        VerticalScrollDecorator {}
    }
}
