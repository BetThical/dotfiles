import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Io

ShellRoot {
  id: root

  // El adaptador puede ser null durante el primer segundo de arranque.
  property var adapter: Bluetooth.defaultAdapter
  property bool panelOpen: false

  onPanelOpenChanged: {
    if (!panelOpen && adapter) {
      adapter.discovering = false
    }
  }

  PanelWindow {
    id: window
    visible: root.panelOpen
    screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null

    anchors {
      top: true
      right: true
    }
    margins {
      top: 34
      right: 8
    }

    implicitWidth: 392
    implicitHeight: content.implicitHeight + 24

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:bluetooth"
    WlrLayershell.keyboardFocus: root.panelOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: {
      if (visible) card.forceActiveFocus()
    }

    Rectangle {
      id: card
      anchors.fill: parent
      radius: 10
      color: "#282828"
      border.width: 1
      border.color: "#665c54"
      focus: true

      Keys.onEscapePressed: root.panelOpen = false

      Shortcut {
        sequence: "Escape"
        enabled: root.panelOpen
        onActivated: root.panelOpen = false
      }

      ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // ---------- Cabecera ----------
        RowLayout {
          Layout.fillWidth: true
          spacing: 8

          Text {
            text: "\uf293" // nf-fa-bluetooth
            color: root.adapter && root.adapter.enabled ? "#fabd2f" : "#928374"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 19
            font.bold: true
          }

          ColumnLayout {
            spacing: 0

            Text {
              text: "Bluetooth"
              color: "#fbf1c7"
              font.family: "JetBrainsMono Nerd Font"
              font.pixelSize: 14
              font.bold: true
            }

            Text {
              text: root.adapter
                    ? (root.adapter.name + " · " + (root.adapter.enabled ? "Encendido" : "Apagado"))
                    : "buscando adaptador…"
              color: "#928374"
              font.family: "JetBrainsMono Nerd Font"
              font.pixelSize: 10
            }
          }

          Item { Layout.fillWidth: true }

          // Interruptor de encendido
          Rectangle {
            id: powerSwitch
            width: 42
            height: 22
            radius: 11
            color: root.adapter && root.adapter.enabled ? "#98971a" : "#504945"
            opacity: root.adapter ? 1 : 0.45

            Rectangle {
              width: 18
              height: 18
              radius: 9
              y: 2
              x: root.adapter && root.adapter.enabled ? parent.width - width - 2 : 2
              color: "#fbf1c7"
              Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
            }

            MouseArea {
              anchors.fill: parent
              enabled: root.adapter !== null
              onClicked: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
            }
          }

          // Cerrar
          Text {
            text: "\u2715"
            color: "#928374"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 15
            font.bold: true

            MouseArea {
              anchors.fill: parent
              anchors.margins: -6
              hoverEnabled: true
              onClicked: root.panelOpen = false
              onEntered: parent.color = "#fb4934"
              onExited: parent.color = "#928374"
            }
          }
        }

        // ---------- Acciones ----------
        RowLayout {
          Layout.fillWidth: true
          spacing: 8

          Rectangle {
            Layout.fillWidth: true
            height: 30
            radius: 6
            color: scanMouse.containsMouse ? "#504945" : "#3c3836"
            border.width: 1
            border.color: root.adapter && root.adapter.discovering ? "#fabd2f" : "#504945"
            opacity: root.adapter ? 1 : 0.45

            Text {
              anchors.centerIn: parent
              text: root.adapter && root.adapter.discovering
                    ? "Buscando dispositivos…"
                    : "\uf021  Escanear"
              color: root.adapter && root.adapter.discovering ? "#fabd2f" : "#ebdbb2"
              font.family: "JetBrainsMono Nerd Font"
              font.pixelSize: 11
              font.bold: true
            }

            MouseArea {
              id: scanMouse
              anchors.fill: parent
              hoverEnabled: true
              enabled: root.adapter !== null
              onClicked: if (root.adapter) root.adapter.discovering = !root.adapter.discovering
            }
          }

          Rectangle {
            width: 112
            height: 30
            radius: 6
            color: settingsMouse.containsMouse ? "#504945" : "#3c3836"
            border.width: 1
            border.color: "#504945"

            Text {
              anchors.centerIn: parent
              text: "\uf013  Blueman"
              color: "#ebdbb2"
              font.family: "JetBrainsMono Nerd Font"
              font.pixelSize: 11
              font.bold: true
            }

            MouseArea {
              id: settingsMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: {
                blueman.running = true
                root.panelOpen = false
              }
            }
          }
        }

        // ---------- Lista de dispositivos ----------
        Text {
          Layout.fillWidth: true
          text: "DISPOSITIVOS"
          color: "#928374"
          font.family: "JetBrainsMono Nerd Font"
          font.pixelSize: 9
          font.bold: true
          font.letterSpacing: 1
        }

        Text {
          Layout.fillWidth: true
          visible: root.adapter && root.adapter.devices.values.length === 0
          text: root.adapter && root.adapter.enabled
                ? "No hay dispositivos conocidos. Pulsa Escanear."
                : "Bluetooth apagado."
          color: "#928374"
          font.family: "JetBrainsMono Nerd Font"
          font.pixelSize: 11
          wrapMode: Text.WordWrap
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: 6

          Repeater {
            model: root.adapter ? root.adapter.devices.values : []

            Rectangle {
              id: deviceRow
              required property var modelData

              Layout.fillWidth: true
              implicitHeight: 46
              radius: 6
              color: rowHover.hovered ? "#3c3836" : "#32302f"
              border.width: 1
              border.color: modelData.connected ? "#504945" : "#3c3836"

              HoverHandler { id: rowHover }

              RowLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 8

                Text {
                  text: modelData.connected ? "\uf293" : "\uf294"
                  color: modelData.connected ? "#b8bb26" : "#928374"
                  font.family: "JetBrainsMono Nerd Font"
                  font.pixelSize: 16
                  font.bold: true
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: 0

                  Text {
                    Layout.fillWidth: true
                    text: modelData.name || modelData.deviceName || "Desconocido"
                    color: "#ebdbb2"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    font.bold: true
                    elide: Text.ElideRight
                  }

                  Text {
                    Layout.fillWidth: true
                    text: {
                      let status = modelData.connected
                                 ? "Conectado"
                                 : (modelData.paired ? "Emparejado" : "Disponible")
                      if (modelData.connected && modelData.batteryAvailable) {
                        status += " · " + Math.round(modelData.battery * 100) + "%"
                      }
                      return status
                    }
                    color: modelData.connected ? "#b8bb26" : "#928374"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                  }
                }

                Rectangle {
                  width: 94
                  height: 26
                  radius: 5
                  color: actionMouse.containsMouse ? "#504945" : "#3c3836"
                  border.width: 1
                  border.color: "#665c54"

                  Text {
                    anchors.centerIn: parent
                    text: modelData.connected
                          ? "Desconectar"
                          : (modelData.paired ? "Conectar" : "Emparejar")
                    color: "#ebdbb2"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 9
                    font.bold: true
                  }

                  MouseArea {
                    id: actionMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                      if (modelData.connected) {
                        modelData.disconnect()
                      } else if (modelData.paired) {
                        modelData.connect()
                      } else {
                        modelData.pair()
                      }
                    }
                  }
                }
              }
            }
          }
        }

        // ---------- Pie ----------
        RowLayout {
          Layout.fillWidth: true
          spacing: 6

          Text {
            text: "\uf05a"
            color: "#665c54"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 10
          }

          Text {
            Layout.fillWidth: true
            text: "Esc o click en el icono para cerrar"
            color: "#665c54"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 9
          }
        }
      }
    }
  }

  Process {
    id: blueman
    command: ["blueman-manager"]
    running: false
  }

  // Evita que el escaneo se quede encendido para siempre.
  Timer {
    interval: 12000
    running: root.adapter ? root.adapter.discovering : false
    repeat: false
    onTriggered: if (root.adapter) root.adapter.discovering = false
  }

  // Para que fuzzel/otras acciones puedan abrir el panel:
  //   qs -c bt-panel ipc call bluetooth toggle
  IpcHandler {
    target: "bluetooth"

    function toggle() {
      root.panelOpen = !root.panelOpen
    }

    function open() {
      root.panelOpen = true
    }

    function close() {
      root.panelOpen = false
    }
  }
}
