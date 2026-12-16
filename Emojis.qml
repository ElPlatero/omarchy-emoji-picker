import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Search.js" as Search

// Tabbed picker in the spirit of Win+. : recent, emojis by category,
// special characters and Nerd Font icons.
//
// Two persisted modes, toggled in the search line:
//   collect (Ctrl+S)  Enter adds to a collection bar, Ctrl+Enter outputs it
//   copy    (Ctrl+K)  output goes to the clipboard instead of being typed
// Skin tones: a persisted default (dots in the emoji category bar) and a
// per-emoji choice (right click or Ctrl+T).
Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var shell: null
  property var manifest: null

  readonly property string dataPath: decodeURIComponent(Qt.resolvedUrl("data.json").toString().replace(/^file:\/\//, ""))
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy"
  readonly property string recentPath: stateDir + "/elplatero.emojis-recent.json"
  readonly property string settingsPath: stateDir + "/elplatero.emojis-settings.json"
  readonly property int recentMax: 48
  readonly property int searchLimit: 2000
  readonly property int bufferMax: 200

  readonly property var tabs: [
    { id: "recent", icon: "\u{F02DA}" },
    { id: "emoji", icon: "\u{F01F5}" },
    { id: "symbols", icon: "\u{F03C9}" },
    { id: "icons", icon: "\u{F0AE3}" }
  ]
  // Default (yellow) and the five Fitzpatrick tones, as swatches.
  readonly property var toneColors: ["#ffcc4d", "#f7dece", "#e0bb95", "#bf8f68", "#9b643d", "#594539"]

  property bool opened: false
  property string filterText: ""
  property int tabIndex: 1
  property var categoryIndex: ({ emoji: 0, symbols: 0, icons: 0 })
  property int selectedIndex: 0
  property bool cursorActive: false
  property var data: ({ emoji: [], symbols: [], icons: [] })
  property bool dataLoaded: false
  property var recent: []
  property bool recentReady: false
  property var items: []

  // Persisted settings
  property bool collectMode: false
  property bool copyMode: false
  property int skinTone: 0
  property bool settingsReady: false

  // Collection bar contents (one entry per chosen character)
  property var buffer: []

  // Per-emoji tone menu: index into items, or -1 when closed
  property int toneMenuIndex: -1
  property int toneMenuCursor: 0

  readonly property string tabId: tabs[tabIndex].id
  readonly property var groups: tabId === "recent" ? [] : (data[tabId] || [])
  readonly property int currentCategory: tabId === "recent" ? 0 : (categoryIndex[tabId] || 0)
  readonly property var selectedItem: cursorActive && selectedIndex >= 0 && selectedIndex < items.length ? items[selectedIndex] : null
  // The emoji (with its .t variants) the open tone menu is for.
  property var toneMenuBase: null
  readonly property var toneMenuItem: toneMenuIndex >= 0 && toneMenuIndex < items.length ? toneMenuBase : null
  // Any emoji text, plain or toned, -> its emoji entry with variants.
  property var toneLookup: ({})
  // Short message in the status line, e.g. "no skin tones".
  property string statusMessage: ""

  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily
  property int contentMargin: Style.spacing.panelPadding
  property int headerHeight: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)
  property int tabHeight: Math.max(Style.space(34), Style.font.body + Style.spacing.controlPaddingY * 2)
  property int collectHeight: Math.max(Style.space(40), Style.font.title + Style.spacing.controlPaddingY * 2)
  property int categoryHeight: Style.space(34)
  property int statusHeight: Math.max(Style.space(26), Style.font.body + Style.space(8))
  property int contentSpacing: Style.spacing.sm
  property int cardWidth: Math.min(Style.space(540), panel.width - Style.gapsOut * 2)
  property int cardHeight: Math.min(Style.space(620), panel.height - Style.gapsOut * 2)

  property int cellWidth: Math.max(Style.space(44), Style.font.display + Style.spacing.md)
  property int cellHeight: Math.max(Style.space(44), Style.font.display + Style.spacing.md)
  property int columns: Math.max(1, Math.floor(resultGrid.width / cellWidth))

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // ---- Lifecycle ---------------------------------------------------------

  function open(payloadJson) {
    root.opened = true
    root.filterText = ""
    root.buffer = []
    root.toneMenuIndex = -1
    root.tabIndex = root.recent.length > 0 ? 0 : 1
    root.selectedIndex = 0
    root.cursorActive = true
    root.rebuildDisplay()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.opened = false
  }

  function dismiss() {
    root.opened = false
    root.toneMenuIndex = -1
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "omarchy.emojis")
  }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  // ---- Data and settings ---------------------------------------------------

  function loadData(raw) {
    var parsed = Search.parseData(raw)
    if (parsed) {
      root.data = parsed
      var lookup = {}
      for (var g = 0; g < parsed.emoji.length; g++) {
        var groupItems = parsed.emoji[g].items || []
        for (var i = 0; i < groupItems.length; i++) {
          var item = groupItems[i]
          if (!item.t) continue
          lookup[item.e] = item
          for (var v = 0; v < item.t.length; v++) lookup[item.t[v]] = item
        }
      }
      root.toneLookup = lookup
    }
    root.dataLoaded = true
    if (root.opened) root.rebuildDisplay()
  }

  function loadRecent(raw) {
    var firstLoad = !root.recentReady
    root.recent = Search.parseRecent(raw, root.recentMax)
    root.recentReady = true
    // The first open after a shell start can come before the file is read.
    if (root.opened && firstLoad && root.recent.length > 0 && root.tabIndex === 1 && !root.filterText && root.buffer.length === 0)
      root.setTab(0)
    else if (root.opened) root.rebuildDisplay()
  }

  function loadSettings(raw) {
    try {
      var s = JSON.parse(String(raw || "{}"))
      root.collectMode = s.collect === true
      root.copyMode = s.copy === true
      var tone = Number(s.tone)
      root.skinTone = tone >= 0 && tone <= 5 ? Math.floor(tone) : 0
    } catch (e) {}
    root.settingsReady = true
  }

  function saveSettings() {
    if (!root.settingsReady) return
    settingsFile.setText(JSON.stringify({ collect: root.collectMode, copy: root.copyMode, tone: root.skinTone }) + "\n")
  }

  function setCollectMode(on) {
    root.collectMode = on
    if (!on) root.buffer = []
    root.saveSettings()
  }

  function setCopyMode(on) {
    root.copyMode = on
    root.saveSettings()
  }

  function setSkinTone(tone) {
    root.skinTone = tone
    root.saveSettings()
  }

  function modeText() {
    if (root.collectMode) return strings.t(root.copyMode ? "mode.collectCopy" : "mode.collectInsert")
    return strings.t(root.copyMode ? "mode.copy" : "mode.insert")
  }

  // ---- Display -------------------------------------------------------------

  // German name when the shell speaks German, else the English one.
  function itemName(item) {
    if (!item) return ""
    if (item.d && String(Commons.I18n.language || "").indexOf("de") === 0) return item.d
    return item.n || ""
  }

  function displayChar(item) {
    if (!item) return ""
    if (root.skinTone > 0 && item.t && item.t.length === 5) return item.t[root.skinTone - 1]
    return item.e
  }

  function rebuildDisplay() {
    pointerGate.reset()
    root.toneMenuIndex = -1
    var out
    if (root.filterText) {
      // Searching from Recent looks through everything.
      var scope = root.tabId === "recent"
        ? [{ items: root.recent }].concat(root.data.emoji, root.data.symbols, root.data.icons)
        : root.groups
      out = Search.search(scope, root.filterText, root.searchLimit)
    } else if (root.tabId === "recent") {
      out = root.recent
    } else {
      var group = root.groups[root.currentCategory]
      out = group ? group.items : []
    }
    root.items = out

    if (out.length === 0) selectedIndex = 0
    else if (selectedIndex >= out.length) selectedIndex = out.length - 1
    else if (selectedIndex < 0) selectedIndex = 0
    cursorActive = out.length > 0

    Qt.callLater(function() {
      if (root.items.length > 0) resultGrid.positionViewAtIndex(root.selectedIndex, GridView.Contain)
    })
  }

  function setTab(index) {
    var count = root.tabs.length
    root.tabIndex = (index + count) % count
    root.selectedIndex = 0
    resultGrid.positionViewAtBeginning()
    root.rebuildDisplay()
  }

  function setCategory(index) {
    if (root.tabId === "recent" || root.groups.length === 0) return
    var count = root.groups.length
    var next = Object.assign({}, root.categoryIndex)
    next[root.tabId] = (index + count) % count
    root.categoryIndex = next
    if (root.filterText) root.filterText = ""
    root.selectedIndex = 0
    resultGrid.positionViewAtBeginning()
    root.rebuildDisplay()
  }

  function moveTo(index) {
    var count = root.items.length
    if (count === 0) return
    pointerGate.reset()
    root.toneMenuIndex = -1
    if (!cursorActive) {
      cursorActive = true
      selectedIndex = 0
    } else {
      selectedIndex = Math.max(0, Math.min(count - 1, index))
    }
    resultGrid.positionViewAtIndex(selectedIndex, GridView.Contain)
  }

  function select(delta) {
    var count = root.items.length
    if (count === 0) return
    if (!cursorActive) return moveTo(0)
    moveTo((selectedIndex + delta + count) % count)
  }

  function selectRow(delta) { moveTo(selectedIndex + delta * columns) }

  function selectPage(delta) {
    var visibleRows = Math.max(1, Math.floor(resultGrid.height / cellHeight))
    moveTo(selectedIndex + delta * columns * visibleRows)
  }

  function setFilter(nextFilter) {
    root.filterText = nextFilter
    root.selectedIndex = 0
    root.cursorActive = true
    root.rebuildDisplay()
  }

  // ---- Choosing and output ---------------------------------------------------

  function activateIndex(index) {
    if (index < 0 || index >= root.items.length) return
    var item = root.items[index]
    root.choose(item, root.displayChar(item))
  }

  // chars: the exact text chosen (with skin tone applied)
  function choose(item, chars) {
    if (!item || !chars) return
    root.toneMenuIndex = -1
    root.remember(item, chars)
    if (root.collectMode) {
      if (root.buffer.length >= root.bufferMax) return
      root.buffer = root.buffer.concat([chars])
      // A search has done its job once its result is collected.
      if (root.filterText) root.setFilter("")
    } else {
      root.output(chars)
    }
  }

  function remember(item, chars) {
    root.recent = Search.pushRecent(root.recent, { e: chars, n: item.n, d: item.d, k: item.k }, root.recentMax)
    if (root.recentReady) recentFile.setText(JSON.stringify(root.recent) + "\n")
  }

  function commit() {
    if (root.buffer.length > 0) root.output(root.buffer.join(""))
    else if (root.selectedItem) {
      var chars = root.displayChar(root.selectedItem)
      root.remember(root.selectedItem, chars)
      root.output(chars)
    }
  }

  function output(text) {
    if (!text) return
    root.buffer = []
    root.dismiss()
    if (root.copyMode) {
      Quickshell.execDetached(["wl-copy", "--type", "text/plain", "--", text])
      Quickshell.execDetached(["omarchy-notification-send", "--transient", "-t", "2500", "-g", "\u{F018F}",
                               strings.t("copied"), text])
    } else {
      Quickshell.execDetached([root.omarchyPath + "/bin/omarchy-menu-emoji-insert", text])
    }
  }

  function removeLast() {
    if (root.buffer.length > 0) root.buffer = root.buffer.slice(0, -1)
  }

  // ---- Per-emoji tone menu ---------------------------------------------------

  function openToneMenu(index) {
    if (index < 0 || index >= root.items.length) return
    var item = root.items[index]
    root.selectedIndex = index
    root.cursorActive = true
    // Recent entries hold just the chosen text; find the emoji it came from.
    var base = item ? (item.t ? item : root.toneLookup[item.e]) : null
    if (!base) {
      root.flashStatus(strings.t("noTones"))
      return
    }
    var current = base.t.indexOf(item.e)
    root.toneMenuCursor = item.t ? root.skinTone : current + 1
    root.toneMenuBase = base
    root.toneMenuIndex = index
  }

  function toneMenuChars(tone) {
    var item = root.toneMenuItem
    if (!item) return ""
    return tone === 0 ? item.e : item.t[tone - 1]
  }

  function pickTone(tone) {
    var item = root.toneMenuItem
    if (!item) return
    root.choose(item, root.toneMenuChars(tone))
  }

  function flashStatus(message) {
    root.statusMessage = message
    statusTimer.restart()
  }

  Timer {
    id: statusTimer
    interval: 2000
    onTriggered: root.statusMessage = ""
  }

  function categoryName(tabId, group) {
    return group ? strings.t("category." + tabId + "." + group.id) : ""
  }

  PointerMoveGate {
    id: pointerGate
    referenceItem: card
  }

  FileView {
    path: root.dataPath
    onLoaded: root.loadData(text())
  }

  FileView {
    id: recentFile
    path: root.recentPath
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadRecent(text())
    onLoadFailed: root.loadRecent("[]")
  }

  FileView {
    id: settingsFile
    path: root.settingsPath
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadSettings(text())
    onLoadFailed: root.loadSettings("{}")
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
  }

  // Small square icon button for the search line.
  component ModeButton: Rectangle {
    id: modeButton
    property string glyph: ""
    property bool active: false
    signal activated()

    width: height
    radius: root.cornerRadius
    color: active ? root.selectedBackground : (hover.containsMouse ? Qt.alpha(root.selectedBackground, 0.5) : "transparent")

    Text {
      textFormat: Text.PlainText
      anchors.centerIn: parent
      text: modeButton.glyph
      color: modeButton.active ? root.selectedText : root.foreground
      opacity: modeButton.active ? 1 : 0.6
      font.family: root.fontFamily
      font.pixelSize: Style.font.heading
    }

    MouseArea {
      id: hover
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: modeButton.activated()
    }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "omarchy-emojis"

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: root.cardHeight
      radius: root.cornerRadius
      anchors.centerIn: parent
      color: root.background
      borderSpec: root.borderSpec
      padding: root.contentMargin

      MouseArea { anchors.fill: parent; onClicked: root.toneMenuIndex = -1 }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          var ctrl = event.modifiers & Qt.ControlModifier
          var enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
          event.accepted = true

          // Tone menu takes the keys while it is open.
          if (root.toneMenuIndex >= 0) {
            if (Util.readingKey(event) === Qt.Key_Left) root.toneMenuCursor = (root.toneMenuCursor + 5) % 6
            else if (Util.readingKey(event) === Qt.Key_Right) root.toneMenuCursor = (root.toneMenuCursor + 1) % 6
            else if (enter) root.pickTone(root.toneMenuCursor)
            else if (event.key >= Qt.Key_0 && event.key <= Qt.Key_5) root.pickTone(event.key - Qt.Key_0)
            else root.toneMenuIndex = -1
            return
          }

          if (event.key === Qt.Key_Escape) {
            if (root.filterText) root.setFilter("")
            else if (root.buffer.length > 0) root.buffer = []
            else root.dismiss()
          } else if (enter && ctrl) {
            root.commit()
          } else if (ctrl && event.key === Qt.Key_S) {
            root.setCollectMode(!root.collectMode)
          } else if (ctrl && event.key === Qt.Key_K) {
            root.setCopyMode(!root.copyMode)
          } else if (ctrl && event.key === Qt.Key_T) {
            root.openToneMenu(root.selectedIndex)
          } else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
            root.setTab(root.tabIndex - 1)
          } else if (event.key === Qt.Key_Tab) {
            root.setTab(root.tabIndex + 1)
          } else if (ctrl && Util.readingKey(event) === Qt.Key_Left) {
            root.setCategory(root.currentCategory - 1)
          } else if (ctrl && Util.readingKey(event) === Qt.Key_Right) {
            root.setCategory(root.currentCategory + 1)
          } else if (ctrl && event.key >= Qt.Key_1 && event.key <= Qt.Key_4) {
            root.setTab(event.key - Qt.Key_1)
          } else if (event.key === Qt.Key_Backspace && !root.filterText && root.buffer.length > 0) {
            root.removeLast()
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
          } else if (Util.readingKey(event) === Qt.Key_Left) {
            root.select(-1)
          } else if (Util.readingKey(event) === Qt.Key_Right) {
            root.select(1)
          } else if (event.key === Qt.Key_Up) {
            root.selectRow(-1)
          } else if (event.key === Qt.Key_Down) {
            root.selectRow(1)
          } else if (event.key === Qt.Key_PageUp) {
            root.selectPage(-1)
          } else if (event.key === Qt.Key_PageDown) {
            root.selectPage(1)
          } else if (event.key === Qt.Key_Home && ctrl) {
            root.moveTo(0)
          } else if (event.key === Qt.Key_End && ctrl) {
            root.moveTo(root.items.length - 1)
          } else if (enter) {
            if (root.cursorActive) root.activateIndex(root.selectedIndex)
            else if (root.items.length > 0) root.cursorActive = true
          } else if (event.key === Qt.Key_Space && !root.filterText) {
            // A leading space would match everything; ignore it.
          } else if (!ctrl && event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
            root.setFilter(root.filterText + event.text)
          } else {
            event.accepted = false
          }
        }
      }

      Column {
        id: content
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: root.contentSpacing

        // Search line with the two mode switches
        Item {
          width: parent.width
          height: root.headerHeight

          // Looks like an input field: the overlay always holds the keyboard,
          // so the caret always blinks here.
          Rectangle {
            id: searchField
            anchors.left: parent.left
            anchors.right: modeButtons.left
            anchors.rightMargin: Style.spacing.sm
            height: parent.height
            radius: root.cornerRadius
            color: Qt.alpha(root.foreground, 0.06)
            border.width: Math.max(1, Style.space(1))
            border.color: Qt.alpha(root.border, root.filterText ? 1 : 0.7)

            Label {
              id: searchIcon
              anchors.left: parent.left
              anchors.leftMargin: Style.spacing.md
              anchors.verticalCenter: parent.verticalCenter
              text: "\u{F0349}"
              opacity: 0.7
              font.pixelSize: Style.font.heading
            }

            Label {
              id: searchText
              anchors.left: searchIcon.right
              anchors.leftMargin: Style.spacing.sm
              anchors.verticalCenter: parent.verticalCenter
              width: Math.min(implicitWidth, searchField.width - x - Style.spacing.md - caret.width)
              elide: Text.ElideLeft
              text: root.filterText
              font.pixelSize: Style.font.heading
            }

            Rectangle {
              id: caret
              anchors.left: searchText.right
              anchors.leftMargin: root.filterText ? Style.space(1) : 0
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(2, Style.space(2))
              height: Style.font.heading + Style.space(4)
              color: root.foreground
              visible: root.opened && caretBlink.on

              Timer {
                id: caretBlink
                property bool on: true
                interval: 530
                repeat: true
                running: root.opened
                onTriggered: on = !on
                onRunningChanged: on = true
              }
            }

            Label {
              anchors.left: caret.right
              anchors.leftMargin: Style.spacing.xs
              anchors.right: parent.right
              anchors.rightMargin: Style.spacing.md
              anchors.verticalCenter: parent.verticalCenter
              visible: !root.filterText
              text: strings.t("search")
              opacity: 0.45
              font.pixelSize: Style.font.heading
            }
          }

          Row {
            id: modeButtons
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            spacing: Style.spacing.xs

            ModeButton {
              height: parent.height
              glyph: "\u{F0412}"
              active: root.collectMode
              onActivated: root.setCollectMode(!root.collectMode)
            }
            ModeButton {
              height: parent.height
              glyph: root.copyMode ? "\u{F014C}" : "\u{F097B}"
              active: root.copyMode
              onActivated: root.setCopyMode(!root.copyMode)
            }
          }
        }

        // Collection bar (collect mode only)
        Rectangle {
          id: collectBar
          visible: root.collectMode
          width: parent.width
          height: root.collectHeight
          radius: root.cornerRadius
          color: Qt.alpha(root.selectedBackground, 0.35)

          Label {
            anchors.left: parent.left
            anchors.leftMargin: Style.spacing.md
            anchors.right: commitButton.left
            anchors.rightMargin: Style.spacing.sm
            height: parent.height
            elide: Text.ElideLeft
            font.pixelSize: Style.font.title
            text: root.buffer.length > 0 ? root.buffer.join("") : strings.t("collectEmpty")
            opacity: root.buffer.length > 0 ? 1 : 0.5
          }

          Rectangle {
            id: commitButton
            anchors.right: parent.right
            anchors.rightMargin: Style.space(4)
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height - Style.space(8)
            width: commitLabel.implicitWidth + Style.spacing.md * 2
            radius: root.cornerRadius
            color: commitHover.containsMouse && root.buffer.length > 0 ? root.selectedBackground : "transparent"
            opacity: root.buffer.length > 0 ? 1 : 0.4

            Label {
              id: commitLabel
              anchors.centerIn: parent
              text: "\u{F0311} " + strings.t(root.copyMode ? "action.copy" : "action.insert")
              color: commitHover.containsMouse && root.buffer.length > 0 ? root.selectedText : root.foreground
            }

            MouseArea {
              id: commitHover
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.commit()
            }
          }
        }

        // Section tabs
        Row {
          id: tabRow
          width: parent.width
          height: root.tabHeight

          Repeater {
            model: root.tabs

            Rectangle {
              required property int index
              required property var modelData
              readonly property bool current: index === root.tabIndex

              width: tabRow.width / root.tabs.length
              height: tabRow.height
              radius: root.cornerRadius
              color: current ? root.selectedBackground : "transparent"

              Row {
                anchors.centerIn: parent
                spacing: Style.spacing.sm

                Label {
                  text: parent.parent.modelData.icon
                  color: parent.parent.current ? root.selectedText : root.foreground
                  opacity: parent.parent.current ? 1 : 0.7
                }
                Label {
                  text: strings.t("tab." + parent.parent.modelData.id)
                  color: parent.parent.current ? root.selectedText : root.foreground
                  opacity: parent.parent.current ? 1 : 0.7
                  font.bold: parent.parent.current
                }
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.setTab(parent.index)
              }
            }
          }
        }

        // Categories of the current section, and the skin tone swatches
        Item {
          id: categoryBar
          width: parent.width
          height: root.categoryHeight

          readonly property bool showTones: root.tabId === "emoji"
          readonly property real toneWidth: showTones ? toneRow.width + Style.spacing.md : 0

          Label {
            anchors.fill: parent
            visible: root.tabId === "recent"
            horizontalAlignment: Text.AlignHCenter
            opacity: 0.5
            text: strings.t("hint")
          }

          Row {
            id: categoryRow
            anchors.left: parent.left
            height: parent.height
            visible: root.tabId !== "recent"
            opacity: root.filterText ? 0.35 : 1

            Repeater {
              model: root.groups

              Rectangle {
                required property int index
                required property var modelData
                readonly property bool current: index === root.currentCategory && !root.filterText

                width: Math.min(root.cellWidth, (categoryBar.width - categoryBar.toneWidth) / Math.max(1, root.groups.length))
                height: categoryRow.height
                radius: root.cornerRadius
                color: "transparent"

                Text {
                  textFormat: Text.PlainText
                  anchors.centerIn: parent
                  text: parent.modelData.icon
                  color: root.foreground
                  opacity: parent.current ? 1 : 0.7
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.heading
                }

                Rectangle {
                  anchors.bottom: parent.bottom
                  anchors.horizontalCenter: parent.horizontalCenter
                  width: parent.width * 0.6
                  height: Math.max(2, Style.space(2))
                  radius: height / 2
                  color: root.selectedBackground
                  visible: parent.current
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.setCategory(parent.index)
                }
              }
            }
          }

          Row {
            id: toneRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: categoryBar.showTones
            spacing: Style.space(4)

            Repeater {
              model: root.toneColors

              Rectangle {
                required property int index
                required property var modelData
                readonly property bool current: index === root.skinTone

                width: Style.space(18)
                height: width
                radius: width / 2
                color: modelData
                border.width: current ? Math.max(2, Style.space(2)) : 0
                border.color: root.foreground

                MouseArea {
                  anchors.fill: parent
                  anchors.margins: -Style.space(2)
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.setSkinTone(parent.index)
                }
              }
            }
          }
        }

        // Grid
        Item {
          id: gridArea
          width: parent.width
          height: parent.height - root.headerHeight - root.tabHeight - root.categoryHeight - root.statusHeight
            - root.contentSpacing * 4 - (root.collectMode ? root.collectHeight + root.contentSpacing : 0)

          GridView {
            id: resultGrid
            objectName: "emojiGrid"
            anchors.fill: parent
            model: root.items
            clip: true
            cellWidth: root.cellWidth
            cellHeight: root.cellHeight
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: root.cellHeight * 4

            WheelHandler {
              acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
              target: null
              onWheel: function(event) {
                var delta = event.pixelDelta.y * Style.touchpadScrollFactor || event.angleDelta.y / 120 * root.cellHeight * 3
                if (delta === 0) return
                pointerGate.reset()
                root.toneMenuIndex = -1
                var bottom = resultGrid.originY + Math.max(0, resultGrid.contentHeight - resultGrid.height)
                resultGrid.contentY = Math.max(resultGrid.originY, Math.min(bottom, resultGrid.contentY - delta))
                event.accepted = true
              }
            }

            delegate: Rectangle {
              id: cell
              required property int index
              required property var modelData

              readonly property bool hasCursor: root.cursorActive && index === root.selectedIndex

              width: root.cellWidth
              height: root.cellHeight
              radius: root.cornerRadius
              color: hasCursor ? root.selectedBackground : "transparent"

              Text {
                textFormat: Text.PlainText
                text: root.displayChar(cell.modelData)
                color: cell.hasCursor ? root.selectedText : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
              }

              // Marks emojis that come in skin tones.
              Rectangle {
                visible: !!cell.modelData.t || !!root.toneLookup[cell.modelData.e]
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Style.space(4)
                width: Style.space(5)
                height: width
                radius: width / 2
                color: root.foreground
                opacity: 0.35
              }

              MouseArea {
                id: mouseArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: function(mouse) {
                  if (root.toneMenuIndex >= 0) return
                  if (!pointerGate.moved(mouseArea, mouse)) return
                  root.cursorActive = true
                  root.selectedIndex = cell.index
                }
                onClicked: function(mouse) {
                  if (mouse.button === Qt.RightButton) {
                    root.openToneMenu(cell.index)
                    return
                  }
                  root.cursorActive = true
                  root.selectedIndex = cell.index
                  root.activateIndex(cell.index)
                }
              }
            }
          }

          // Per-emoji skin tone menu, anchored to its cell
          Rectangle {
            id: toneMenu
            visible: root.toneMenuItem !== null
            z: 10

            readonly property int cellX: (root.toneMenuIndex % root.columns) * root.cellWidth
            readonly property int cellY: Math.floor(root.toneMenuIndex / root.columns) * root.cellHeight - resultGrid.contentY + resultGrid.originY

            width: root.cellWidth * 6 + Style.space(8)
            height: root.cellHeight + Style.space(8)
            x: Math.max(0, Math.min(gridArea.width - width, cellX + root.cellWidth / 2 - width / 2))
            y: cellY + root.cellHeight + height <= gridArea.height ? cellY + root.cellHeight : Math.max(0, cellY - height)
            radius: root.cornerRadius
            color: root.background
            border.width: Math.max(1, Style.space(1))
            border.color: root.border

            MouseArea { anchors.fill: parent }

            Row {
              anchors.centerIn: parent

              Repeater {
                model: 6

                Rectangle {
                  id: toneCell
                  required property int index
                  readonly property bool current: index === root.toneMenuCursor

                  width: root.cellWidth
                  height: root.cellHeight
                  radius: root.cornerRadius
                  color: current ? root.selectedBackground : "transparent"

                  Text {
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    text: root.toneMenuChars(toneCell.index)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.display
                  }

                  MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.toneMenuCursor = toneCell.index
                    onClicked: root.pickTone(toneCell.index)
                  }
                }
              }
            }
          }

          Column {
            anchors.centerIn: parent
            width: parent.width - 2 * root.contentMargin
            spacing: Style.space(8)
            visible: root.dataLoaded && root.items.length === 0

            Text {
              textFormat: Text.PlainText
              text: root.filterText ? "\u{F01F8}" : "\u{F02DA}"
              color: root.selectedText
              opacity: 0.8
              font.family: root.fontFamily
              font.pixelSize: Style.font.displayLarge
              horizontalAlignment: Text.AlignHCenter
              width: parent.width
            }

            Label {
              text: root.filterText ? strings.t("noMatches").arg(root.filterText) : strings.t("recentEmpty")
              opacity: 0.7
              font.pixelSize: Style.font.title
              horizontalAlignment: Text.AlignHCenter
              width: parent.width
            }
          }
        }

        // Status line: name of the highlighted character; mode on the right
        Item {
          width: parent.width
          height: root.statusHeight

          Label {
            anchors.left: parent.left
            anchors.right: modeLabel.left
            anchors.rightMargin: Style.spacing.md
            height: parent.height
            opacity: 0.75
            text: root.statusMessage
              ? root.statusMessage
              : root.selectedItem && root.selectedItem.n
              ? root.itemName(root.selectedItem)
              : (root.tabId === "recent" ? strings.t("tab.recent") : root.categoryName(root.tabId, root.groups[root.currentCategory]))
          }

          Label {
            id: modeLabel
            anchors.right: parent.right
            height: parent.height
            opacity: 0.45
            elide: Text.ElideNone
            text: (root.filterText
              ? strings.tn("matches", root.items.length).arg(Commons.I18n.formatNumber(root.items.length)) + " · "
              : "") + root.modeText()
          }
        }
      }
    }
  }
}
