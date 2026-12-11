const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const code = readFileSync(path.join(__dirname, "../OverviewModel.js"), "utf8");
const { addressKey, workspaceRows, selectionFor, workspaceForDigit, appearanceForWindowOpacity } = vm.runInNewContext(
    code + "\n({ addressKey, workspaceRows, selectionFor, workspaceForDigit, appearanceForWindowOpacity })"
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
