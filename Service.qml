import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Singleton pomodoro engine. Loaded once (service kind) so the running timer,
// stats, and settings are shared by every bar surface instead of being
// duplicated per monitor. The bar widget is a thin display over this.
Item {
  id: root

  property var shell: null
  property string omarchyPath: ""
  property var manifest: null

  readonly property string home: Quickshell.env("HOME")
  readonly property string statePath: home + "/.local/state/omarchy/pomodoro.json"

  // --------------------------------------------------------- settings
  property int focusMinutes: 25
  property int breakMinutes: 5
  property bool autoStartBreak: true
  property bool autoStartFocus: false
  property string reminderMode: "notification"

  // --------------------------------------------------------- stats
  property var sessions: []

  // --------------------------------------------------------- runtime
  property string phase: "idle"   // "idle" | "focus" | "break"
  property bool running: false
  property double endAt: 0
  property double remainingMs: 0
  property double totalMs: 0
  property string lastCompleted: ""

  property double _now: Date.now()

  readonly property double remaining: running
    ? Math.max(0, endAt - _now)
    : remainingMs

  readonly property string displayTime: Model.formatRemaining(remaining)
  readonly property int totalSeconds: Math.max(1, Math.round(totalMs / 1000))
  readonly property int elapsedSeconds: Math.max(0, Math.round((totalMs - remaining) / 1000))

  readonly property int countToday: Model.countToday(sessions, new Date(_now))
  readonly property int countWeek: Model.countWeek(sessions, new Date(_now))
  readonly property int countMonth: Model.countMonth(sessions, new Date(_now))

  function startFocus() {
    _now = Date.now()
    phase = "focus"
    totalMs = focusMinutes * 60 * 1000
    remainingMs = totalMs
    endAt = _now + totalMs
    running = true
    lastCompleted = ""
  }

  function startBreak() {
    _now = Date.now()
    phase = "break"
    totalMs = breakMinutes * 60 * 1000
    remainingMs = totalMs
    endAt = _now + totalMs
    running = true
    lastCompleted = ""
  }

  function pause() {
    if (!running || phase === "idle") return
    _now = Date.now()
    remainingMs = Math.max(0, endAt - _now)
    endAt = 0
    running = false
  }

  function resume() {
    if (running || phase === "idle" || remainingMs <= 0) return
    _now = Date.now()
    endAt = _now + remainingMs
    running = true
  }

  function reset() {
    running = false
    phase = "idle"
    endAt = 0
    remainingMs = 0
    totalMs = 0
    lastCompleted = ""
  }

  function complete() {
    var completedPhase = phase
    running = false
    endAt = 0
    remainingMs = 0
    lastCompleted = completedPhase
    if (completedPhase === "focus") {
      recordSession()
      remind("Pomodoro", "Focus complete — time for a break", "🍅")
      if (autoStartBreak) startBreak()
      else phase = "idle"
    } else if (completedPhase === "break") {
      remind("Pomodoro", "Break over — ready to focus", "☕")
      if (autoStartFocus) startFocus()
      else phase = "idle"
    }
  }

  function recordSession() {
    var list = sessions.slice()
    list.push(Model.dateKey(new Date()))
    sessions = Model.pruneSessions(list, new Date(), 400)
    scheduleSave()
  }

  // --------------------------------------------------------- reminders

  property bool overlayVisible: false
  property string overlayTitle: ""
  property string overlayBody: ""
  property string overlayGlyph: "🍅"

  function remind(title, body, glyph) {
    if (reminderMode === "overlay") {
      overlayTitle = title
      overlayBody = body
      overlayGlyph = glyph
      overlayVisible = true
    } else if (reminderMode === "lock") {
      Quickshell.execDetached([omarchyPath + "/bin/omarchy-system-lock"])
    } else {
      Quickshell.execDetached([omarchyPath + "/bin/omarchy-notification-send", title, body, "-g", glyph])
    }
  }

  // --------------------------------------------------------- persistence

  property bool loaded: false

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: root.hydrate(text())
    onLoadFailed: root.hydrate("")
  }

  Timer {
    id: saveTimer
    interval: 200
    repeat: false
    onTriggered: root.flush()
  }

  function scheduleSave() {
    if (!loaded) return
    saveTimer.restart()
  }

  function hydrate(raw) {
    if (loaded) return
    var data = {}
    try { data = JSON.parse(raw || "{}") } catch (e) { data = {} }
    focusMinutes = Model.clampInt(data.focusMinutes, 25, 1, 180)
    breakMinutes = Model.clampInt(data.breakMinutes, 5, 1, 180)
    autoStartBreak = data.autoStartBreak === undefined ? true : data.autoStartBreak === true
    autoStartFocus = data.autoStartFocus === true
    reminderMode = Model.validReminderMode(data.reminderMode)
    sessions = Model.validSessions(data.sessions)
    loaded = true
  }

  function flush() {
    stateFile.setText(JSON.stringify({
      version: 1,
      focusMinutes: focusMinutes,
      breakMinutes: breakMinutes,
      autoStartBreak: autoStartBreak,
      autoStartFocus: autoStartFocus,
      reminderMode: reminderMode,
      sessions: sessions
    }, null, 2) + "\n")
  }

  onFocusMinutesChanged: scheduleSave()
  onBreakMinutesChanged: scheduleSave()
  onAutoStartBreakChanged: scheduleSave()
  onAutoStartFocusChanged: scheduleSave()
  onReminderModeChanged: scheduleSave()

  Process {
    id: ensureDirProc
    command: ["mkdir", "-p", root.home + "/.local/state/omarchy"]
  }

  Component.onCompleted: {
    ensureDirProc.running = true
    Qt.callLater(function() { stateFile.reload() })
  }

  // --------------------------------------------------------- ticking

  // One always-on second tick keeps `_now` fresh (so the bar countdown and
  // the today/week/month buckets roll over at midnight without a restart)
  // and detects session completion from the wall clock, which is drift-free.
  Timer {
    id: tick
    interval: 1000
    repeat: true
    running: true
    onTriggered: {
      root._now = Date.now()
      if (root.running && root.endAt > 0 && root._now >= root.endAt) {
        root.complete()
      }
    }
  }

  // --------------------------------------------------------- IPC

  IpcHandler {
    target: "pomodoro"

    function startFocus(): string { root.startFocus(); return "ok" }
    function startBreak(): string { root.startBreak(); return "ok" }
    function pause(): string { root.pause(); return "ok" }
    function resume(): string { root.resume(); return "ok" }
    function reset(): string { root.reset(); return "ok" }
    function status(): string {
      return JSON.stringify({
        phase: root.phase,
        running: root.running,
        remaining: Math.round(root.remaining),
        total: Math.round(root.totalMs),
        focusMinutes: root.focusMinutes,
        breakMinutes: root.breakMinutes,
        autoStartBreak: root.autoStartBreak,
        autoStartFocus: root.autoStartFocus,
        reminderMode: root.reminderMode,
        overlay: root.overlayVisible,
        today: root.countToday,
        week: root.countWeek,
        month: root.countMonth
      })
    }
  }

  // --------------------------------------------------------- overlay

  PanelWindow {
    id: overlay
    visible: root.overlayVisible
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "omarchy-pomodoro-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    Rectangle {
      anchors.fill: parent
      color: Color.menu.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.overlayVisible = false
    }

    BorderSurface {
      anchors.centerIn: parent
      width: Style.space(360)
      height: content.implicitHeight + Style.spacing.panelPadding * 2
      radius: Style.cornerRadius
      color: Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Color.menu.border, Math.max(1, Style.space(2)))

      Column {
        id: content
        anchors.horizontalCenter: parent.horizontalCenter
        y: Style.spacing.panelPadding
        spacing: Style.space(10)

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.overlayGlyph
          font.family: Style.font.family
          font.pixelSize: 64
          color: Color.menu.text
        }

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.overlayTitle
          font.family: Style.font.family
          font.pixelSize: Style.font.heading
          font.bold: true
          color: Color.menu.text
        }

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.overlayBody
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          color: Qt.darker(Color.menu.text, 1.4)
        }

        Button {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.topMargin: Style.space(6)
          text: "Dismiss"
          foreground: Color.menu.text
          accent: Color.accent
          onClicked: root.overlayVisible = false
        }
      }
    }
  }
}
