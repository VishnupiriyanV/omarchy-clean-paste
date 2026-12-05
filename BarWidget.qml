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

  implicitWidth: row.implicitWidth + Style.space(14)
  implicitHeight: barSize

  // ---- Clipboard cycle: read -> clean -> read again (verify) -> write ----
  // Reads are capped in size and time. Text is written through stdin, never as a
  // process argument, and only if the clipboard still holds what was read.
  readonly property int maxBytes: 65536
  property string mode: ""          // "clean" or "plain" while a cycle runs
  property string pendingMode: ""   // a request that arrived during a cycle
  property string original: ""
  property string output: ""
  // The reader reports one of: ok (followed by the text), empty, big, fail. The size limit is
  // measured in bytes and the exit status is wl-paste's own, so a truncated, timed-out or
  // failed read can never be mistaken for a complete one.
  readonly property string readScript: 'f=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/clean-paste.XXXXXX") || { echo fail; exit 0; }\n'
    + 'trap \'rm -f "$f"\' EXIT\n'
    + 'timeout 2 wl-paste --no-newline --type text/plain 2>/dev/null | head -c ' + (maxBytes + 1) + ' > "$f"\n'
    + 'rc=${PIPESTATUS[0]}\n'
    + 'n=$(wc -c < "$f")\n'
    + 'if [ "$n" -gt ' + maxBytes + ' ]; then echo big\n'
    + 'elif [ "$rc" -ne 0 ]; then echo fail\n'
    + 'elif [ "$n" -eq 0 ]; then echo empty\n'
    + 'else echo ok; cat "$f"; fi\n'
  readonly property var readCommand: ["bash", "-c", readScript]

  // Splits the reader's output into { ok, text }.
  function parseRead(raw) {
    var i = raw.indexOf("\n")
    var status = i < 0 ? raw : raw.slice(0, i)
    return { ok: status === "ok", text: i < 0 ? "" : raw.slice(i + 1) }
  }

  // Starting a Process that is still shutting down is ignored, so retry until it is free.
  property var retryProc: null
  function launch(proc) {
    if (proc.running) { retryProc = proc; retryTimer.restart() }
    else proc.running = true
  }
  Timer {
    id: retryTimer
    interval: 40
    onTriggered: if (root.retryProc) root.launch(root.retryProc)
  }
  // A cycle never needs more than a few seconds; if one hangs, drop it.
  Timer {
    id: watchdog
    interval: 6000
    running: root.mode !== ""
    onTriggered: {
      readProc.running = false
      verifyProc.running = false
      writeProc.running = false
      root.retryProc = null
      root.mode = ""
      root.pendingMode = ""
    }
  }

  function begin(m) {
    if (mode !== "") {
      pendingMode = (pendingMode === "plain" || m === "plain") ? "plain" : "clean"
      return
    }
    mode = m
    launch(readProc)
  }
  function finish() {
    mode = ""
    original = ""
    output = ""
    if (pendingMode !== "") {
      var m = pendingMode
      pendingMode = ""
      begin(m)
    }
  }

  // Wakes up on every clipboard change; the content itself is read by readProc.
  Process {
    id: watchProc
    running: root.enabledNow
    command: ["wl-paste", "--type", "text/plain", "--watch", "echo", "changed"]
    stdout: SplitParser { onRead: function() { root.begin("clean") } }
  }

  Process {
    id: readProc
    command: root.readCommand
    stdout: StdioCollector {
      onStreamFinished: {
        var r = root.parseRead(text)
        if (!r.ok) { root.finish(); return }
        var cleaned = Clean.cleanUrl(r.text, root.extraList, root.allowList)
        if (root.mode === "clean" && (cleaned === null || cleaned === r.text)) { root.finish(); return }
        root.original = r.text
        root.output = cleaned === null ? r.text : cleaned
        root.launch(verifyProc)
      }
    }
  }

  // Second read right before writing: skip the write if the clipboard changed meanwhile.
  Process {
    id: verifyProc
    command: root.readCommand
    stdout: StdioCollector {
      onStreamFinished: {
        var r = root.parseRead(text)
        if (!r.ok || r.text !== root.original) { root.finish(); return }
        writeProc.stdinEnabled = true
        root.launch(writeProc)
      }
    }
  }

  Process {
    id: writeProc
    stdinEnabled: true
    command: ["wl-copy", "--type", "text/plain"]
    onStarted: { write(root.output); stdinEnabled = false }
    onExited: {
      if (root.mode === "clean") {
        root.cleaned += 1
        if (root.notifyOn) notifyProc.running = true
      } else if (root.mode === "plain") {
        notifyPlainProc.running = true
      }
      root.finish()
    }
  }

  Process {
    id: notifyPlainProc
    command: ["notify-send", "-t", "1500", "Clean Paste", "Clipboard is now plain text. Paste as usual."]
  }

  IpcHandler {
    target: "vishnupiriyanv.clean-paste"
    function plain(): string { root.begin("plain"); return "ok" }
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
          onClicked: root.begin("plain")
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
