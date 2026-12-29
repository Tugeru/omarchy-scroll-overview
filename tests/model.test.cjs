const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const code = readFileSync(path.join(__dirname, "../OverviewModel.js"), "utf8");
const {
    addressKey,
    workspaceRows,
    previewColumnSize,
    selectionFor,
    workspaceForDigit,
    appearanceForWindowOpacity,
    parseMonitorBlocks,
    resolveMonitorBlock,
    workspaceIdForDigit,
    digitForKeyEvent,
    nextWorkspaceId,
    workspaceDropTargets,
    luaString,
    workspaceSelector,
    columnInsertSlot,
    stackInsertSlot,
    selectedSource,
    planDrop,
    planKeyboardMoveHorizontal,
    planKeyboardMoveToWorkspace,
    buildMoveLua
} = vm.runInNewContext(
    code + `\n({
        addressKey, workspaceRows, previewColumnSize, selectionFor, workspaceForDigit, appearanceForWindowOpacity,
        parseMonitorBlocks, resolveMonitorBlock, workspaceIdForDigit, digitForKeyEvent, nextWorkspaceId, workspaceDropTargets,
        luaString, workspaceSelector, columnInsertSlot, stackInsertSlot, selectedSource,
        planDrop, planKeyboardMoveHorizontal, planKeyboardMoveToWorkspace, buildMoveLua
    })`
);

function window(address, workspace, x, y, overrides) {
    return {
        address,
        workspace: { id: workspace, name: String(workspace) },
        monitor: 0,
        mapped: true,
        at: [x, y],
        size: [800, 600],
        ...overrides
    };
}

function plain(value) {
    return JSON.parse(JSON.stringify(value));
}

function columnAddresses(row) {
    return Array.from(row.columns, column => Array.from(column.windows, entry => entry.address));
}

test("retains offscreen columns, stacked windows, and floating tiles", () => {
    const [row] = workspaceRows([
        window("0x1", 1, 2200, 0),
        window("0x2", 1, -1900, 300),
        window("0x3", 1, -1900, 0),
        window("0x4", 1, -1900, 150, { floating: true }),
        window("0x5", 1, -600, 0)
    ], 0, { id: 1, name: "1" });
    assert.deepEqual(columnAddresses(row), [["3", "2"], ["4"], ["5"], ["1"]]);
    assert.equal(selectionFor(row, "2").column, 0);
    assert.equal(selectionFor(row, "2").window, 1);
    assert.equal(selectionFor(row, "1").column, 3);
});

test("scales preview columns using window sizes and preserves uneven stacks", () => {
    const [row] = workspaceRows([
        window("a", 1, 0, 0, { size: [960, 780] }),
        window("b", 1, 0, 788, { size: [960, 260] }),
        window("c", 1, 970, 0, { size: [1920, 1080] })
    ], 0, { id: 1, name: "1" });
    const [stack, wide] = row.columns;
    assert.deepEqual(plain(previewColumnSize(stack.windows, 0.5, 1280, 420, 4)), {
        width: 384, heights: [312, 104]
    });
    assert.deepEqual(plain(previewColumnSize(wide.windows, 0.5, 640, 420, 4)), {
        width: 640, heights: [360]
    });
    assert.deepEqual(plain(previewColumnSize(wide.windows, 0.5, 1920, 540, 4)), {
        width: 960, heights: [540]
    });
    assert.deepEqual(plain(previewColumnSize([], 0.5, 1920, 540, 4)), { width: 1, heights: [] });
    // Qt 6 passes nested JS arrays from Repeater modelData as V4Sequence (array-like, not Array.isArray).
    const sequence = { length: 2, 0: stack.windows[0], 1: stack.windows[1] };
    assert.equal(Array.isArray(sequence), false);
    assert.deepEqual(plain(previewColumnSize(sequence, 0.5, 1280, 420, 4)), {
        width: 384, heights: [312, 104]
    });
    assert.deepEqual(plain(previewColumnSize({ length: 0 }, 0.5, 1920, 540, 4)), { width: 1, heights: [] });
    assert.deepEqual(plain(previewColumnSize(null, 0.5, 1920, 540, 4)), { width: 1, heights: [] });
    assert.deepEqual(plain(previewColumnSize("abc", 0.5, 1920, 540, 4)), { width: 1, heights: [] });
});

test("keeps an empty active row plus populated regular workspaces on its monitor", () => {
    const rows = workspaceRows([
        window("0xa", 9, 0, 0),
        window("0xb", 2, 0, 0, { monitor: 1 }),
        window("0xc", 3, 0, 0, { hidden: true }),
        window("0xd", 4, 0, 0, { pinned: true }),
        window("0xe", 5, 0, 0, { mapped: false }),
        window("0xf", 6, 0, 0, { workspace: { id: -99, name: "special:scratch" } }),
        window("0x10", 7, 0, 0, { workspace: { id: -1340, name: "special-project" }, title: "<b>literal</b>" }),
        window("0x11", 8, 0, 0, { workspace: { name: "special:magic" } })
    ], 0, { id: 2, name: "2" });
    assert.deepEqual(Array.from(rows, row => row.id), [2, 9, -1340]);
    assert.deepEqual(columnAddresses(rows[0]), []);
    assert.equal(rows[2].columns[0].windows[0].title, "<b>literal</b>");
});

test("normalizes valid window addresses and keeps Omarchy’s workspace 10 key", () => {
    assert.equal(addressKey("0xABC123"), "abc123");
    assert.equal(addressKey('0x12" }'), "");
    assert.equal(workspaceForDigit(0), 10);
    assert.equal(workspaceForDigit(7), 7);
});

test("uses a solid backdrop only for Opaque and requests blur only for Glassy", () => {
    const opaque = appearanceForWindowOpacity("opaque\n");
    const transparent = appearanceForWindowOpacity("transparent\n");
    const glassy = appearanceForWindowOpacity("glassy\n");
    assert.equal(opaque.backdropAlpha, 1);
    assert.equal(opaque.workspaceAlpha, 1);
    assert.ok(transparent.backdropAlpha < 1 && transparent.workspaceAlpha < 1);
    assert.ok(glassy.backdropAlpha < 0.5);
    assert.ok(glassy.workspaceAlpha < transparent.workspaceAlpha);
    assert.deepEqual([opaque.blur, transparent.blur, glassy.blur], [false, false, true]);
    assert.deepEqual(appearanceForWindowOpacity(""), transparent);
    assert.deepEqual(appearanceForWindowOpacity("unknown"), transparent);
});

test("attaches workspace layouts and computes column/stack insertion slots", () => {
    const rows = workspaceRows([
        window("0x1", 1, 0, 0),
        window("0x2", 2, 0, 0, { floating: true })
    ], 0, { id: 1, name: "1" }, { 1: "scrolling", 2: "dwindle" });
    assert.equal(rows[0].tiledLayout, "scrolling");
    assert.equal(rows[0].columns[0].floating, false);
    assert.equal(rows[1].tiledLayout, "dwindle");
    assert.equal(rows[1].columns[0].floating, true);

    assert.equal(columnInsertSlot([], 50), 0);
    const rects = [{ x: 0, width: 100 }, { x: 110, width: 100 }, { x: 220, width: 100 }];
    assert.equal(columnInsertSlot(rects, 10), 0);
    assert.equal(columnInsertSlot(rects, 50), 1);
    assert.equal(columnInsertSlot(rects, 159), 1);
    assert.equal(columnInsertSlot(rects, 160), 2);
    assert.equal(columnInsertSlot(rects, 350), 3);

    assert.equal(stackInsertSlot([], 20), 0);
    const tiles = [{ y: 0, height: 100 }, { y: 104, height: 100 }];
    assert.equal(stackInsertSlot(tiles, 49), 0);
    assert.equal(stackInsertSlot(tiles, 50), 1);
    assert.equal(stackInsertSlot(tiles, 160), 2);
});

test("parses monitor blocks and picks the next free workspace ID in the monitor block", () => {
    const blocks = parseMonitorBlocks("0\tHDMI-A-1\tHAX M2488\n1\tDP-1\tDell\n");
    assert.deepEqual(plain(blocks), { "HDMI-A-1": 0, "DP-1": 1 });
    assert.equal(nextWorkspaceId("HDMI-A-1", { id: 1 }, [{ id: 1 }, { id: 3 }, { id: 4 }], [], blocks), 2);
    assert.equal(nextWorkspaceId("DP-1", { id: 11 }, [{ id: 11 }, { id: 12 }], [window("0x1", 13, 0, 0)], blocks), 14);
    assert.equal(
        nextWorkspaceId("HDMI-A-1", { id: 1 }, Array.from({ length: 10 }, (_, i) => ({ id: i + 1 })), [], blocks),
        0
    );
    assert.equal(nextWorkspaceId("UNKNOWN", { id: 21 }, [{ id: 21 }], [], {}), 22);
});

test("offers missing workspace IDs between real rows and keeps a distinct footer target", () => {
    const clients = [window("1", 1, 0, 0), window("3", 3, 0, 0), window("5", 5, 0, 0), window("8", 8, 0, 0)];
    const active = { id: 1, name: "1" };
    const rows = workspaceRows(clients, 0, active);
    const targets = workspaceDropTargets(rows, 0, "HDMI-A-1", active, [], clients, {});
    assert.deepEqual(plain(targets), { afterRow: { 1: [2], 3: [4], 5: [6, 7] }, footerId: 9 });
    assert.deepEqual(plain(planDrop(rows, selectedSource(rows, 1, 0, 0), {
        workspaceId: targets.afterRow[3][0], kind: "newWorkspace"
    })), {
        type: "moveWorkspace", address: "3", fromWorkspaceId: 3, toWorkspaceId: 4,
        workspaceSelector: "4", targetTiledSlot: null
    });
    assert.deepEqual(plain(workspaceDropTargets(rows.slice(1, 3), 0, "HDMI-A-1", active, [], clients, {})), {
        afterRow: { 3: [4] }, footerId: 2
    });
    const endClients = [window("1", 1, 0, 0), window("a", 10, 0, 0)];
    const endRows = workspaceRows(endClients, 0, active);
    assert.deepEqual(plain(workspaceDropTargets(endRows, 0, "HDMI-A-1", active, [], endClients, {})), {
        afterRow: { 1: [2, 3, 4, 5, 6, 7, 8, 9] }, footerId: 0
    });
});

test("skips occupied or foreign gaps and accepts a known-empty workspace on this monitor", () => {
    const clients = [
        window("1", 11, 0, 0, { monitor: 1 }),
        window("3", 13, 0, 0, { monitor: 1, hidden: true }),
        window("6", 16, 0, 0, { monitor: 1 }),
        window("a", 21, 0, 0, { monitor: 1 })
    ];
    const workspaces = [
        { id: 12, monitorID: 1, windows: 0 },
        { id: 14, monitorID: 0, windows: 0 },
        { id: 15, monitorID: 1, windows: 1 }
    ];
    const active = { id: 17, name: "17" };
    const rows = workspaceRows(clients, 1, active);
    const targets = workspaceDropTargets(rows, 1, "DP-1", active, workspaces, clients, { "DP-1": 1 });
    assert.deepEqual(plain(targets), { afterRow: { 11: [12] }, footerId: 18 });
});

test("plans same-workspace column insertion ignoring floating columns and no-op gaps", () => {
    const [row] = workspaceRows([
        window("0x1", 1, 0, 0),
        window("0x9", 1, 50, 0, { floating: true }),
        window("0x2", 1, 100, 0),
        window("0x3", 1, 200, 0)
    ], 0, { id: 1, name: "1" }, { 1: "scrolling" });
    // Visual columns: [1(tiled 0), 9(float), 2(tiled 1), 3(tiled 2)]
    const srcA = { workspaceId: 1, columnIndex: 0, windowIndex: 0, address: "1", floating: false };
    assert.equal(planDrop([row], srcA, { workspaceId: 1, kind: "columnGap", slot: 0 }), null);
    assert.equal(planDrop([row], srcA, { workspaceId: 1, kind: "columnGap", slot: 1 }), null);
    assert.equal(planDrop([row], srcA, { workspaceId: 1, kind: "columnGap", slot: 2 }), null); // only crossed floating col
    assert.deepEqual(plain(planDrop([row], srcA, { workspaceId: 1, kind: "columnGap", slot: 3 })), {
        type: "moveColumn",
        address: "1",
        workspaceId: 1,
        fromTiledColumn: 0,
        toTiledColumn: 1
    });
    assert.deepEqual(plain(planDrop([row], srcA, { workspaceId: 1, kind: "columnGap", slot: 4 })), {
        type: "moveColumn",
        address: "1",
        workspaceId: 1,
        fromTiledColumn: 0,
        toTiledColumn: 2
    });

    const srcFloat = { workspaceId: 1, columnIndex: 1, windowIndex: 0, address: "9", floating: true };
    assert.equal(planDrop([row], srcFloat, { workspaceId: 1, kind: "columnGap", slot: 4 }), null);
});

test("plans promote-and-move and vertical reorder for stacked columns", () => {
    const [row] = workspaceRows([
        window("0x1", 1, 0, 0),
        window("0x2", 1, 0, 500),
        window("0x3", 1, 900, 0),
        window("0x4", 1, 1800, 0)
    ], 0, { id: 1, name: "1" }, { 1: "scrolling" });
    const src = { workspaceId: 1, columnIndex: 0, windowIndex: 0, address: "1", floating: false };

    assert.deepEqual(plain(planDrop([row], src, { workspaceId: 1, kind: "columnGap", slot: 0 })), {
        type: "promoteAndMoveColumn",
        address: "1",
        workspaceId: 1,
        fromTiledColumn: 0,
        toTiledColumn: 0
    });
    assert.deepEqual(plain(planDrop([row], src, { workspaceId: 1, kind: "columnGap", slot: 1 })), {
        type: "promoteAndMoveColumn",
        address: "1",
        workspaceId: 1,
        fromTiledColumn: 0,
        toTiledColumn: 1
    });
    assert.deepEqual(plain(planDrop([row], src, { workspaceId: 1, kind: "columnGap", slot: 3 })), {
        type: "promoteAndMoveColumn",
        address: "1",
        workspaceId: 1,
        fromTiledColumn: 0,
        toTiledColumn: 3
    });

    assert.equal(planDrop([row], src, { workspaceId: 1, kind: "stackGap", columnIndex: 0, slot: 0 }), null);
    assert.equal(planDrop([row], src, { workspaceId: 1, kind: "stackGap", columnIndex: 0, slot: 1 }), null);
    assert.deepEqual(plain(planDrop([row], src, { workspaceId: 1, kind: "stackGap", columnIndex: 0, slot: 2 })), {
        type: "reorderInColumn",
        address: "1",
        workspaceId: 1,
        columnIndex: 0,
        fromWindow: 0,
        toWindow: 1
    });
});

test("plans cross-workspace moves, new workspaces, and rejects non-scrolling reorders and grouped tiles", () => {
    const rows = workspaceRows([
        window("0x1", 1, 0, 0),
        window("0x2", 2, 0, 0),
        window("0x3", 2, 900, 0),
        window("0x4", 3, 0, 0, { floating: true }),
        window("0x5", 4, 0, 0, { grouped: ["0x5", "0x6"] })
    ], 0, { id: 1, name: "1" }, { 1: "scrolling", 2: "scrolling", 3: "dwindle", 4: "scrolling" });

    assert.deepEqual(
        plain(planDrop(rows, { workspaceId: 1, columnIndex: 0, windowIndex: 0, address: "1" }, { workspaceId: 2, kind: "columnGap", slot: 1 })),
        {
            type: "moveWorkspace",
            address: "1",
            fromWorkspaceId: 1,
            toWorkspaceId: 2,
            workspaceSelector: "2",
            targetTiledSlot: 1
        }
    );
    assert.deepEqual(
        plain(planDrop(rows, { workspaceId: 1, columnIndex: 0, windowIndex: 0, address: "1" }, { workspaceId: 5, workspaceName: "5", kind: "newWorkspace", slot: 0 })),
        {
            type: "moveWorkspace",
            address: "1",
            fromWorkspaceId: 1,
            toWorkspaceId: 5,
            workspaceSelector: "5",
            targetTiledSlot: null
        }
    );
    assert.deepEqual(
        plain(planDrop(rows, { workspaceId: 3, columnIndex: 0, windowIndex: 0, address: "4", floating: true }, { workspaceId: 2, kind: "columnGap", slot: 1 })),
        {
            type: "moveWorkspace",
            address: "4",
            fromWorkspaceId: 3,
            toWorkspaceId: 2,
            workspaceSelector: "2",
            targetTiledSlot: null
        }
    );
    assert.equal(
        planDrop(rows, { workspaceId: 3, columnIndex: 0, windowIndex: 0, address: "4", floating: true }, { workspaceId: 3, kind: "columnGap", slot: 1 }),
        null
    );
    assert.equal(
        planDrop(rows, { workspaceId: 4, columnIndex: 0, windowIndex: 0, address: "5" }, { workspaceId: 4, kind: "columnGap", slot: 1 }),
        null
    );
    assert.equal(
        planDrop(rows, { workspaceId: 1, columnIndex: 0, windowIndex: 0, address: "1" }, { workspaceId: -99, workspaceName: "special:magic", kind: "newWorkspace", slot: 0 }),
        null
    );
});

test("escapes and rejects unsafe Lua strings, addresses, and workspace selectors", () => {
    assert.equal(luaString('a"b\\c'), '"a\\"b\\\\c"');
    assert.equal(luaString("line1\nline2"), null);
    assert.equal(workspaceSelector({ id: 3, name: "3" }), "3");
    assert.equal(workspaceSelector({ id: -1340, name: "special-project" }), "name:special-project");
    assert.equal(workspaceSelector({ id: -99, name: "special:scratch" }), null);
    assert.equal(workspaceSelector({ id: -1340, name: "bad\nname" }), null);

    assert.equal(buildMoveLua({ type: "moveColumn", address: '12" }', workspaceId: 1, toTiledColumn: 1 }), null);
    assert.equal(buildMoveLua({ type: "moveColumn", address: "1", workspaceId: 1, toTiledColumn: NaN }), null);
    assert.equal(buildMoveLua({ type: "moveColumn", address: "1", workspaceId: 1, toTiledColumn: -1 }), null);
    assert.equal(buildMoveLua({ type: "reorderInColumn", address: "1", workspaceId: 1, toWindow: -1 }), null);
    assert.equal(buildMoveLua({ type: "moveWorkspace", address: "1", toWorkspaceId: 0, workspaceSelector: "0", targetTiledSlot: null }), null);
    assert.equal(buildMoveLua({ type: "unknown", address: "1" }), null);

    const namedLua = buildMoveLua({
        type: "moveWorkspace",
        address: "abc123",
        fromWorkspaceId: 1,
        toWorkspaceId: -1340,
        workspaceSelector: 'name:ws" } --',
        targetTiledSlot: null
    });
    assert.ok(namedLua.includes('workspace = "name:ws\\" } --"'));
    assert.ok(namedLua.includes('window = "address:0xabc123"'));
    assert.ok(namedLua.includes("override_cfg.scrolling = { wrap_swapcol = false }"));
    assert.ok(namedLua.includes("pcall(function() hl.config(restore_cfg) end)"));
    assert.ok(namedLua.includes('if not ok then error("error:" .. tostring(err)) end'));
    assert.ok(namedLua.includes('if result ~= "ok" then error(result) end'));
    assert.ok(namedLua.includes('result = "focus-blocked"'));
    assert.ok(namedLua.includes("orig_win_addr ~= target_addr"));
    assert.ok(namedLua.includes("local orig_ws_id = orig_ws and orig_ws.id or nil"));
    assert.ok(namedLua.includes("hl.dsp.cursor.move"));

    const promoteLua = buildMoveLua({ type: "promoteAndMoveColumn", address: "a1", workspaceId: 1, toTiledColumn: 2 });
    assert.ok(promoteLua.includes('if not focus_verified("address:0xa1", target_addr) then return end'));
    assert.ok(promoteLua.includes('hl.dispatch(hl.dsp.layout("promote"))'));
    assert.ok(promoteLua.includes("hl.exec_scheduled_prop_refresh_immediately()"));
    assert.ok(promoteLua.includes("move_col_to(ws, target_addr, 2)"));

    const reorderLua = buildMoveLua({ type: "reorderInColumn", address: "a1", workspaceId: 1, toWindow: 0 });
    assert.ok(reorderLua.includes("hl.dsp.window.swap({ direction = dir })"));

    const crossInsertLua = buildMoveLua({
        type: "moveWorkspace",
        address: "a1",
        fromWorkspaceId: 1,
        toWorkspaceId: 3,
        workspaceSelector: "3",
        targetTiledSlot: 0
    });
    assert.ok(crossInsertLua.includes("move_col_to(dst_ws, target_addr, 0)"));
    assert.ok(crossInsertLua.includes("local dst_ws = hl.get_workspace(3)"));
});

test("covers additional planDrop, monitor block, and selector edge cases", () => {
    const blocks = parseMonitorBlocks("bad\n-1\tDP-2\tX\n2\t\tEmpty\nx\tDP-3\tY\n0\tHDMI-A-1\tHAX\r\n");
    assert.deepEqual(plain(blocks), { "HDMI-A-1": 0 });
    assert.equal(nextWorkspaceId("", null, [], [], blocks), 1);
    assert.equal(nextWorkspaceId("DP-1", { id: 25 }, [{ id: 25 }], [], { "DP-1": 1 }), 11);

    assert.equal(luaString("a\rb"), null);
    assert.equal(luaString("a\0b"), null);
    assert.equal(luaString("a\x1bb"), null);
    assert.equal(luaString("a\x7fb"), null);
    assert.equal(workspaceSelector({ id: -1, name: "" }), null);
    assert.equal(workspaceSelector({ id: -1, name: "special" }), null);

    const rows = workspaceRows([
        window("0x1", 1, 0, 0),
        window("0x2", 1, 500, 0),
        window("0x3", 1, 1000, 0),
        window("0x4", 2, 0, 0, { floating: true }),
        window("0x5", 2, 100, 0),
        window("0x6", 2, 900, 0),
        window("0x7", 3, 0, 0),
        window("0x8", 3, 0, 300),
        window("0x9", 3, 0, 600),
        window("0xa", 4, 0, 0, { grouped: ["0xa", "0xb"] })
    ], 0, { id: 5, name: "5" }, { 1: "scrolling", 2: "scrolling", 3: "scrolling", 4: "dwindle", 5: "scrolling" });

    // Right-to-left moveColumn and adjacent no-ops in middle column
    assert.deepEqual(plain(planDrop(rows, { workspaceId: 1, columnIndex: 2, windowIndex: 0, address: "3" }, { workspaceId: 1, kind: "columnGap", slot: 0 })), {
        type: "moveColumn",
        address: "3",
        workspaceId: 1,
        fromTiledColumn: 2,
        toTiledColumn: 0
    });
    assert.equal(planDrop(rows, { workspaceId: 1, columnIndex: 1, windowIndex: 0, address: "2" }, { workspaceId: 1, kind: "columnGap", slot: 1 }), null);
    assert.equal(planDrop(rows, { workspaceId: 1, columnIndex: 1, windowIndex: 0, address: "2" }, { workspaceId: 1, kind: "columnGap", slot: 2 }), null);
    assert.equal(planDrop(rows, { workspaceId: 1, columnIndex: 0, windowIndex: 0, address: "1" }, { workspaceId: 1, kind: "columnGap", slot: NaN }), null);

    // Cross-workspace into scrolling row with leading floating column maps visual slot -> tiled slot
    assert.deepEqual(plain(planDrop(rows, { workspaceId: 1, columnIndex: 0, windowIndex: 0, address: "1" }, { workspaceId: 2, kind: "columnGap", slot: 2 })), {
        type: "moveWorkspace",
        address: "1",
        fromWorkspaceId: 1,
        toWorkspaceId: 2,
        workspaceSelector: "2",
        targetTiledSlot: 1
    });
    // Cross-workspace into empty active workspace, non-scrolling workspace, and grouped tile into scrolling workspace
    assert.deepEqual(plain(planDrop(rows, { workspaceId: 1, columnIndex: 0, windowIndex: 0, address: "1" }, { workspaceId: 5, kind: "workspace", slot: 0 })), {
        type: "moveWorkspace",
        address: "1",
        fromWorkspaceId: 1,
        toWorkspaceId: 5,
        workspaceSelector: "5",
        targetTiledSlot: null
    });
    assert.deepEqual(plain(planDrop(rows, { workspaceId: 1, columnIndex: 0, windowIndex: 0, address: "1" }, { workspaceId: 4, kind: "workspace", slot: -1 })), {
        type: "moveWorkspace",
        address: "1",
        fromWorkspaceId: 1,
        toWorkspaceId: 4,
        workspaceSelector: "4",
        targetTiledSlot: null
    });
    assert.deepEqual(plain(planDrop(rows, { workspaceId: 4, columnIndex: 0, windowIndex: 0, address: "a" }, { workspaceId: 2, kind: "columnGap", slot: 1 })), {
        type: "moveWorkspace",
        address: "a",
        fromWorkspaceId: 4,
        toWorkspaceId: 2,
        workspaceSelector: "2",
        targetTiledSlot: null
    });

    // Upward reorder in a 3-window stack
    assert.deepEqual(plain(planDrop(rows, { workspaceId: 3, columnIndex: 0, windowIndex: 2, address: "9" }, { workspaceId: 3, kind: "stackGap", columnIndex: 0, slot: 0 })), {
        type: "reorderInColumn",
        address: "9",
        workspaceId: 3,
        columnIndex: 0,
        fromWindow: 2,
        toWindow: 0
    });

    // Single-column workspace cannot reorder
    assert.equal(planDrop(rows, { workspaceId: 2, columnIndex: 1, windowIndex: 0, address: "5" }, { workspaceId: 2, kind: "columnGap", slot: 2 }), null);
});

test("maps monitor blocks and digit key events including Wayland scan codes and shifted symbols", () => {
    const blocks = { "HDMI-A-1": 0, "DP-1": 1 };
    assert.equal(resolveMonitorBlock("HDMI-A-1", { id: 1 }, blocks), 0);
    assert.equal(resolveMonitorBlock("DP-1", { id: 3 }, blocks), 1);
    assert.equal(resolveMonitorBlock("UNKNOWN", { id: 24 }, blocks), 2);
    assert.equal(workspaceIdForDigit(1, "HDMI-A-1", { id: 1 }, blocks), 1);
    assert.equal(workspaceIdForDigit(0, "HDMI-A-1", { id: 1 }, blocks), 10);
    assert.equal(workspaceIdForDigit(3, "DP-1", { id: 11 }, blocks), 13);
    assert.equal(workspaceIdForDigit(0, "DP-1", { id: 11 }, blocks), 20);
    assert.equal(workspaceIdForDigit(10, "HDMI-A-1", { id: 1 }, blocks), 0);

    // Physical top-row xkb keycodes 10..19 override layout keysyms
    assert.equal(digitForKeyEvent(0xa7, 10), 1);
    assert.equal(digitForKeyEvent(0x22, 18), 9);
    assert.equal(digitForKeyEvent(0x3d, 19), 0);
    // Unshifted digits and US shifted symbol fallbacks
    assert.equal(digitForKeyEvent(0x35, 0), 5);
    assert.equal(digitForKeyEvent(0x21, 0), 1);
    assert.equal(digitForKeyEvent(0x40, 0), 2);
    assert.equal(digitForKeyEvent(0x23, 0), 3);
    assert.equal(digitForKeyEvent(0x24, 0), 4);
    assert.equal(digitForKeyEvent(0x25, 0), 5);
    assert.equal(digitForKeyEvent(0x5e, 0), 6);
    assert.equal(digitForKeyEvent(0x26, 0), 7);
    assert.equal(digitForKeyEvent(0x2a, 0), 8);
    assert.equal(digitForKeyEvent(0x28, 0), 9);
    assert.equal(digitForKeyEvent(0x29, 0), 0);
    assert.equal(digitForKeyEvent(0x41, 0), -1);
});

test("plans keyboard horizontal moves (same workspace only, skipping floats, promoting stacks) and workspace transfers", () => {
    const rows = workspaceRows([
        window("0x1", 1, 0, 0),
        window("0x9", 1, 50, 0, { floating: true }),
        window("0x2", 1, 100, 0),
        window("0x3", 1, 200, 0),
        window("0x4", 2, 0, 0),
        window("0x5", 2, 0, 300),
        window("0x6", 2, 500, 0),
        window("0x7", 3, 0, 0, { floating: true })
    ], 0, { id: 4, name: "4" }, { 1: "scrolling", 2: "scrolling", 3: "dwindle", 4: "scrolling" });
    const allWorkspaces = [
        { id: 1, monitorID: 0 },
        { id: 2, monitorID: 0 },
        { id: 3, monitorID: 0 },
        { id: 4, monitorID: 0 },
        { id: 7, monitorID: 1 }
    ];

    // Row 0 visual columns: [1(tiled 0), 9(float), 2(tiled 1), 3(tiled 2)]
    // Left/right edges clamp without changing workspace
    assert.equal(planKeyboardMoveHorizontal(rows, 0, 0, 0, -1), null);
    assert.equal(planKeyboardMoveHorizontal(rows, 0, 3, 0, 1), null);
    assert.equal(planKeyboardMoveHorizontal(rows, 0, 0, 0, 2), null);
    // Floating tile, empty row, and non-scrolling workspace cannot reorder horizontally
    assert.equal(planKeyboardMoveHorizontal(rows, 0, 1, 0, 1), null);
    assert.equal(planKeyboardMoveHorizontal(rows, 2, 0, 0, 1), null);
    assert.equal(planKeyboardMoveHorizontal(rows, 3, 0, 0, -1), null);

    // Moving right from col 0 skips floating col 1 and swaps with tiled col 1
    assert.deepEqual(plain(planKeyboardMoveHorizontal(rows, 0, 0, 0, 1)), {
        type: "moveColumn",
        address: "1",
        workspaceId: 1,
        fromTiledColumn: 0,
        toTiledColumn: 1
    });
    // Moving left from col 2 skips floating col 1 and swaps with tiled col 0
    assert.deepEqual(plain(planKeyboardMoveHorizontal(rows, 0, 2, 0, -1)), {
        type: "moveColumn",
        address: "2",
        workspaceId: 1,
        fromTiledColumn: 1,
        toTiledColumn: 0
    });

    // Stacked column on ws 2 promotes left (slot 0) or right (slot 1) within ws 2
    assert.deepEqual(plain(planKeyboardMoveHorizontal(rows, 1, 0, 0, -1)), {
        type: "promoteAndMoveColumn",
        address: "4",
        workspaceId: 2,
        fromTiledColumn: 0,
        toTiledColumn: 0
    });
    assert.deepEqual(plain(planKeyboardMoveHorizontal(rows, 1, 0, 0, 1)), {
        type: "promoteAndMoveColumn",
        address: "4",
        workspaceId: 2,
        fromTiledColumn: 0,
        toTiledColumn: 1
    });

    // Super+Shift+digit transfers: existing, new, same-ws no-op, empty source, cross-monitor blocked
    assert.deepEqual(plain(planKeyboardMoveToWorkspace(rows, allWorkspaces, 0, 0, 0, 0, 4)), {
        type: "moveWorkspace",
        address: "1",
        fromWorkspaceId: 1,
        toWorkspaceId: 4,
        workspaceSelector: "4",
        targetTiledSlot: null
    });
    assert.deepEqual(plain(planKeyboardMoveToWorkspace(rows, allWorkspaces, 0, 0, 0, 0, 6)), {
        type: "moveWorkspace",
        address: "1",
        fromWorkspaceId: 1,
        toWorkspaceId: 6,
        workspaceSelector: "6",
        targetTiledSlot: null
    });
    assert.equal(planKeyboardMoveToWorkspace(rows, allWorkspaces, 0, 0, 0, 0, 1), null);
    assert.equal(planKeyboardMoveToWorkspace(rows, allWorkspaces, 0, 3, 0, 0, 2), null);
    assert.equal(planKeyboardMoveToWorkspace(rows, allWorkspaces, 0, 0, 0, 0, 7), null);
    assert.equal(selectedSource(rows, 3, 0, 0), null);
});
