import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Bar label for the pomodoro, and host for the controls panel.
//
// Left click opens the panel; right click resets the current session;
// middle click toggles pause/resume. The label reads from the singleton
// service, so every bar surface shows the same countdown.
BarWidget {
  id: root
  moduleName: "lucas.pomodoro"

  readonly property var pomo: bar ? (bar.shell ? bar.shell.serviceFor("lucas.pomodoro") : null) : null

  function barText() {
    if (!pomo) return "🍅"
    if (pomo.phase === "focus") return "🍅 " + Model.formatRemaining(pomo.remaining)
    if (pomo.phase === "break") return "☕ " + Model.formatRemaining(pomo.remaining)
    return "🍅" + (pomo.countToday > 0 ? " " + pomo.countToday : "")
  }
  readonly property string displayText: root.barText()

  function tooltipText() {
    if (!pomo) return "Pomodoro"
    var state = pomo.phase === "focus" ? "Focus" : (pomo.phase === "break" ? "Break" : "Idle")
    if (pomo.running) state += " · " + Model.formatRemaining(pomo.remaining)
    else if (pomo.phase !== "idle") state += " · paused"
    return "Pomodoro · " + state
      + " · 🍅 " + pomo.countToday + " today · " + pomo.countWeek + " week · " + pomo.countMonth + " month"
  }

  // ---- Panel. Same open/close/opened contract the bar's popout coordinator
  //      expects from a panel widget; forwarded to the loaded Panel.qml.
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  function open() { if (panelLoader.item) panelLoader.item.open() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function togglePanel() { if (panelLoader.item) panelLoader.item.toggle() }

  readonly property real openPanelIndicatorWidth: button.labelWidth
  readonly property real openPanelIndicatorHeight: Math.max(Style.space(10), Math.round(Style.bar.iconSlot * 0.55))

  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false
  function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  IpcHandler {
    target: "lucas.pomodoro.widget"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.togglePanel() }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.displayText
    horizontalMargin: 8.75
    verticalPadding: 8.75
    tooltipText: root.tooltipText()

    onPressed: function(b) {
      if (!root.pomo) return
      if (b === Qt.RightButton) root.pomo.reset()
      else if (b === Qt.MiddleButton) { if (root.pomo.running) root.pomo.pause(); else root.pomo.resume() }
      else root.togglePanel()
    }
  }
}
