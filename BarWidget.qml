import QtQuick
import Quickshell
import Quickshell.Io
import "Clean.js" as Clean
import qs.Ui
import qs.Commons

BarWidget {
  id: root
  moduleName: "vishnupiriyanv.clean-paste"

  readonly property bool enabledNow: setting("enabled", true) !== false
  readonly property bool notifyOn: setting("notify", false) === true
  readonly property var extraList: String(setting("extraParams", "")).split(",")
  readonly property var allowList: String(setting("allowDomains", "")).split(",")
  property int cleaned: 0
  property string pendingClean: ""

  implicitWidth: row.implicitWidth + Style.space(14)
  implicitHeight: barSize

  // Wakes up on every clipboard change; the content itself is read by readProc.
  Process {
    id: watchProc
    running: root.enabledNow
    command: ["wl-paste", "--type", "text/plain", "--watch", "echo", "changed"]
    stdout: SplitParser { onRead: function() { if (!readProc.running) readProc.running = true } }
  }

  Process {
    id: readProc
    command: ["wl-paste", "--no-newline", "--type", "text/plain"]
    stdout: StdioCollector {
      onStreamFinished: {
        var cleaned = Clean.cleanUrl(text, root.extraList, root.allowList)
        if (cleaned === null || cleaned === text) return
        root.pendingClean = cleaned
        writeProc.command = ["wl-copy", "--type", "text/plain", "--", cleaned]
        writeProc.running = true
      }
    }
  }

  Process {
    id: writeProc
    onExited: {
      root.cleaned += 1
      if (root.notifyOn) notifyProc.running = true
    }
  }

  // Plain text: re-copies only the text/plain part, which drops fonts, colours and HTML.
  Process {
    id: plainReadProc
    command: ["wl-paste", "--no-newline", "--type", "text/plain"]
    stdout: StdioCollector {
      onStreamFinished: {
        if (text.length === 0) return
        var out = Clean.cleanUrl(text, root.extraList, root.allowList)
        plainWriteProc.command = ["wl-copy", "--type", "text/plain", "--", out === null ? text : out]
        plainWriteProc.running = true
      }
    }
  }
  Process {
    id: plainWriteProc
    onExited: notifyPlainProc.running = true
  }
  Process {
    id: notifyPlainProc
    command: ["notify-send", "-t", "1500", "Clean Paste", "Clipboard is now plain text. Paste as usual."]
  }

  IpcHandler {
    target: "vishnupiriyanv.clean-paste"
    function plain(): string { plainReadProc.running = true; return "ok" }
    function toggle(): string { root.toggleEnabled(); return "ok" }
  }

  function toggleEnabled() {
    if (!root.bar || !root.bar.shell) return
    var cur = {}
    var keys = ["enabled", "notify", "extraParams", "allowDomains"]
    for (var i = 0; i < keys.length; i++) cur[keys[i]] = root.setting(keys[i], keys[i] === "enabled" ? true : (keys[i] === "notify" ? false : ""))
    cur.enabled = !root.enabledNow
    root.bar.shell.updateEntryInline(root.moduleName, cur)
  }

  Process {
    id: notifyProc
    command: ["notify-send", "-t", "2000", "Clean Paste", "Removed tracking from the copied link"]
  }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Style.space(4)
    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "󰅍"
      color: root.enabledNow ? root.bar.barForeground : Qt.darker(root.bar.barForeground, 1.8)
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.cleaned > 0
      textFormat: Text.PlainText
      text: String(root.cleaned)
      color: root.bar.barForeground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.caption
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: function(mouse) {
      if (mouse.button === Qt.RightButton) plainReadProc.running = true
      else root.toggleEnabled()
    }
    onEntered: if (root.bar) root.bar.showTooltip(root, root.enabledNow
      ? "Clean Paste on — " + root.cleaned + " link(s) cleaned. Click to turn off." : "Clean Paste off. Click to turn on.")
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }
}
