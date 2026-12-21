import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
    id: root

    moduleName: "io.github.zmata535-dev.monote"
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    property bool popupOpen: false
    property bool panelOnRight: true
    property bool noteOpen: false
    property bool editingNote: false
    property bool hostEditing: false
    property bool inputYielded: true
    property bool colorPickerOpen: false
    property bool aboutOpen: false
    property bool updateAvailable: false
    property string editOriginal: ""
    property double editOriginalUpdatedAt: 0
    property string editOriginalUpdatedBy: ""
    property var notes: []
    property var pendingConflicts: []
    property int refreshAdded: 0
    property int refreshReplaced: 0
    property int refreshKept: 0
    property int selectedIndex: 0
    property string host: ""
    property string connectedHost: ""
    property int port: 45455
    property string status: ""
    property string statusKey: ""
    property string statusArg: ""
    property bool busy: false
    readonly property real toolbarButtonHeight: Style.space(28)
    readonly property real toolbarGlyphSize: Style.font.title * 1.15
    readonly property var palette: ["#1D222A", "#2A1A23", "#4A1D24", "#473020", "#453A10", "#173322", "#192D4A", "#322640", "#40202B"]
    readonly property var paletteNames: ["Charcoal", "Raisin", "Burgundy", "Umber", "Ochre", "Forest", "Navy", "Purple", "Wine"]
    readonly property string dataDir: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
    readonly property string storagePath: dataDir + "/Monote/notes.json"
    readonly property string settingsPath: dataDir + "/Monote/settings.json"
    readonly property string helperPath: Qt.resolvedUrl("sync_helper.py").toString().replace("file://", "")

    Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

    component NoteButton: Button {
        id: control
        property bool selected: false
        horizontalPadding: 0
        verticalPadding: 0
        background: Rectangle {
            radius: 8
            antialiasing: true
            color: !control.enabled ? Util.alpha(Commons.Color.menu.text, 0.02)
                : (control.down ? Style.pressedFillFor(Commons.Color.menu.text, Commons.Color.accent, Commons.Color.urgent)
                : (control.hovered ? Style.hoverFillFor(Commons.Color.menu.text, Commons.Color.accent, Commons.Color.urgent)
                : (control.selected ? Style.selectedFillFor(Commons.Color.menu.text, Commons.Color.accent, Commons.Color.urgent)
                : Style.normalFillFor(Commons.Color.menu.text, Commons.Color.accent, Commons.Color.urgent))))
            border.width: 1
            border.color: !control.enabled ? Util.alpha(Commons.Color.menu.text, 0.15)
                : (control.hovered || control.selected || control.down ? Commons.Color.accent
                : Style.normalBorderFor(Commons.Color.menu.text, Commons.Color.accent, Commons.Color.urgent))
        }
    }

    function setStatus(key, arg) {
        statusKey = key
        statusArg = arg === undefined ? "" : String(arg)
        status = ""
        var note = currentNote()
        if (note && noteOpen) {
            note.sync_status_key = key
            note.sync_status_arg = statusArg
            notes = notes.slice()
            saveNotes()
        }
    }

    function safeParse(raw, fallback) {
        try { return JSON.parse(String(raw || "")) } catch (error) { return fallback }
    }
    function saveNotes() {
        notesSaveTimer.stop()
        notesFile.setText(JSON.stringify(notes, null, 2) + "\n")
    }
    function saveSettings() { settingsFile.setText(JSON.stringify({ ip: host, port: port }, null, 2) + "\n") }
    function currentNote() { return notes.length && selectedIndex >= 0 && selectedIndex < notes.length ? notes[selectedIndex] : null }
    function syncEditorText() {
        var text = currentNote() ? String(currentNote().text || "") : ""
        if (editor.text !== text) editor.text = text
    }
    function syncHostInput() {
        if (hostInput.text !== root.host) hostInput.text = root.host
    }
    readonly property color currentNoteColor: noteColorFor(currentNote() ? currentNote().color : palette[1])
    readonly property color currentNoteTextColor: contrastTextColor(currentNoteColor)
    readonly property bool currentNoteHasMarker: !!currentNote() && currentNote().marker_line !== undefined && currentNote().marker_line !== null
    function markerPosition() {
        if (!currentNoteHasMarker) return 0
        var line = Math.max(0, Number(currentNote().marker_line) || 0)
        var start = 0
        for (var i = 0; i < line; i++) {
            var newline = editor.text.indexOf("\n", start)
            if (newline < 0) return editor.text.length
            start = newline + 1
        }
        return start
    }
    function invertedColor(value) {
        return contrastTextColor(value)
    }
    function noteColorFor(value) {
        var color = Qt.color(value)
        return color.valid ? color : Qt.color(palette[1])
    }
    function contrastTextColor(value) {
        var color = noteColorFor(value)
        function linear(channel) {
            return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4)
        }
        var luminance = 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b)
        return luminance > 0.179 ? "#111318" : "#FFFFFF"
    }
    function visibleNotes() {
        return notes.filter(function(note) { return !note.deleted || note.delete_requested === true }).sort(function(a, b) {
            var pinnedOrder = Number(b.pinned === true) - Number(a.pinned === true)
            return pinnedOrder || Number(b.updated_at || 0) - Number(a.updated_at || 0)
        })
    }
    function setEditMode(enabled) {
        if (enabled && currentNote() && currentNote().delete_requested === true) return
        editingNote = enabled
        inputYielded = !enabled
        if (!enabled) return
        Qt.callLater(function() {
            if (!root.noteOpen || !root.editingNote || root.inputYielded) return
            editor.forceActiveFocus()
            editor.cursorPosition = editor.length
        })
    }
    function addNote() {
        var note = { id: makeId(), text: "", color: palette[1], deleted: false, pinned: false, updated_at: Date.now(), updated_by: "quickshell:" + Quickshell.env("HOSTNAME") }
        notes = [note].concat(notes)
        selectedIndex = 0
        editOriginal = ""
        editOriginalUpdatedAt = note.updated_at
        editOriginalUpdatedBy = note.updated_by
        noteOpen = true
        note.sync_status_key = "status.sync_hint"
        note.sync_status_arg = ""
        syncEditorText()
        setEditMode(true)
        colorPickerOpen = false
        saveNotes()
        setStatus("status.created")
    }
    function openNoteAt(id) {
        var found = false
        for (var i = 0; i < notes.length; i++) {
            if (notes[i].id === id) { selectedIndex = i; found = true; break }
        }
        if (!found) return
        noteOpen = true
        if (!notes[i].sync_status_key) {
            notes[i].sync_status_key = "status.sync_hint"
            notes = notes.slice()
        }
        syncEditorText()
        setEditMode(false)
        colorPickerOpen = false
    }
    function toggleCurrentPin() {
        var note = currentNote()
        if (!note) return
        note.pinned = note.pinned !== true
        note.updated_at = Date.now()
        note.updated_by = "quickshell"
        notes = notes.slice()
        saveNotes()
        setStatus(note.pinned ? "status.pinned" : "status.unpinned")
    }
    function backToNotes() {
        if (editingNote) saveNotes()
        setEditMode(false)
        hostEditing = false
        noteOpen = false
        editOriginal = ""
        colorPickerOpen = false
    }
    function saveEdit() {
        if (editingNote) updateCurrentText(editor.text)
        setEditMode(false)
        saveNotes()
    }
    function makeId() {
        return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, function(c) {
            var r = Math.random() * 16 | 0
            return (c === "x" ? r : (r & 3 | 8)).toString(16)
        })
    }
    function updateCurrentText(value) {
        var note = currentNote()
        if (!note) return
        note.text = value
        note.updated_at = Date.now()
        note.updated_by = "quickshell"
        notes = notes.slice()
        notesSaveTimer.restart()
    }
    function setCurrentColor(color) {
        var note = currentNote()
        if (!note) return
        note.color = color
        note.updated_at = Date.now()
        note.updated_by = "quickshell"
        notes = notes.slice()
        saveNotes()
        colorPickerOpen = false
    }
    function deleteCurrent() {
        if (editingNote) saveEdit()
        var note = currentNote()
        if (!note || note.delete_requested === true) return
        note.deleted = true
        note.delete_requested = true
        note.updated_at = Date.now()
        note.updated_by = "quickshell:" + Quickshell.env("HOSTNAME")
        notes = notes.slice()
        saveNotes()
        setStatus("status.delete_request_ready")
    }
    function copyCurrentNote() {
        var note = currentNote()
        if (!note) return
        Quickshell.execDetached(["bash", "-c", "printf '%s' \"$1\" | wl-copy", "io.github.zmata535-dev.monote-copy", String(note.text || "")])
        setStatus("status.copied")
    }
    function panelTargetX() {
        var margin = Math.min(12, Math.max(0, (panelWindow.width - card.width) / 2))
        return root.panelOnRight
            ? Math.max(margin, panelWindow.width - card.width - margin)
            : margin
    }
    function panelEntryX(targetX) {
        var margin = 12
        return targetX + card.width / 2 > panelWindow.width / 2
            ? panelWindow.width + margin
            : -card.width - margin
    }
    function openPanelWithSlide() {
        panelWindow.openTargetX = panelTargetX()
        panelWindow.cardX = panelEntryX(panelWindow.openTargetX)
        slideIn.to = panelWindow.openTargetX
        slideIn.restart()
    }
    function openOtherSide() {
        if (!popupOpen) {
            popupOpen = true
            return
        }

        panelOnRight = !panelOnRight
        Qt.callLater(function() {
            if (!root.popupOpen) return
            panelWindow.openTargetX = root.panelTargetX()
            slideIn.stop()
            moveToOpenSide.to = panelWindow.openTargetX
            moveToOpenSide.restart()
        })
    }
    function invokeSync(mode) {
        if (busy) { setStatus("status.busy"); return }
        var note = currentNote()
        var needsNote = mode === "push" || mode === "pull"
        if (mode !== "discover" && !host.trim()) { setStatus("status.enter_server"); return }
        if (needsNote && !note) { setStatus("status.select_note"); return }
        if (note) saveNotes()
        busy = true
        setStatus(mode === "discover" ? "status.searching" : (mode === "connect" ? "status.connecting" : (mode === "refresh" ? "status.refreshing" : (mode === "push" ? "status.pushing" : "status.pulling"))))
        var args = ["python3", helperPath, mode]
        syncProcess.payload = ""
        syncProcess.stdinEnabled = mode === "push"
        if (mode !== "discover") {
            args.push(host.trim(), String(port))
            if (mode === "push") syncProcess.payload = JSON.stringify(note)
            else if (mode === "pull") args.push(note.id)
        }
        syncProcess.command = args
        syncProcess.running = true
    }
    function checkForUpdates() {
        setStatus("status.checking_updates")
        updateProcess.command = ["python3", helperPath, "check-update"]
        updateProcess.running = true
    }
    function onUpdateResult(raw, exitCode) {
        var result = safeParse(raw, null)
        if (exitCode !== 0 || !result || !result.ok) {
            statusKey = ""
            status = result && result.error ? result.error : strings.t("status.update_failed")
            return
        }
        updateAvailable = result.update_available === true
        statusKey = ""
        status = updateAvailable ? strings.t("status.update_available").replace("%1", result.latest)
                                 : strings.t("status.up_to_date").replace("%1", result.current)
    }
    function onSyncResult(raw, exitCode) {
        busy = false
        var result = safeParse(raw, null)
        if (exitCode !== 0 || !result || !result.ok) {
            statusKey = ""
            status = result && result.error ? result.error : strings.t("status.sync_failed")
            return
        }
        if (result.mode === "discover") {
            host = result.ip
            connectedHost = result.ip.trim()
            port = (typeof result.port === "number" && result.port >= 1 && result.port <= 65535) ? Math.floor(result.port) : 45455
            syncHostInput()
            saveSettings()
            setStatus("status.found", result.device + " at " + result.ip)
        } else if (result.mode === "connect") {
            host = host.trim()
            connectedHost = host
            hostEditing = false
            syncHostInput()
            saveSettings()
            setStatus("status.connected", host)
        } else if (result.mode === "refresh") {
            applyRefresh(result.notes || [])
        } else if (result.mode === "push") {
            var canonical = (result.notes || []).find(function(item) { return item.id === result.id })
            if (canonical && canonical.deleted) {
                notes = notes.filter(function(item) { return item.id !== result.id })
                selectedIndex = Math.max(0, Math.min(selectedIndex, notes.length - 1))
                noteOpen = false
                syncEditorText()
                setEditMode(false)
                saveNotes()
                setStatus("status.deleted_server")
            } else if (!canonical && notes.some(function(item) { return item.id === result.id && item.delete_requested === true })) {
                notes = notes.filter(function(item) { return item.id !== result.id })
                selectedIndex = Math.max(0, Math.min(selectedIndex, notes.length - 1))
                noteOpen = false
                syncEditorText()
                setEditMode(false)
                saveNotes()
                setStatus("status.delete_before_accept")
            } else {
                saveNotes()
                setStatus("status.push_pending")
            }
        } else {
            var found = (result.notes || []).find(function(item) { return item.id === result.id })
            if (!found && currentNote() && currentNote().delete_requested === true) {
                var missingId = currentNote().id
                notes = notes.filter(function(item) { return item.id !== missingId })
                selectedIndex = Math.max(0, Math.min(selectedIndex, notes.length - 1))
                noteOpen = false
                setEditMode(false)
                syncEditorText()
                saveNotes()
                setStatus("status.delete_before_accept")
            } else if (!found) setStatus("status.no_server_copy")
            else if (found.deleted) {
                notes = notes.filter(function(item) { return item.id !== found.id })
                selectedIndex = Math.max(0, Math.min(selectedIndex, notes.length - 1))
                noteOpen = false
                syncEditorText()
                setEditMode(false)
                saveNotes()
                setStatus("status.deleted_server")
            } else {
                for (var i = 0; i < notes.length; i++) if (notes[i].id === found.id) {
                    if (found.pinned === undefined) found.pinned = notes[i].pinned === true
                    notes[i] = found
                }
                notes = notes.slice()
                syncEditorText()
                saveNotes()
                setStatus("status.pulled")
            }
        }
    }
    function formatTimestamp(ms) {
        var num = Number(ms || 0)
        if (!num) return "unknown"
        return Qt.formatDateTime(new Date(num), "yyyy-MM-dd hh:mm")
    }
    function applyRemoteNote(remote) {
        if (remote.deleted) {
            notes = notes.filter(function(item) { return item.id !== remote.id })
            if (currentNote() && currentNote().id === remote.id) {
                noteOpen = false
                setEditMode(false)
            }
            selectedIndex = Math.max(0, Math.min(selectedIndex, notes.length - 1))
        } else {
            var replaced = false
            for (var i = 0; i < notes.length; i++) if (notes[i].id === remote.id) {
                if (remote.pinned === undefined) remote.pinned = notes[i].pinned === true
                notes[i] = remote
                replaced = true
            }
            if (!replaced) notes = [remote].concat(notes)
        }
        notes = notes.slice()
        syncEditorText()
        saveNotes()
    }
    function applyRefresh(remoteNotes) {
        var byId = {}
        var serverIds = {}
        var openId = root.currentNote() && root.noteOpen ? root.currentNote().id : ""
        for (var i = 0; i < notes.length; i++) byId[notes[i].id] = notes[i]
        for (var i = 0; i < remoteNotes.length; i++) serverIds[remoteNotes[i].id] = true
        var missingRequests = notes.filter(function(note) { return note.delete_requested === true && !serverIds[note.id] })
        if (missingRequests.length) {
            notes = notes.filter(function(note) { return !(note.delete_requested === true && !serverIds[note.id]) })
            if (missingRequests.some(function(note) { return note.id === openId })) {
                noteOpen = false
                setEditMode(false)
                syncEditorText()
            }
            selectedIndex = Math.max(0, Math.min(selectedIndex, notes.length - 1))
            saveNotes()
        }
        var added = 0
        var acceptedDeletes = 0
        var conflicts = []
        var additions = []
        for (var j = 0; j < remoteNotes.length; j++) {
            var remote = remoteNotes[j]
            var local = byId[remote.id]
            if (local && local.delete_requested === true && remote.deleted === true) {
                var wasOpen = root.currentNote() && root.currentNote().id === remote.id
                notes = notes.filter(function(note) { return note.id !== remote.id })
                acceptedDeletes++
                delete byId[remote.id]
                selectedIndex = Math.max(0, Math.min(selectedIndex, notes.length - 1))
                if (wasOpen) {
                    noteOpen = false
                    setEditMode(false)
                    syncEditorText()
                }
                continue
            }
            if (!local) {
                if (!remote.deleted) { additions.push(remote); added++ }
            } else if (Number(local.updated_at || 0) !== Number(remote.updated_at || 0)) {
                conflicts.push({ local: local, remote: remote })
            }
        }
        if (additions.length) {
            notes = additions.concat(notes)
            saveNotes()
        } else if (acceptedDeletes) saveNotes()
        refreshAdded = added
        refreshReplaced = 0
        refreshKept = 0
        pendingConflicts = conflicts
        if (!conflicts.length) {
            statusKey = ""
            status = missingRequests.length ? "Unapproved deletion requests with no server copy were discarded." : (added > 0 ? ("Refreshed: " + added + " added.") : strings.t("status.refreshed"))
        }
    }
    function resolveConflict(replace) {
        if (!pendingConflicts.length) return
        var item = pendingConflicts[0]
        if (replace) {
            applyRemoteNote(item.remote)
            refreshReplaced++
        } else {
            refreshKept++
        }
        pendingConflicts = pendingConflicts.slice(1)
        if (!pendingConflicts.length) {
            statusKey = ""
            status = "Refreshed: " + refreshAdded + " added, " + refreshReplaced + " replaced, " + refreshKept + " kept."
        }
    }
    function close() {
        if (editingNote) saveNotes()
        setEditMode(false)
        hostEditing = false
        noteOpen = false
        popupOpen = false
        colorPickerOpen = false
    }

    IpcHandler {
        target: "io.github.zmata535-dev.monote"
        function open(): void { root.popupOpen = true }
        function close(): void { root.close() }
        function openOtherSide(): void { root.openOtherSide() }
        function toggle(): string {
            if (root.popupOpen) root.close()
            else root.popupOpen = true
            return root.popupOpen ? "open" : "closed"
        }
    }

    QtObject {
        id: popupOwner
        function formatTimestamp(ms) {
        var num = Number(ms || 0)
        if (!num) return "unknown"
        return Qt.formatDateTime(new Date(num), "yyyy-MM-dd hh:mm")
    }
    function applyRemoteNote(remote) {
        if (remote.deleted) {
            notes = notes.filter(function(item) { return item.id !== remote.id })
            if (currentNote() && currentNote().id === remote.id) {
                noteOpen = false
                setEditMode(false)
            }
            selectedIndex = Math.max(0, Math.min(selectedIndex, notes.length - 1))
        } else {
            var replaced = false
            for (var i = 0; i < notes.length; i++) if (notes[i].id === remote.id) {
                if (remote.pinned === undefined) remote.pinned = notes[i].pinned === true
                notes[i] = remote
                replaced = true
            }
            if (!replaced) notes = [remote].concat(notes)
        }
        notes = notes.slice()
        syncEditorText()
        saveNotes()
    }
    function applyRefresh(remoteNotes) {
        var byId = {}
        for (var i = 0; i < notes.length; i++) byId[notes[i].id] = notes[i]
        var added = 0
        var conflicts = []
        var additions = []
        for (var j = 0; j < remoteNotes.length; j++) {
            var remote = remoteNotes[j]
            var local = byId[remote.id]
            if (!local) {
                if (!remote.deleted) { additions.push(remote); added++ }
            } else if (Number(local.updated_at || 0) !== Number(remote.updated_at || 0)) {
                conflicts.push({ local: local, remote: remote })
            }
        }
        if (additions.length) {
            notes = additions.concat(notes)
            saveNotes()
        }
        refreshAdded = added
        refreshReplaced = 0
        refreshKept = 0
        pendingConflicts = conflicts
        if (!conflicts.length) {
            statusKey = ""
            status = added > 0 ? ("Refreshed: " + added + " added.") : strings.t("status.refreshed")
        }
    }
    function resolveConflict(replace) {
        if (!pendingConflicts.length) return
        var item = pendingConflicts[0]
        if (replace) {
            applyRemoteNote(item.remote)
            refreshReplaced++
        } else {
            refreshKept++
        }
        pendingConflicts = pendingConflicts.slice(1)
        if (!pendingConflicts.length) {
            statusKey = ""
            status = "Refreshed: " + refreshAdded + " added, " + refreshReplaced + " replaced, " + refreshKept + " kept."
        }
    }
    function close() { root.close() }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        enabled: root.popupOpen
        onActivated: root.close()
    }

    FileView {
        id: notesFile
        path: root.storagePath
        watchChanges: false
        printErrors: false
    }
    FileView {
        id: settingsFile
        path: root.settingsPath
        watchChanges: false
        printErrors: false
        onLoadFailed: {}
    }
    Timer {
        id: notesSaveTimer
        interval: 250
        repeat: false
        onTriggered: root.saveNotes()
    }
    Process {
        id: initProcess
        command: ["python3", root.helperPath, "init"]
        running: false
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var result = root.safeParse(text, null)
                if (!result || !result.ok) {
                    root.statusKey = ""
                    root.status = result && result.error ? result.error : strings.t("status.data_failed")
                    return
                }
                root.notes = Array.isArray(result.notes) ? result.notes.filter(function(note) { return note && !note.deleted }) : []
                root.host = result.settings && typeof result.settings.ip === "string" ? result.settings.ip : ""
                root.connectedHost = root.host.trim()
                root.port = result.settings && typeof result.settings.port === "number" && result.settings.port >= 1 && result.settings.port <= 65535 ? Math.floor(result.settings.port) : 45455
                root.syncHostInput()
                if (root.notes.length) root.selectedIndex = 0
                root.syncEditorText()
            }
        }
    }
    Process {
        id: syncProcess
        running: false
        stdinEnabled: false
        property string payload: ""
        onStarted: {
            if (stdinEnabled) write(payload)
            payload = ""
            stdinEnabled = false
        }
        stdout: StdioCollector {
            id: syncOutput
            waitForEnd: true
        }
        onExited: function(exitCode) { root.onSyncResult(String(syncOutput.text || ""), exitCode) }
    }
    Process {
        id: updateProcess
        running: false
        stdout: StdioCollector { id: updateOutput; waitForEnd: true }
        onExited: function(exitCode) { root.onUpdateResult(String(updateOutput.text || ""), exitCode) }
    }

    WidgetButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: "󰺿"
        tooltipText: "Monote"
        active: root.popupOpen
        onPressed: function(mouseButton) {
            if (mouseButton === Qt.LeftButton) root.popupOpen = !root.popupOpen
        }
    }

    // Match Qnowledge's floating PanelWindow layout and slide animations.
    PanelWindow {
        id: panelWindow

        screen: root.QsWindow.window && root.QsWindow.window.screen
            ? root.QsWindow.window.screen
            : Quickshell.screens[0]
        visible: root.popupOpen
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "io.github.zmata535-dev.monote"
        WlrLayershell.keyboardFocus: visible && ((root.noteOpen && ((root.editingNote && !root.inputYielded) || editor.contextMenuOpen)) || (!root.noteOpen && root.hostEditing))
            ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        mask: Region { Region { item: card } }

        property real cardX: -500
        property real openTargetX: 12
        property bool openingScheduled: false

        onVisibleChanged: {
            if (visible) {
                moveToOpenSide.stop()
                openingScheduled = true
                Qt.callLater(function() {
                    panelWindow.openingScheduled = false
                    if (!panelWindow.visible || card.width <= 0 || panelWindow.width <= 0) return
                    root.openPanelWithSlide()
                })
            } else {
                slideIn.stop()
                moveToOpenSide.stop()
            }
        }

        onWidthChanged: {
            if (visible && !openingScheduled && !slideIn.running && !moveToOpenSide.running) {
                openTargetX = root.panelTargetX()
                cardX = openTargetX
            }
        }

        Rectangle {
            id: card
            width: Math.max(0, Math.min(480, panelWindow.width - 24) * 0.63)
            height: Math.min(content.implicitHeight + 24, panelWindow.height - 48)
            x: Math.min(panelWindow.cardX, Math.max(12, panelWindow.width - width - 12))
            y: (parent.height - height) / 2
            radius: 14
            color: Commons.Color.menu.background
            border.color: Commons.Color.menu.border
            border.width: 1

            Column {
                id: content
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 12
                spacing: root.noteOpen ? Style.space(4) : Style.space(10)

            ColumnLayout {
                width: parent.width
                spacing: Style.space(4)
                Layout.topMargin: Style.space(2)
                visible: !root.noteOpen
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        visible: !root.noteOpen
                        text: "󰺿"
                        color: Commons.Color.accent
                        font.family: Style.font.family
                        font.pixelSize: Style.font.title
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        visible: !root.noteOpen
                        textFormat: Text.PlainText
                        text: strings.t("title")
                        color: Commons.Color.popups.text
                        font.family: Style.font.family
                        font.pixelSize: Style.font.subtitle
                        font.bold: true
                        Layout.fillWidth: true
                    }
                    NoteButton {
                        visible: !root.noteOpen
                        text: "↹"
                        fontSize: Style.font.title
                        Layout.preferredWidth: Style.space(26)
                        Layout.preferredHeight: Style.space(25)
                        ToolTip.text: strings.t("switch_side")
                        onClicked: root.openOtherSide()
                    }
                    NoteButton {
                        visible: !root.noteOpen
                        text: "󰋽"
                        fontSize: Style.font.title
                        Layout.preferredWidth: Style.space(26)
                        Layout.preferredHeight: Style.space(25)
                        ToolTip.text: strings.t("about")
                        onClicked: root.aboutOpen = !root.aboutOpen
                    }
                    NoteButton {
                        visible: !root.noteOpen
                        Layout.preferredWidth: Style.space(26)
                        Layout.preferredHeight: Style.space(25)
                        fontSize: 12
                        text: "×"
                        ToolTip.text: strings.t("close")
                        onClicked: root.close()
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        visible: !root.noteOpen
                        textFormat: Text.PlainText
                        text: "Server :"
                        color: Commons.Color.popups.text
                        font.family: Style.font.family
                        font.pixelSize: Style.font.body
                        Layout.alignment: Qt.AlignVCenter
                    }
                TextField {
                    id: hostInput
                    visible: !root.noteOpen
                    Layout.fillWidth: true
                    Layout.minimumWidth: Style.space(80)
                    Layout.preferredWidth: Style.space(100)
                    topPadding: 2
                    bottomPadding: 0
                    placeholderText: strings.t("server.short_placeholder")
                    text: root.host
                    onTextEdited: root.host = text
                    onEditingFinished: { root.hostEditing = false; root.saveSettings() }
                    TapHandler {
                        onPressedChanged: if (pressed) {
                            root.hostEditing = true
                            Qt.callLater(function() { hostInput.forceActiveFocus() })
                        }

                    }
                }
                NoteButton {
                    visible: !root.noteOpen
                    Layout.preferredWidth: Style.space(26)
                    Layout.preferredHeight: Style.space(25)
                    fontSize: Style.font.title * 1.6
                    text: "⌕"
                    ToolTip.text: strings.t("discover")
                    enabled: !root.busy
                    onClicked: root.invokeSync("discover")
                }
                NoteButton {
                    visible: !root.noteOpen
                    Layout.preferredWidth: Style.space(26)
                    Layout.preferredHeight: Style.space(25)
                    fontSize: Style.font.title * 1.15
                    text: "󰑐"
                    ToolTip.text: strings.t("refresh")
                    enabled: !root.busy && root.host.trim().length > 0
                    onClicked: root.invokeSync("refresh")
                }
                NoteButton {
                    Layout.preferredWidth: Style.space(26)
                    Layout.preferredHeight: Style.space(25)
                    fontSize: 15
                    text: "+"
                    visible: !root.noteOpen
                    ToolTip.text: strings.t("add_note")
                    onClicked: root.addNote()
                }
                }
            }

            Rectangle {
                width: parent.width
                visible: root.aboutOpen && !root.noteOpen
                radius: Style.spacing.labelGap
                color: Commons.Color.menu.selectedBackground
                border.width: 1
                border.color: Commons.Color.accent
                height: aboutColumn.implicitHeight + Style.space(16)
                Column {
                    id: aboutColumn
                    anchors.fill: parent
                    anchors.margins: Style.space(8)
                    spacing: Style.space(6)
                    Text {
                        textFormat: Text.PlainText
                        text: strings.t("about.version").replace("%1", "1.1.1")
                        color: Commons.Color.popups.text
                        font.family: Style.font.family
                        font.pixelSize: Style.font.body
                    }
                    RowLayout {
                        width: parent.width
                        NoteButton {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.space(28)
                            fontSize: Style.font.caption
                            text: strings.t("check_updates")
                            enabled: !updateProcess.running
                            onClicked: root.checkForUpdates()
                        }
                        NoteButton {
                            visible: root.updateAvailable
                            Layout.preferredHeight: Style.space(28)
                            fontSize: Style.font.caption
                            text: strings.t("open_release")
                            onClicked: Quickshell.execDetached(["xdg-open", "https://github.com/zmata535-dev/Monote/releases/latest"])
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                visible: !root.noteOpen && root.pendingConflicts.length > 0
                radius: Style.spacing.labelGap
                color: Commons.Color.menu.selectedBackground
                border.width: 1
                border.color: Commons.Color.accent
                height: conflictCol.implicitHeight + Style.space(16)
                Column {
                    id: conflictCol
                    anchors.fill: parent
                    anchors.margins: Style.space(8)
                    spacing: Style.space(6)
                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: Commons.Color.popups.text
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                        text: {
                            if (!root.pendingConflicts.length) return ""
                            var c = root.pendingConflicts[0]
                            var title = String(c.local.text || "").split("\n")[0] || strings.t("new_note")
                            var serverState = c.remote.deleted ? "Deleted on server" : root.formatTimestamp(c.remote.updated_at)
                            return "Replace \"" + title + "\"? (" + root.pendingConflicts.length + " left)\nLocal: " + root.formatTimestamp(c.local.updated_at) + " | Server: " + serverState
                        }
                    }
                    RowLayout {
                        width: parent.width
                        spacing: Style.space(6)
                        NoteButton {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.space(26)
                            fontSize: Style.font.caption
                            text: strings.t("replace")
                            onClicked: root.resolveConflict(true)
                        }
                        NoteButton {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.space(26)
                            fontSize: Style.font.caption
                            text: strings.t("keep_local")
                            onClicked: root.resolveConflict(false)
                        }
                    }
                }
            }

            Item {
                id: notesListFrame
                width: parent.width
                height: Math.min(Math.max(notesList.contentHeight, Style.space(2)), Style.space(650))
                visible: !root.noteOpen && root.visibleNotes().length > 0
                clip: true
                ListView {
                    id: notesList
                    anchors.fill: parent
                    clip: true
                    model: root.visibleNotes()
                    spacing: Style.space(4)
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: notesList.width
                        height: Style.space(91)
                        radius: Style.spacing.labelGap
                        color: modelData.color || root.palette[1]
                        border.width: root.currentNote() && root.currentNote().id === modelData.id ? 2 : 0
                        border.color: Commons.Color.accent
                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: Style.space(12)
                            anchors.rightMargin: Style.space(10)
                            anchors.topMargin: Style.space(10)
                            anchors.bottomMargin: Style.space(9)
                            spacing: Style.space(3)
                            RowLayout {
                                width: parent.width
                                spacing: Style.space(5)
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: (modelData.delete_requested === true ? "❌ " : "") + (String(modelData.text || "").split("\n")[0] || strings.t("new_note"))
                                    color: root.invertedColor(modelData.color || root.palette[1])
                                    font.family: Style.font.family
                                    font.pixelSize: Style.font.body
                                    font.bold: true
                                }
                                Text {
                                    visible: modelData.pinned === true
                                    text: "󰐃"
                                    color: Commons.Color.accent
                                    font.family: Style.font.family
                                    font.pixelSize: Style.font.title * 1.3
                                    style: Text.Outline
                                    styleColor: Commons.Color.menu.background
                                    ToolTip.text: strings.t("pinned")
                                }
                            }
                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                text: modelData.delete_requested === true ? strings.t("status.delete_request_ready") : (String(modelData.text || "").split("\n").slice(1).join("\n").trim() || strings.t("open_note_hint"))
                                color: Util.alpha(root.invertedColor(modelData.color || root.palette[1]), 0.8)
                                font.family: Style.font.family
                                font.pixelSize: Style.font.caption
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openNoteAt(modelData.id)
                        }
                    }
                }
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: Style.space(20)
                    z: 2
                    visible: notesList.contentHeight > notesList.height + 1 && notesList.contentY > 1
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Commons.Color.popups.background }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: Style.space(20)
                    z: 2
                    visible: notesList.contentHeight > notesList.height + 1 && notesList.contentY + notesList.height < notesList.contentHeight - 1
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 1.0; color: Commons.Color.popups.background }
                    }
                }
            }

            Text {
                width: parent.width
                visible: !root.noteOpen && root.visibleNotes().length === 0
                textFormat: Text.PlainText
                text: strings.t("empty_notes")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                wrapMode: Text.Wrap
            }

            RowLayout {
                width: parent.width
                visible: root.noteOpen
                Layout.topMargin: Style.space(2)
                spacing: Style.space(1)
                NoteButton {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Style.space(24)
                    Layout.preferredHeight: root.toolbarButtonHeight
                    fontSize: root.toolbarGlyphSize
                    text: "󰁍"
                    ToolTip.text: strings.t("back")
                    onClicked: root.backToNotes()
                }
                NoteButton {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Style.space(24)
                    Layout.preferredHeight: root.toolbarButtonHeight
                    fontSize: root.toolbarGlyphSize
                    text: root.editingNote ? "󰄬" : "󰏫"
                    ToolTip.text: root.editingNote ? strings.t("save") : strings.t("edit")
                    enabled: !!root.currentNote() && root.currentNote().delete_requested !== true
                    onClicked: {
                        if (root.editingNote) root.saveEdit()
                        else {
                            var note = root.currentNote()
                            root.editOriginal = note ? String(note.text || "") : ""
                            root.editOriginalUpdatedAt = note ? Number(note.updated_at || 0) : 0
                            root.editOriginalUpdatedBy = note ? String(note.updated_by || "") : ""
                            root.setEditMode(true)
                        }
                    }
                }
                NoteButton {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Style.space(24)
                    Layout.preferredHeight: root.toolbarButtonHeight
                    fontSize: root.toolbarGlyphSize
                    text: "󰜺"
                    ToolTip.text: strings.t("cancel")
                    visible: root.editingNote
                    onClicked: {
                        var note = root.currentNote()
                        if (note) {
                            note.text = root.editOriginal
                            if (root.editOriginalUpdatedAt > 0) note.updated_at = root.editOriginalUpdatedAt
                            if (root.editOriginalUpdatedBy.length) note.updated_by = root.editOriginalUpdatedBy
                            root.notes = root.notes.slice()
                        }
                        root.setEditMode(false)
                        root.syncEditorText()
                        root.saveNotes()
                    }
                }
                NoteButton {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Style.space(24)
                    Layout.preferredHeight: root.toolbarButtonHeight
                    fontSize: root.toolbarGlyphSize
                    text: "󰆏"
                    ToolTip.text: strings.t("copy")
                    visible: !root.editingNote
                    enabled: !!root.currentNote()
                    onClicked: root.copyCurrentNote()
                }
                NoteButton { Layout.fillWidth: true; Layout.minimumWidth: Style.space(24); Layout.preferredHeight: root.toolbarButtonHeight; fontSize: root.toolbarGlyphSize; text: "󰕒"; ToolTip.text: strings.t("push"); enabled: !root.busy && !!root.currentNote(); onClicked: root.invokeSync("push") }
                NoteButton { Layout.fillWidth: true; Layout.minimumWidth: Style.space(24); Layout.preferredHeight: root.toolbarButtonHeight; fontSize: root.toolbarGlyphSize; text: "󰇚"; ToolTip.text: strings.t("pull"); enabled: !root.busy && !!root.currentNote(); onClicked: root.invokeSync("pull") }
                NoteButton {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Style.space(24)
                    Layout.preferredHeight: root.toolbarButtonHeight
                    fontSize: root.toolbarGlyphSize
                    text: "󰃀"
                    ToolTip.text: strings.t("mark_line")
                    enabled: !!root.currentNote() && root.currentNote().delete_requested !== true
                    onClicked: {
                        var note = root.currentNote()
                        note.marker_line = editor.getText(0, editor.cursorPosition).split("\n").length - 1
                        note.updated_at = Date.now()
                        note.updated_by = "quickshell"
                        root.notes = root.notes.slice()
                        root.saveNotes()
                        root.setStatus("status.marker_set", note.marker_line + 1)
                    }
                }
                NoteButton {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Style.space(24)
                    Layout.preferredHeight: root.toolbarButtonHeight
                    fontSize: root.toolbarGlyphSize
                    text: "↧"
                    ToolTip.text: strings.t("goto_mark")
                    visible: !!root.currentNote() && root.currentNote().marker_line !== undefined && root.currentNote().marker_line !== null
                    onClicked: {
                        var line = Number(root.currentNote().marker_line)
                        var start = 0
                        for (var i = 0; i < line; i++) {
                            var newline = editor.text.indexOf("\n", start)
                            if (newline < 0) { start = editor.text.length; break }
                            start = newline + 1
                        }
                        editor.forceActiveFocus()
                        editor.cursorPosition = Math.max(0, Math.min(start, editor.text.length))
                        Qt.callLater(function() { editorFlickable.ensureVisible(editor.cursorRectangle) })
                    }
                }
                NoteButton { Layout.fillWidth: true; Layout.minimumWidth: Style.space(24); Layout.preferredHeight: root.toolbarButtonHeight; fontSize: root.toolbarGlyphSize; text: "\u{F03D8}"; ToolTip.text: strings.t("color"); enabled: !!root.currentNote() && root.currentNote().delete_requested !== true; onClicked: root.colorPickerOpen = !root.colorPickerOpen }
                NoteButton { Layout.fillWidth: true; Layout.minimumWidth: Style.space(24); Layout.preferredHeight: root.toolbarButtonHeight; fontSize: root.toolbarGlyphSize; text: root.currentNote() && root.currentNote().pinned === true ? "󰐄" : "󰐃"; selected: !!root.currentNote() && root.currentNote().pinned === true; ToolTip.text: root.currentNote() && root.currentNote().pinned === true ? strings.t("unpin") : strings.t("pin"); enabled: !!root.currentNote() && root.currentNote().delete_requested !== true; onClicked: root.toggleCurrentPin() }
                NoteButton { Layout.fillWidth: true; Layout.minimumWidth: Style.space(24); Layout.preferredHeight: root.toolbarButtonHeight; fontSize: root.toolbarGlyphSize; text: "󰆴"; ToolTip.text: strings.t("delete"); enabled: !root.busy && !!root.currentNote() && root.currentNote().delete_requested !== true; onClicked: { root.deleteCurrent(); root.invokeSync("push") } }
                NoteButton {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Style.space(24)
                    Layout.preferredHeight: root.toolbarButtonHeight
                    fontSize: root.toolbarGlyphSize
                    text: "󰅙"
                    ToolTip.text: strings.t("close")
                    onClicked: root.close()
                }
            }


            Rectangle {
                width: parent.width
                visible: root.noteOpen && root.colorPickerOpen
                radius: Style.spacing.labelGap
                color: Commons.Color.popups.background
                border.width: 1
                border.color: Commons.Color.popups.border
                height: colorPickerColumn.implicitHeight + Style.space(16)
                Column {
                    id: colorPickerColumn
                    anchors.fill: parent
                    anchors.margins: Style.space(1)
                    spacing: Style.space(1)
                    Text {
                        text: strings.t("color_presets")
                        color: Commons.Color.popups.text
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                        font.bold: true
                    }
                    Flow {
                        width: parent.width
                        spacing: Style.space(6)
                        Repeater {
                            model: root.palette
                            delegate: Rectangle {
                                required property string modelData
                                required property int index
                                width: Style.space(26)
                                height: Style.space(26)
                                radius: Style.spacing.labelGap
                                color: modelData
                                border.width: root.currentNote() && root.currentNote().color === modelData ? 3 : 1
                                border.color: root.currentNote() && root.currentNote().color === modelData ? Commons.Color.accent : Commons.Color.popups.border
                                ToolTip.text: root.paletteNames[index]
                                Accessible.name: root.paletteNames[index]
                                MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setCurrentColor(modelData) }
                            }
                        }
                    }
                }
            }


            Item {
                id: editorFrame
                width: parent.width
            height: Math.min(Style.space(900), Math.max(Style.space(220), panelWindow.height - Style.space(230)))
                visible: root.noteOpen && !!root.currentNote()
                clip: true
                readonly property bool textOverflows: editor.contentHeight > editorFlickable.height + 1
                Rectangle {
                    anchors.fill: parent
                    radius: Style.spacing.labelGap
                    color: root.currentNoteColor
                }
                Flickable {
                    id: editorFlickable
                    anchors.fill: parent
                    anchors.margins: Style.space(3)
                    clip: true
                    contentWidth: editor.width
                    contentHeight: editor.height
                    flickableDirection: Flickable.VerticalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        background: Rectangle { color: root.currentNoteColor }
                        contentItem: Rectangle {
                            implicitWidth: Style.space(5)
                            radius: width / 2
                            color: Qt.tint(root.currentNoteColor, Util.alpha(Commons.Color.menu.text, 0.35))
                            opacity: 0.9
                        }
                    }
                    function ensureVisible(rect) {
                        if (contentY >= rect.y) contentY = rect.y
                        else if (contentY + height <= rect.y + rect.height)
                            contentY = rect.y + rect.height - height
                    }
                    TextArea.flickable: TextArea {
                        id: editor
                        readonly property bool contextMenuOpen: editorContextMenu.visible
                        readOnly: !root.editingNote
                        wrapMode: TextEdit.Wrap
                        placeholderText: strings.t("editor.placeholder")
                        text: root.currentNote() ? String(root.currentNote().text || "") : ""
                        width: editorFlickable.width
                        height: Math.max(editorFlickable.height, contentHeight)
                        color: root.currentNoteTextColor
                        font.family: Style.font.family
                        font.pixelSize: Style.font.body
                        leftPadding: root.currentNoteHasMarker ? Style.space(30) : Style.space(12)
                        rightPadding: Style.space(12)
                        topPadding: Style.space(10)
                        bottomPadding: Style.space(1)
                        background: null
                        onCursorRectangleChanged: editorFlickable.ensureVisible(cursorRectangle)
                        onTextChanged: if (root.editingNote) root.updateCurrentText(text)
                        ContextMenu.menu: Menu {
                            id: editorContextMenu
                            MenuItem {
                                text: "Cut"
                                enabled: !editor.readOnly && editor.selectedText.length > 0
                                onTriggered: { editor.forceActiveFocus(); editor.cut() }
                            }
                            MenuItem {
                                text: "Copy"
                                enabled: editor.selectedText.length > 0
                                onTriggered: { editor.forceActiveFocus(); editor.copy() }
                            }
                            MenuItem {
                                text: "Paste"
                                enabled: !editor.readOnly
                                onTriggered: { editor.forceActiveFocus(); editor.paste() }
                            }
                            MenuItem {
                                text: "Select All"
                                enabled: editor.length > 0
                                onTriggered: { editor.forceActiveFocus(); editor.selectAll() }
                            }
                        }
                    }
                }
                NoteButton {
                    z: 5
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: Style.space(3)
                    anchors.bottomMargin: Style.space(8)
                    width: Style.space(28)
                    height: Style.space(28)
                    fontSize: Style.font.body
                    text: "↓"
                    visible: editorFrame.textOverflows && editorFlickable.contentY + editorFlickable.height < editor.contentHeight - 1
                    ToolTip.text: strings.t("scroll_down")
                    onClicked: editorFlickable.contentY = Math.min(editor.contentHeight - editorFlickable.height, editorFlickable.contentY + Math.max(Style.space(80), editorFlickable.height * 0.75))
                }
                NoteButton {
                    z: 5
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.leftMargin: Style.space(3)
                    anchors.topMargin: Style.space(8)
                    width: Style.space(28)
                    height: Style.space(28)
                    fontSize: Style.font.body
                    text: "↑"
                    visible: editorFrame.textOverflows && editorFlickable.contentY > 1
                    ToolTip.text: strings.t("scroll_up")
                    onClicked: editorFlickable.contentY = Math.max(0, editorFlickable.contentY - Math.max(Style.space(80), editorFlickable.height * 0.75))
                }
                Text {
                    id: markerArrow
                    visible: root.currentNoteHasMarker
                    text: "⚑"
                    width: Style.space(24)
                    height: Style.space(24)
                    x: Style.space(3)
                    y: editorFlickable.y + editor.positionToRectangle(root.markerPosition()).y - editorFlickable.contentY
                        + (editor.positionToRectangle(root.markerPosition()).height - height) / 2
                    z: 4
                    color: "#35D07F"
                    font.family: Style.font.family
                    font.pixelSize: Style.font.title
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }



            Rectangle {
                width: parent.width
                visible: root.noteOpen ? !!(root.currentNote() && root.currentNote().sync_status_key) : (root.status.length > 0 || root.statusKey.length > 0)
                radius: Style.spacing.labelGap
                color: Commons.Color.menu.selectedBackground
                height: statusText.implicitHeight + Style.space(12)
                border.width: 1
                border.color: Commons.Color.popups.border
                Text {
                    id: statusText
                    anchors.fill: parent
                    anchors.margins: Style.space(6)
                    textFormat: Text.PlainText
                    text: root.noteOpen && root.currentNote() && root.currentNote().sync_status_key
                          ? (root.currentNote().sync_status_arg ? strings.t(root.currentNote().sync_status_key).arg(root.currentNote().sync_status_arg) : strings.t(root.currentNote().sync_status_key))
                          : (root.statusKey ? (root.statusArg.length ? strings.t(root.statusKey).arg(root.statusArg) : strings.t(root.statusKey)) : root.status)
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.Wrap
                }
            }
            HoverHandler {
                onHoveredChanged: {
                    if (root.editingNote) root.inputYielded = !hovered
                    if (!hovered) root.hostEditing = false
                }
            }
        }
        }
    }

    // Match Qnowledge's slide-in and slide-across animations.
    NumberAnimation {
        id: slideIn
        target: panelWindow
        property: "cardX"
        to: panelWindow.openTargetX
        duration: 300
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: moveToOpenSide
        target: panelWindow
        property: "cardX"
        to: panelWindow.openTargetX
        duration: 300
        easing.type: Easing.OutCubic
    }

    Component.onCompleted: initProcess.running = true
}
