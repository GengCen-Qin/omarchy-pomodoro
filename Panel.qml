import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Pomodoro controls panel: current session read-out, start/pause/reset,
// today/week/month stats, and the tunables (durations, auto-start, reminder
// mode). All state lives in the singleton service; this panel only reads and
// writes it.
Panel {
  id: root
  moduleName: "lucas.pomodoro"
  ipcTarget: "lucas.pomodoro.panel"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property var pomo: bar ? (bar.shell ? bar.shell.serviceFor("lucas.pomodoro") : null) : null

  readonly property color contentForeground: bar ? bar.foreground : Color.foreground
  readonly property string contentFontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property string heroTime: pomo
    ? (pomo.phase === "idle" ? Model.formatRemaining(pomo.focusMinutes * 60000) : pomo.displayTime)
    : "25:00"

  readonly property string heroLabel: pomo
    ? (pomo.phase === "focus" ? "FOCUS" : (pomo.phase === "break" ? "BREAK" : "IDLE"))
    : "IDLE"

  readonly property string statusLine: !pomo ? ""
    : pomo.phase === "idle" ? "Ready"
    : pomo.running ? "Running" : "Paused"

  readonly property string primaryLabel: !pomo ? "Start focus"
    : pomo.phase === "idle" ? "Start focus"
    : pomo.running ? "Pause" : "Resume"

  readonly property real progress: pomo && pomo.totalSeconds > 0
    ? Math.min(1, pomo.elapsedSeconds / pomo.totalSeconds) : 0

  function primaryAction() {
    if (!pomo) return
    if (pomo.phase === "idle") pomo.startFocus()
    else if (pomo.running) pomo.pause()
    else pomo.resume()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  function stepFocus(delta) {
    if (pomo) pomo.focusMinutes = Model.clampInt(pomo.focusMinutes + delta, 25, 1, 180)
  }

  function stepBreak(delta) {
    if (pomo) pomo.breakMinutes = Model.clampInt(pomo.breakMinutes + delta, 5, 1, 180)
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: true
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "s" || t === "S") { if (root.pomo && root.pomo.phase === "idle") root.pomo.startFocus() }
        else if (t === "p" || t === "P") { if (root.pomo) { if (root.pomo.running) root.pomo.pause(); else root.pomo.resume() } }
        else if (t === "r" || t === "R") { if (root.pomo) root.pomo.reset() }
      }

      ScrollView {
        id: scrollArea
        anchors.fill: parent
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical.policy: column.implicitHeight > height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff

        Binding {
          target: scrollArea.contentItem
          property: "interactive"
          value: column.implicitHeight > scrollArea.height
        }

        Column {
          id: column
          width: scrollArea.availableWidth
          spacing: Style.space(8)

        // ---- Hero: phase, big countdown, progress rail.
        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: root.heroLabel
          color: Qt.darker(root.contentForeground, 1.4)
          font.family: root.contentFontFamily
          font.pixelSize: Style.font.caption
          font.letterSpacing: 2
          font.bold: true
        }

        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: root.heroTime
          color: root.contentForeground
          font.family: root.contentFontFamily
          font.pixelSize: 52
          font.bold: true
        }

        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          visible: root.statusLine !== ""
          text: root.statusLine
          color: Qt.darker(root.contentForeground, 1.6)
          font.family: root.contentFontFamily
          font.pixelSize: Style.font.bodySmall
        }

        Rectangle {
          width: parent.width
          height: Style.space(6)
          radius: Style.cornerRadius > 0 ? height / 2 : 0
          color: Qt.rgba(root.contentForeground.r, root.contentForeground.g, root.contentForeground.b, 0.12)

          Rectangle {
            width: Math.max(height, Math.round(parent.width * root.progress))
            height: parent.height
            radius: parent.radius
            color: Style.selectedStateColor(root.contentForeground, Color.accent)
          }
        }

        // ---- Controls.
        Row {
          width: parent.width
          spacing: Style.space(8)

          Button {
            id: primaryButton
            width: (parent.width - Style.space(8) * 3 - Style.spacing.hairline) * 0.54
            text: root.primaryLabel
            fontFamily: root.contentFontFamily
            foreground: root.contentForeground
            accent: Color.accent
            onClicked: root.primaryAction()
          }

          Item {
            width: Style.spacing.hairline
            height: primaryButton.implicitHeight

            Rectangle {
              width: parent.width
              height: parent.height - Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              radius: Style.spacing.hairline
              color: Qt.rgba(root.contentForeground.r, root.contentForeground.g, root.contentForeground.b, 0.28)
            }
          }

          Button {
            width: (parent.width - Style.space(8) * 3 - Style.spacing.hairline) * 0.23
            text: "Break"
            fontFamily: root.contentFontFamily
            foreground: root.contentForeground
            accent: Color.accent
            onClicked: if (root.pomo && root.pomo.phase !== "break") root.pomo.startBreak()
          }

          Button {
            width: (parent.width - Style.space(8) * 3 - Style.spacing.hairline) * 0.23
            text: "Reset"
            fontFamily: root.contentFontFamily
            foreground: root.contentForeground
            accent: Color.accent
            onClicked: if (root.pomo && root.pomo.phase !== "idle") root.pomo.reset()
          }
        }

        PanelSeparator {
          foreground: root.contentForeground
        }

        // ---- Stats.
        Row {
          width: parent.width
          spacing: Style.space(8)

          Repeater {
            model: [
              { label: "Today", value: root.pomo ? root.pomo.countToday : 0 },
              { label: "Week", value: root.pomo ? root.pomo.countWeek : 0 },
              { label: "Month", value: root.pomo ? root.pomo.countMonth : 0 }
            ]

            Item {
              required property var modelData
              width: parent.width / 3 - Style.space(5.4)
              height: statColumn.implicitHeight

              Column {
                id: statColumn
                anchors.centerIn: parent
                spacing: Style.space(2)

                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: modelData.value
                  color: root.contentForeground
                  font.family: root.contentFontFamily
                  font.pixelSize: Style.font.title
                  font.bold: true
                }

                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: modelData.label
                  color: Qt.darker(root.contentForeground, 1.6)
                  font.family: root.contentFontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }
          }
        }

        PanelSeparator {
          foreground: root.contentForeground
        }

        // ---- Settings.
        PanelSectionHeader {
          text: "Settings"
          foreground: root.contentForeground
          fontFamily: root.contentFontFamily
        }

        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            width: parent.width * 0.5 - Style.space(4)
            anchors.verticalCenter: parent.verticalCenter
            text: "Focus (min)"
            color: root.contentForeground
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.body
          }

          StepperRow {
            value: root.pomo ? root.pomo.focusMinutes : 25
            foreground: root.contentForeground
            fontFamily: root.contentFontFamily
            onStep: function(delta) { root.stepFocus(delta) }
          }
        }

        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            width: parent.width * 0.5 - Style.space(4)
            anchors.verticalCenter: parent.verticalCenter
            text: "Break (min)"
            color: root.contentForeground
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.body
          }

          StepperRow {
            value: root.pomo ? root.pomo.breakMinutes : 5
            foreground: root.contentForeground
            fontFamily: root.contentFontFamily
            onStep: function(delta) { root.stepBreak(delta) }
          }
        }

        Toggle {
          label: "Auto-start break"
          description: "Begin a break right after focus ends"
          checked: root.pomo ? root.pomo.autoStartBreak : true
          foreground: root.contentForeground
          accent: Color.accent
          fontFamily: root.contentFontFamily
          onClicked: if (root.pomo) root.pomo.autoStartBreak = !root.pomo.autoStartBreak
        }

        Toggle {
          label: "Auto-start focus"
          description: "Begin a focus right after the break ends"
          checked: root.pomo ? root.pomo.autoStartFocus : false
          foreground: root.contentForeground
          accent: Color.accent
          fontFamily: root.contentFontFamily
          onClicked: if (root.pomo) root.pomo.autoStartFocus = !root.pomo.autoStartFocus
        }

        PanelSectionHeader {
          text: "Reminder"
          foreground: root.contentForeground
          fontFamily: root.contentFontFamily
        }

        Row {
          width: parent.width
          spacing: Style.space(8)

          Button {
            width: parent.width / 3 - Style.space(5.4)
            text: "Notify"
            selected: root.pomo ? root.pomo.reminderMode === "notification" : true
            fontFamily: root.contentFontFamily
            foreground: root.contentForeground
            accent: Color.accent
            onClicked: if (root.pomo) root.pomo.reminderMode = "notification"
          }

          Button {
            width: parent.width / 3 - Style.space(5.4)
            text: "Overlay"
            selected: root.pomo ? root.pomo.reminderMode === "overlay" : false
            fontFamily: root.contentFontFamily
            foreground: root.contentForeground
            accent: Color.accent
            onClicked: if (root.pomo) root.pomo.reminderMode = "overlay"
          }

          Button {
            width: parent.width / 3 - Style.space(5.4)
            text: "Lock"
            selected: root.pomo ? root.pomo.reminderMode === "lock" : false
            fontFamily: root.contentFontFamily
            foreground: root.contentForeground
            accent: Color.accent
            onClicked: if (root.pomo) root.pomo.reminderMode = "lock"
          }
        }
        }
      }
    }
  }
}
