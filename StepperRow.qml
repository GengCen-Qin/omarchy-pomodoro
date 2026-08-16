import QtQuick
import qs.Commons
import qs.Ui

// Compact − value + stepper used by the pomodoro duration settings.
Row {
  id: root

  property int value: 0
  property color foreground: Color.foreground
  property string fontFamily: Style.font.family

  signal step(int delta)

  spacing: Style.space(4)

  PanelActionButton {
    iconText: "−"
    foreground: root.foreground
    fontFamily: root.fontFamily
    onClicked: root.step(-1)
  }

  Text {
    width: Style.space(30)
    height: Style.space(22)
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    text: String(root.value)
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
    font.bold: true
  }

  PanelActionButton {
    iconText: "+"
    foreground: root.foreground
    fontFamily: root.fontFamily
    onClicked: root.step(1)
  }
}
