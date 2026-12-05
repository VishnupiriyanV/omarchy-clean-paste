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
    function settings(): string { root.popupOpen = !root.popupOpen; return "ok" }
  }

  readonly property var defaultsMap: ({ enabled: true, notify: false, extraParams: "", allowDomains: "" })
  property bool popupOpen: false
  function close() { popupOpen = false }

  // Saves one or more options on this widget's entry in shell.json.
  function saveSettings(patch) {
    if (!root.bar || !root.bar.shell) return
    var cur = {}
    for (var k in defaultsMap) cur[k] = root.setting(k, defaultsMap[k])
    for (var p in patch) cur[p] = patch[p]
    root.bar.shell.updateEntryInline(root.moduleName, cur)
  }
  function toggleEnabled() { saveSettings({ enabled: !enabledNow }) }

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
      if (mouse.button === Qt.RightButton) root.toggleEnabled()
      else root.popupOpen = !root.popupOpen
    }
    onEntered: if (root.bar) root.bar.showTooltip(root, root.enabledNow
      ? "Clean Paste on — " + root.cleaned + " link(s) cleaned. Click to turn off." : "Clean Paste off. Right-click to turn on.")
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(300))
    contentHeight: popup.fittedContentHeight(col.implicitHeight)

    Column {
      id: col
      width: parent.width
      spacing: Style.space(10)

      Text {
        textFormat: Text.PlainText
        text: "Clean Paste"
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }
      Text {
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: root.cleaned + " link(s) cleaned since the shell started"
        color: Qt.darker(root.bar.foreground, 1.4)
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.caption
      }

      Toggle {
        width: parent.width
        label: "Clean copied links"
        description: "Remove utm_*, fbclid, gclid and similar"
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        checked: root.enabledNow
        onClicked: root.saveSettings({ enabled: !root.enabledNow })
      }
      Toggle {
        width: parent.width
        label: "Notify when cleaned"
        description: "Desktop notification for each link"
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        checked: root.notifyOn
        onClicked: root.saveSettings({ notify: !root.notifyOn })
      }

      Text {
        textFormat: Text.PlainText
        text: "Extra parameters to strip"
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.caption
      }
      TextField {
        width: parent.width
        text: String(root.setting("extraParams", ""))
        placeholderText: "ref, campaign"
        foreground: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body
        onEditingFinished: root.saveSettings({ extraParams: text })
      }

      Text {
        textFormat: Text.PlainText
        text: "Never touch these sites"
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.caption
      }
      TextField {
        width: parent.width
        text: String(root.setting("allowDomains", ""))
        placeholderText: "example.com, shop.example"
        foreground: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body
        onEditingFinished: root.saveSettings({ allowDomains: text })
      }

      Row {
        spacing: Style.space(8)
        Button {
          text: "Copy as plain text"
          tooltipText: "Drop fonts and colours from the clipboard"
          foreground: root.bar.foreground
          onClicked: plainReadProc.running = true
        }
        Button {
          text: "Reset"
          foreground: root.bar.foreground
          onClicked: root.saveSettings(root.defaultsMap)
        }
      }

      Text {
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: "Shortcut: Super + Ctrl + Shift + V copies as plain text (add it to bindings.lua, see the README)"
        color: Qt.darker(root.bar.foreground, 1.4)
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }
}
