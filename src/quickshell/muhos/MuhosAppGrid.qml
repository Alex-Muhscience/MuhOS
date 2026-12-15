// SPDX-License-Identifier: AGPL-3.0-or-later
// App grid, like the Apps view (Launchpad) on macOS: every installed app as a
// large icon over the blurred desktop, in pages (swipe, scroll or the dots),
// with a search field. Type to filter, arrows and Enter to open, Escape to
// clear the search and then close. Press and hold an icon to move it, as in
// Launchpad: drop it where it should go (hover at a page's edge to turn the
// page); the order is kept in settings (appGrid.order) and new apps go last.
// Drop one app on another (or on a folder) to make a folder; click a folder
// to open it, drag an app out to take it back. Folders live in
// settings (appGrid.folders); order entries are app ids or {f: folderId}.
// Opened from the "Apps" entry in the dock or `muhos ipc call muhos appGrid`.
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

PanelWindow {
    id: win

    readonly property bool shown: MuhosCommands.appGridOpen
    property string query: ""

    function close() { MuhosCommands.appGridOpen = false; }
    function t(key, fallback) {
        const k = "muhos.apps." + key;
        const v = I18n.t(k);
        return (v && v !== k) ? v : fallback;
    }
    function iconFor(e) { return MuhosState.appIcon(e); }
    function launch(e) {
        if (!e) return;
        MuhosState.launchEntry(e);
        Quickshell.execDetached(["python3", Caching.qsDir + "/launcher/app_rank.py", "--log-launch", "--name", e.name]);
        close();
    }
    // Enter or a click: apps launch, folders open.
    function activate(item) {
        if (!item) return;
        if (item.kind === "folder") { openFolderId = item.id; return; }
        launch(item.entry);
    }

    // The order the user arranged: app desktop ids and {f: folderId} entries.
    readonly property var savedOrder: (Config.getSetting("appGrid", {}) || {}).order || []
    readonly property var savedFolders: (Config.getSetting("appGrid", {}) || {}).folders || {}

    readonly property var allApps: {
        const all = (DesktopEntries.applications && DesktopEntries.applications.values) || [];
        const order = savedOrder;
        // Sort key: an app's own position in order, or just after the folder
        // that holds it (members keep their order inside the folder).
        const pos = {};
        order.forEach((ent, i) => {
            if (typeof ent === "string") pos[ent] = i;
            else if (ent && ent.f) {
                const members = savedFolders[ent.f] || [];
                members.forEach((id, j) => { pos[id] = i + (j + 1) / (members.length + 1); });
            }
        });
        const key = id => (pos[id] !== undefined ? pos[id] : 1e9);
        // Not itself, as on macOS.
        return all.filter(e => !e.noDisplay && e.name && e.id !== "muhos-apps")
                  .sort((a, b) => {
                      const ka = key(a.id), kb = key(b.id);
                      if (ka !== kb) return ka - kb;
                      if (ka !== 1e9) return a.id < b.id ? -1 : 1;
                      return a.name.localeCompare(b.name);
                  });
    }

    function appById(id) {
        for (const e of allApps) if (e.id === id) return e;
        return null;
    }
    // Folder member entries, in their stored order.
    function folderApps(fid) {
        return ((savedFolders[fid]) || []).map(id => appById(id)).filter(e => !!e);
    }
    property string openFolderId: ""

    // What the grid shows: {kind:"app", entry} or {kind:"folder", id, apps}.
    // A search ignores folders and lists matching apps flat, like macOS.
    readonly property var gridItems: {
        const q = query.trim().toLowerCase();
        if (q) {
            return allApps.filter(e => [e.name, e.genericName, (e.keywords || []).join(" ")]
                                       .join(" ").toLowerCase().indexOf(q) !== -1)
                          .map(e => ({ kind: "app", entry: e }));
        }
        const byId = {};
        for (const e of allApps) byId[e.id] = e;
        const items = [], placed = {};
        for (const ent of savedOrder) {
            if (typeof ent === "string") {
                if (byId[ent] && !placed[ent]) { items.push({ kind: "app", entry: byId[ent] }); placed[ent] = true; }
            } else if (ent && ent.f) {
                const members = folderApps(ent.f);
                if (members.length) {
                    items.push({ kind: "folder", id: ent.f, apps: members });
                    for (const m of members) placed[m.id] = true;
                }
            }
        }
        for (const e of allApps) if (!placed[e.id]) items.push({ kind: "app", entry: e });
        return items;
    }

    function toOrderEntry(it) { return it.kind === "app" ? it.entry.id : { f: it.id }; }
    // Save order entries and the folder map; folders no longer referenced (or
    // emptied) are dropped, which also cleans up after removed apps.
    function persist(entries, foldersMap) {
        const used = {};
        for (const e of entries) if (e && e.f) used[e.f] = true;
        const folders = {};
        for (const fid in foldersMap) if (used[fid] && foldersMap[fid].length) folders[fid] = foldersMap[fid];
        Config.setSetting("appGrid", Object.assign({}, Config.getSetting("appGrid", {}) || {}, { order: entries, folders: folders }));
    }
    function saveOrder(seq) { persist(seq.map(toOrderEntry), savedFolders); }

    // Moving an icon. The pages keep their contents while dragging (rebuilding
    // them would destroy the icon being dragged); a slot is highlighted where
    // the icon will land, and hovering another app's icon marks it as a
    // folder target. The order is saved on release.
    property bool dragging: false
    property int dragFrom: -1
    property int dragTo: -1
    property var dragItem: null
    property point dragPos: Qt.point(0, 0)
    property int edgeTurn: 0
    // Grid index of the app or folder under the pointer while dragging an app
    // (-1: over a gap, so this is a reorder, not a folder drop).
    property int dropTargetIndex: -1
    function startDrag(item, index, x, y) {
        if (query) return false;
        dragItem = item;
        dragFrom = index;
        dragTo = index;
        dropTargetIndex = -1;
        dragging = true;
        updateDrag(x, y);
        return true;
    }
    // Top-left of the cell for grid slot s, in pages coordinates.
    function slotPos(s) {
        const lp = s % area.perPage;
        return Qt.point(
            (pages.width - area.columns * area.cellW) / 2 + (lp % area.columns) * area.cellW
                + (Math.floor(s / area.perPage) - pages.currentIndex) * pages.width,
            Math.floor(lp / area.columns) * area.cellH);
    }
    function updateDrag(x, y) {
        dragPos = Qt.point(x, y);
        const p = pages.mapFromItem(null, x, y);
        const edge = area.cellW * 0.4;
        edgeTurn = p.x < edge ? -1 : p.x > pages.width - edge ? 1 : 0;
        const gridX = (pages.width - area.columns * area.cellW) / 2;
        const col = Math.max(0, Math.min(area.columns - 1, Math.floor((p.x - gridX) / area.cellW)));
        const row = Math.max(0, Math.min(area.rows - 1, Math.floor(p.y / area.cellH)));
        dragTo = Math.max(0, Math.min(gridItems.length - 1, pages.currentIndex * area.perPage + row * area.columns + col));
        // Only an app can be dropped on something to make or join a folder.
        dropTargetIndex = -1;
        if (!dragItem || dragItem.kind !== "app") return;
        const n = gridItems.length;
        for (let g = 0; g < n; g++) {
            if (g === dragFrom) continue;
            const lp = g % area.perPage;
            const cx = gridX + (lp % area.columns) * area.cellW
                     + (Math.floor(g / area.perPage) - pages.currentIndex) * pages.width + area.cellW / 2;
            const cy = Math.floor(lp / area.columns) * area.cellH + area.cellH * 0.45;
            if (Math.abs(p.x - cx) <= area.cellW * 0.36 && Math.abs(p.y - cy) <= area.cellH * 0.4) {
                dropTargetIndex = g;
                break;
            }
        }
    }
    function finishDrag() {
        if (!dragging) return;
        const items = gridItems;
        const dragged = dragFrom >= 0 && dragFrom < items.length ? items[dragFrom] : null;
        const target = dropTargetIndex >= 0 && dropTargetIndex < items.length ? items[dropTargetIndex] : null;
        const from = dragFrom, to = dragTo, targetIdx = dropTargetIndex;
        dragging = false;
        edgeTurn = 0;
        dropTargetIndex = -1;
        if (!dragged) return;
        if (dragged.kind === "app" && target && target !== dragged) {
            if (target.kind === "folder") {
                const folders = JSON.parse(JSON.stringify(savedFolders));
                folders[target.id] = (folders[target.id] || []).concat([dragged.entry.id]);
                const seq = items.filter((it, i) => i !== from);
                persist(seq.map(toOrderEntry), folders);
                return;
            }
            if (target.kind === "app") {
                const folders = JSON.parse(JSON.stringify(savedFolders));
                const fid = "f" + Date.now().toString(36);
                folders[fid] = [dragged.entry.id, target.entry.id];
                const seq = [];
                items.forEach((it, i) => {
                    if (i === from) return;
                    seq.push(i === targetIdx ? { kind: "folder", id: fid, apps: null } : it);
                });
                persist(seq.map(toOrderEntry), folders);
                return;
            }
        }
        if (from === to) return;
        const seq = items.slice();
        const moved = seq.splice(from, 1);
        seq.splice(Math.min(to, seq.length), 0, moved[0]);
        saveOrder(seq);
    }
    function cancelDrag() { dragging = false; edgeTurn = 0; dropTargetIndex = -1; }
    Timer {
        // Hovering at a page's edge while dragging turns the page.
        running: win.dragging && win.edgeTurn !== 0
        interval: 650
        repeat: true
        onTriggered: { win.goToPage(pages.currentIndex + win.edgeTurn); win.updateDrag(win.dragPos.x, win.dragPos.y); }
    }

    // The open folder's view: drag an app out onto the dimmed grid to take it
    // back (a folder with one app left dissolves into it).
    property bool folderDragging: false
    property var folderDragEntry: null
    property point folderDragPos: Qt.point(0, 0)
    function startFolderDrag(entry, x, y) {
        folderDragEntry = entry;
        folderDragging = true;
        folderDragPos = Qt.point(x, y);
    }
    function folderDragMove(x, y) { folderDragPos = Qt.point(x, y); }
    function folderDragRelease(x, y) {
        folderDragging = false;
        const entry = folderDragEntry;
        folderDragEntry = null;
        if (!entry) return;
        const p = folderPanel.mapFromItem(null, x, y);
        if (p.x < 0 || p.y < 0 || p.x > folderPanel.width || p.y > folderPanel.height) removeFromFolder(entry.id);
    }
    function removeFromFolder(appId) {
        const fid = openFolderId;
        if (!fid) return;
        const folders = JSON.parse(JSON.stringify(savedFolders));
        const list = (folders[fid] || []).filter(id => id !== appId);
        const seq = gridItems.slice();
        if (list.length <= 1) {
            // One app left: the folder becomes that app, in place.
            const rest = list.length === 1 ? appById(list[0]) : null;
            const next = [];
            for (const it of seq) {
                if (it.kind === "folder" && it.id === fid) { if (rest) next.push({ kind: "app", entry: rest }); }
                else next.push(it);
            }
            delete folders[fid];
            persist(next.map(toOrderEntry), folders);
            openFolderId = "";
        } else {
            folders[fid] = list;
            persist(seq.map(toOrderEntry), folders);
        }
    }

    // Keyboard selection (shown while searching) and the page it is on.
    property int selected: 0
    function goToPage(n) { pages.currentIndex = Math.max(0, Math.min(area.pageCount - 1, n)); }
    function select(i) {
        if (gridItems.length === 0) return;
        selected = Math.max(0, Math.min(gridItems.length - 1, i));
        goToPage(Math.floor(selected / area.perPage));
    }

    // An app opened from the dock while the grid is open: get out of its way.
    // (The grid holds keyboard focus, so the new window does not become the
    // active one until the grid closes; watch for new windows instead.)
    property int windowCount: ToplevelManager.toplevels.values.length
    property int _lastCount: 0
    onWindowCountChanged: {
        const opened = windowCount > _lastCount;
        _lastCount = windowCount;
        if (!shown || !opened) return;
        close();
        const all = ToplevelManager.toplevels.values;
        const newest = all[all.length - 1];
        if (newest) Qt.callLater(() => newest.activate());   // it opened behind the grid's focus
    }

    onShownChanged: {
        if (shown) {
            query = "";
            search.text = "";
            selected = 0;
            openFolderId = "";
            folderDragging = false;
            pages.positionViewAtBeginning();
            pages.currentIndex = 0;
            search.forceActiveFocus();
        }
    }

    screen: MuhosCommands.appGridScreen || Quickshell.screens[0]
    visible: shown || content.opacity > 0
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "muhos-panel"
    // The Top layer (above windows and the menu bar): the dock moves up to the
    // Overlay layer while the grid is open, so it is always drawn above the
    // grid (on one shared layer, whichever surface mapped last won).
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { width: win.shown ? win.width : 0; height: win.shown ? win.height : 0 }

    // Dims and blurs (through the compositor) everything behind. Dark in light
    // mode too, as on macOS, so the white labels read on any wallpaper.
    readonly property color ink: "#ffffff"
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.04, 0.05, 0.09, MuhosStyle.dark ? 0.55 : 0.45)
        opacity: content.opacity
    }
    MouseArea {
        anchors.fill: parent
        onClicked: win.close()
    }

    Item {
        id: content
        anchors.fill: parent
        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1 : 1.06
        Behavior on opacity { NumberAnimation { duration: win.shown ? MuhosStyle.normal : 160; easing.type: MuhosStyle.easing } }
        Behavior on scale { NumberAnimation { duration: win.shown ? MuhosStyle.slow : 160; easing.type: MuhosStyle.easingEmphasis } }

        // Search
        Rectangle {
            id: searchBox
            anchors.horizontalCenter: parent.horizontalCenter
            y: MuhosStyle.barBand + MuhosStyle.s(28)
            width: Math.min(MuhosStyle.s(320), parent.width - MuhosStyle.s(48))
            height: MuhosStyle.s(38)
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.16)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.22)

            MouseArea { anchors.fill: parent; onClicked: search.forceActiveFocus() }
            AdwIcon {
                id: searchIcon
                x: MuhosStyle.s(14)
                anchors.verticalCenter: parent.verticalCenter
                name: "system-search"
                color: Qt.rgba(1, 1, 1, 0.75)
            }
            TextInput {
                id: search
                anchors.left: searchIcon.right
                anchors.leftMargin: MuhosStyle.s(10)
                anchors.right: parent.right
                anchors.rightMargin: MuhosStyle.s(14)
                anchors.verticalCenter: parent.verticalCenter
                color: win.ink
                selectionColor: MuhosStyle.accent
                selectedTextColor: MuhosStyle.textOnAccent
                font.family: MuhosStyle.font
                font.pixelSize: MuhosStyle.s(15)
                clip: true
                onTextChanged: { win.query = text; win.selected = 0; pages.currentIndex = 0; }
                Keys.onEscapePressed: {
                    if (win.folderDragging) { win.folderDragging = false; win.folderDragEntry = null; }
                    else if (win.openFolderId) win.openFolderId = "";
                    else if (win.dragging) win.cancelDrag();
                    else if (text) text = "";
                    else win.close();
                }
                Keys.onReturnPressed: win.activate(win.gridItems[win.selected])
                Keys.onEnterPressed: win.activate(win.gridItems[win.selected])
                // Without a search, left and right turn pages; while searching
                // they move the selection.
                Keys.onLeftPressed: win.query ? win.select(win.selected - 1) : win.goToPage(pages.currentIndex - 1)
                Keys.onRightPressed: win.query ? win.select(win.selected + 1) : win.goToPage(pages.currentIndex + 1)
                Keys.onUpPressed: win.select(win.selected - area.columns)
                Keys.onDownPressed: win.select(win.selected + area.columns)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !search.text
                    text: win.t("search", "Search")
                    color: Qt.rgba(1, 1, 1, 0.6)
                    font: search.font
                }
            }
        }

        // Pages of apps, as in Launchpad: as many columns and rows as fit,
        // swipe or scroll sideways (or use the dots, or the arrow keys) to
        // move between pages.
        Item {
            id: area
            anchors.top: searchBox.bottom
            anchors.topMargin: MuhosStyle.s(28)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: MuhosStyle.s(130)    // dots, then clear of the dock
            anchors.left: parent.left
            anchors.right: parent.right

            readonly property int cellW: MuhosStyle.s(140)
            readonly property int cellH: MuhosStyle.s(132)
            readonly property int columns: Math.max(3, Math.min(7, Math.floor((width - MuhosStyle.s(96)) / cellW)))
            readonly property int rows: Math.max(2, Math.min(5, Math.floor(height / cellH)))
            readonly property int perPage: columns * rows
            readonly property int pageCount: Math.max(1, Math.ceil(win.gridItems.length / perPage))
        }

        ListView {
            id: pages
            anchors.fill: area
            orientation: ListView.Horizontal
            snapMode: ListView.SnapOneItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            highlightMoveDuration: MuhosStyle.slow
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            model: area.pageCount
            interactive: area.pageCount > 1 && !win.dragging && !win.openFolderId
            // Keep the neighbouring pages: the icon being dragged lives in one.
            cacheBuffer: width * 3

            delegate: Item {
                id: page
                required property int index
                width: pages.width
                height: pages.height

                // A click between icons closes, as on macOS.
                MouseArea { anchors.fill: parent; onClicked: { if (!win.openFolderId) win.close(); } }

                Grid {
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: area.columns
                    Repeater {
                        model: win.gridItems.slice(page.index * area.perPage, (page.index + 1) * area.perPage)

                        Item {
                            id: cell
                            required property var modelData
                            required property int index
                            readonly property int globalIndex: page.index * area.perPage + index
                            readonly property bool isFolder: modelData.kind === "folder"
                            readonly property bool current: !isFolder && win.selected === globalIndex && win.query !== ""
                            // Highlight while another icon is dragged over this slot.
                            readonly property bool dropHere: win.dropTargetIndex === globalIndex && win.dragging
                            width: area.cellW
                            height: area.cellH

                            opacity: win.dragging && globalIndex === win.dragFrom ? 0 : 1

                            Rectangle {
                                anchors.centerIn: icon
                                width: icon.width + MuhosStyle.s(20)
                                height: width
                                radius: MuhosStyle.s(22)
                                color: Qt.rgba(1, 1, 1, 0.18)
                                visible: cell.current
                            }
                            // Dropping an app here makes or joins a folder.
                            Rectangle {
                                anchors.centerIn: cell.isFolder ? folderIcon : icon
                                width: (cell.isFolder ? folderIcon.width : icon.width) + MuhosStyle.s(14)
                                height: width
                                radius: MuhosStyle.s(18)
                                color: "transparent"
                                border.width: 2
                                border.color: MuhosStyle.accent
                                visible: cell.dropHere
                            }
                            Image {
                                id: icon
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: MuhosStyle.s(10)
                                width: MuhosStyle.s(72)
                                height: width
                                sourceSize: Qt.size(width * 2, height * 2)
                                source: cell.isFolder ? "" : win.iconFor(cell.modelData.entry)
                                asynchronous: true
                                smooth: true
                                visible: !cell.isFolder
                                scale: cellArea.pressed ? 0.9 : cellArea.containsMouse ? 1.06 : 1
                                Behavior on scale { NumberAnimation { duration: MuhosStyle.fast; easing.type: MuhosStyle.easing } }
                            }
                            FolderGlyph {
                                id: folderIcon
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: MuhosStyle.s(10)
                                width: MuhosStyle.s(76)
                                height: width
                                apps: cell.isFolder ? cell.modelData.apps : []
                                visible: cell.isFolder
                            }
                            Text {
                                anchors.top: (cell.isFolder ? folderIcon.bottom : icon.bottom)
                                anchors.topMargin: MuhosStyle.s(8)
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width - MuhosStyle.s(12)
                                horizontalAlignment: Text.AlignHCenter
                                text: cell.isFolder ? "" : cell.modelData.entry.name
                                color: win.ink
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.55)
                                font.family: MuhosStyle.font
                                font.pixelSize: MuhosStyle.s(13)
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.WordWrap
                                visible: text !== ""
                            }
                            MouseArea {
                                id: cellArea
                                anchors.fill: parent
                                anchors.margins: MuhosStyle.s(6)
                                hoverEnabled: true
                                cursorShape: win.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                pressAndHoldInterval: 450
                                onClicked: win.activate(cell.modelData)
                                onPressAndHold: mouse => {
                                    const p = mapToItem(null, mouse.x, mouse.y);
                                    // Keep the press: the pages must not take it for a swipe.
                                    if (win.startDrag(cell.modelData, cell.globalIndex, p.x, p.y)) preventStealing = true;
                                }
                                onPositionChanged: mouse => {
                                    if (!win.dragging) return;
                                    const p = mapToItem(null, mouse.x, mouse.y);
                                    win.updateDrag(p.x, p.y);
                                }
                                onReleased: { if (win.dragging) win.finishDrag(); preventStealing = false; }
                                onCanceled: { win.cancelDrag(); preventStealing = false; }
                            }
                        }
                    }
                }
            }

            // The mouse wheel turns pages (one per notch, with a short pause).
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: e => {
                    if (pageTurn.running) return;
                    const d = Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? e.angleDelta.x : e.angleDelta.y;
                    if (Math.abs(d) < 30) return;
                    win.goToPage(pages.currentIndex + (d < 0 ? 1 : -1));
                    pageTurn.start();
                }
            }
            Timer { id: pageTurn; interval: 350 }
        }

        // The slot an icon being moved will land in (pages coordinates, like
        // slotPos): a slot in the grid, not another app to drop onto.
        Rectangle {
            x: area.x + (win.dragTo >= 0 ? win.slotPos(win.dragTo).x : 0)
            y: area.y + (win.dragTo >= 0 ? win.slotPos(win.dragTo).y : 0)
            width: area.cellW
            height: area.cellH
            radius: MuhosStyle.s(18)
            color: "transparent"
            border.width: 2
            border.color: MuhosStyle.accent
            opacity: 0.7
            visible: win.dragging && win.dropTargetIndex < 0
                     && win.dragTo >= 0 && win.dragTo !== win.dragFrom
                     && win.dragTo < win.gridItems.length
        }

        // Page dots
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: area.bottom
            anchors.topMargin: MuhosStyle.s(14)
            spacing: MuhosStyle.s(10)
            visible: area.pageCount > 1 && !win.openFolderId
            Repeater {
                model: area.pageCount
                Rectangle {
                    required property int index
                    width: MuhosStyle.s(8)
                    height: width
                    radius: width / 2
                    color: Qt.rgba(1, 1, 1, pages.currentIndex === index ? 0.95 : 0.35)
                    Behavior on color { ColorAnimation { duration: MuhosStyle.fast } }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -MuhosStyle.s(6)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.goToPage(parent.index)
                    }
                }
            }
        }

        // The open folder: its apps in a panel over the dimmed grid. Click an
        // app to launch it; press and hold and drop it outside the panel to
        // take it out of the folder.
        Item {
            id: folderLayer
            anchors.fill: area
            visible: win.openFolderId !== ""
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: MuhosStyle.fast } }

            MouseArea {
                anchors.fill: parent
                onClicked: win.openFolderId = ""
            }

            Rectangle {
                id: folderPanel
                anchors.centerIn: parent
                width: Math.min(MuhosStyle.s(460), parent.width - MuhosStyle.s(64))
                height: Math.min(folderGrid.implicitHeight + MuhosStyle.s(36), parent.height - MuhosStyle.s(24))
                radius: MuhosStyle.s(24)
                color: Qt.rgba(0.16, 0.17, 0.2, 0.92)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.14)

                Flickable {
                    anchors.fill: parent
                    anchors.margins: MuhosStyle.s(18)
                    contentWidth: width
                    contentHeight: folderGrid.height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Grid {
                        id: folderGrid
                        width: folderPanel.width - MuhosStyle.s(36)
                        columns: Math.max(3, Math.min(5, Math.floor(width / MuhosStyle.s(96))))
                        Repeater {
                            model: win.openFolderId ? win.folderApps(win.openFolderId) : []

                            Item {
                                id: fcell
                                required property var modelData
                                required property int index
                                width: folderGrid.width / folderGrid.columns
                                height: MuhosStyle.s(96)

                                Image {
                                    id: ficon
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: MuhosStyle.s(8)
                                    width: MuhosStyle.s(56)
                                    height: width
                                    sourceSize: Qt.size(width * 2, height * 2)
                                    source: win.iconFor(fcell.modelData)
                                    asynchronous: true
                                    smooth: true
                                    scale: fcellArea.pressed ? 0.9 : fcellArea.containsMouse ? 1.06 : 1
                                    Behavior on scale { NumberAnimation { duration: MuhosStyle.fast; easing.type: MuhosStyle.easing } }
                                }
                                Text {
                                    anchors.top: ficon.bottom
                                    anchors.topMargin: MuhosStyle.s(4)
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: parent.width - MuhosStyle.s(8)
                                    horizontalAlignment: Text.AlignHCenter
                                    text: fcell.modelData.name
                                    color: win.ink
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.55)
                                    font.family: MuhosStyle.font
                                    font.pixelSize: MuhosStyle.s(12)
                                    elide: Text.ElideRight
                                }
                                MouseArea {
                                    id: fcellArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    pressAndHoldInterval: 450
                                    onClicked: win.launch(fcell.modelData)
                                    onPressAndHold: mouse => {
                                        const p = fcellArea.mapToItem(null, mouse.x, mouse.y);
                                        win.startFolderDrag(fcell.modelData, p.x, p.y);
                                        fcellArea.preventStealing = true;
                                    }
                                    onPositionChanged: mouse => {
                                        if (!win.folderDragging) return;
                                        const p = fcellArea.mapToItem(null, mouse.x, mouse.y);
                                        win.folderDragMove(p.x, p.y);
                                    }
                                    onReleased: {
                                        if (win.folderDragging) {
                                            const p = fcellArea.mapToItem(null, mouse.x, mouse.y);
                                            win.folderDragRelease(p.x, p.y);
                                        }
                                        fcellArea.preventStealing = false;
                                    }
                                    onCanceled: { win.folderDragging = false; win.folderDragEntry = null; fcellArea.preventStealing = false; }
                                }
                            }
                        }
                    }
                }
            }
        }

        // The icon being moved, under the pointer.
        Item {
            visible: win.dragging
            x: win.dragPos.x
            y: win.dragPos.y
            z: 10
            width: MuhosStyle.s(84)
            height: width
            opacity: 0.92
            transform: Translate { x: -width / 2; y: -height / 2 }

            Image {
                anchors.fill: parent
                sourceSize: Qt.size(width * 2, height * 2)
                source: win.dragItem && win.dragItem.kind === "app" ? win.iconFor(win.dragItem.entry) : ""
                asynchronous: true
                smooth: true
                visible: !win.dragItem || win.dragItem.kind === "app"
            }
            FolderGlyph {
                anchors.fill: parent
                apps: win.dragItem && win.dragItem.kind === "folder" ? win.dragItem.apps : []
                visible: win.dragItem && win.dragItem.kind === "folder"
            }
        }
        // A folder member dragged out of its folder.
        Image {
            visible: win.folderDragging
            x: win.folderDragPos.x - width / 2
            y: win.folderDragPos.y - height / 2
            z: 11
            width: MuhosStyle.s(64)
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: win.folderDragEntry ? win.iconFor(win.folderDragEntry) : ""
            opacity: 0.92
        }

        Text {
            anchors.centerIn: area
            visible: win.gridItems.length === 0
            text: win.t("none", "No apps match “%1”").arg(win.query)
            color: Qt.rgba(1, 1, 1, 0.7)
            font.family: MuhosStyle.font
            font.pixelSize: MuhosStyle.textTitle
        }
    }

    // A folder's icon: a rounded tile with a 2×2 mosaic of its apps' icons,
    // like the folders in macOS Launchpad.
    component FolderGlyph: Item {
        property var apps: []

        Rectangle {
            anchors.fill: parent
            radius: width * 0.22
            color: Qt.rgba(1, 1, 1, 0.16)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.2)
        }
        Grid {
            anchors.centerIn: parent
            width: parent.width * 0.8
            columns: 2
            spacing: width * 0.06
            Repeater {
                model: (parent.parent.apps || []).slice(0, 4)
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: (parent.width - parent.spacing) / 2
                    height: width
                    radius: width * 0.22
                    color: Qt.rgba(0, 0, 0, 0.18)
                    Image {
                        anchors.fill: parent
                        anchors.margins: parent.width * 0.1
                        sourceSize: Qt.size(width * 2, height * 2)
                        source: MuhosState.appIcon(modelData)
                        asynchronous: true
                        smooth: true
                    }
                }
            }
        }
    }
}
