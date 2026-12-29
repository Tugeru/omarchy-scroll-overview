function addressKey(value) {
    const address = String(value || "").toLowerCase().replace(/^0x/, "");
    return /^[0-9a-f]+$/.test(address) ? address : "";
}

function isRegularWorkspace(id, name) {
    return Number.isInteger(id) && id !== 0 && name !== "special" && !String(name || "").startsWith("special:");
}

function workspaceRows(clients, monitorId, activeWorkspace, workspaceLayouts) {
    const workspaces = new Map();
    const layouts = workspaceLayouts || {};
    if (activeWorkspace && isRegularWorkspace(activeWorkspace.id, activeWorkspace.name))
        workspaces.set(activeWorkspace.id, { id: activeWorkspace.id, name: activeWorkspace.name, windows: [] });

    for (const client of clients) {
        const workspace = client.workspace;
        const address = addressKey(client.address);
        if (client.monitor !== monitorId || !client.mapped || client.hidden || client.pinned ||
            !address || !workspace || !isRegularWorkspace(workspace.id, workspace.name))
            continue;

        if (!workspaces.has(workspace.id))
            workspaces.set(workspace.id, { id: workspace.id, name: workspace.name, windows: [] });
        workspaces.get(workspace.id).windows.push({
            address,
            title: String(client.title || "").slice(0, 512),
            appId: String(client.class || "").slice(0, 256),
            x: client.at?.[0] || 0,
            y: client.at?.[1] || 0,
            width: Math.max(1, client.size?.[0] || 1),
            height: Math.max(1, client.size?.[1] || 1),
            floating: !!client.floating,
            grouped: Array.isArray(client.grouped) && client.grouped.length > 0
        });
    }

    return Array.from(workspaces.values()).sort((left, right) => {
        if (left.id > 0 && right.id > 0) return left.id - right.id;
        if (left.id > 0 || right.id > 0) return left.id > 0 ? -1 : 1;
        return left.name.localeCompare(right.name);
    }).map(workspace => {
        const columns = [];
        const tiledAtX = new Map();
        workspace.windows.sort((left, right) => left.x - right.x || left.y - right.y);
        for (const window of workspace.windows) {
            let column = window.floating ? null : tiledAtX.get(window.x);
            if (!column) {
                column = { floating: window.floating, windows: [] };
                columns.push(column);
                if (!window.floating) tiledAtX.set(window.x, column);
            }
            column.windows.push(window);
        }
        const tiledLayout = typeof layouts[workspace.id] === "string" ? layouts[workspace.id] : "";
        return { id: workspace.id, name: workspace.name, tiledLayout, columns };
    });
}

function previewColumnSize(windows, scale, availableWidth, availableHeight, gap) {
    // Qt 6 passes nested arrays from Repeater modelData as V4Sequence rather than Array.
    const count = windows && typeof windows !== "string" && Number.isInteger(windows.length) ? windows.length : 0;
    if (count <= 0)
        return { width: 1, heights: [] };
    let stackHeight = 0;
    let columnWidth = 0;
    for (let i = 0; i < count; i++) {
        stackHeight += windows[i].height;
        if (windows[i].width > columnWidth)
            columnWidth = windows[i].width;
    }
    const gapsHeight = gap * (count - 1);
    const zoom = Math.min(scale, availableWidth / columnWidth, Math.max(0, availableHeight - gapsHeight) / stackHeight);
    const heights = [];
    for (let i = 0; i < count; i++)
        heights.push(Math.max(1, windows[i].height * zoom));
    return { width: Math.max(1, columnWidth * zoom), heights };
}

function isScrollingWorkspace(row) {
    return !!row && row.tiledLayout === "scrolling";
}

function selectionFor(row, address) {
    for (let column = 0; column < row.columns.length; column++) {
        const window = row.columns[column].windows.findIndex(candidate => candidate.address === address);
        if (window !== -1) return { column, window };
    }
    return { column: 0, window: 0 };
}

function workspaceForDigit(digit) {
    return digit === 0 ? 10 : digit;
}

function appearanceForWindowOpacity(output) {
    switch (output.trim()) {
    case "opaque":
        return { backdropAlpha: 1, workspaceAlpha: 1, blur: false };
    case "glassy":
        return { backdropAlpha: 0.35, workspaceAlpha: 0.14, blur: true };
    default:
        return { backdropAlpha: 0.86, workspaceAlpha: 0.22, blur: false };
    }
}

function parseMonitorBlocks(text) {
    const blocks = {};
    const lines = String(text || "").split("\n");
    for (const line of lines) {
        const fields = line.split("\t");
        if (fields.length >= 3 && fields[1]) {
            const block = Number.parseInt(fields[0], 10);
            if (Number.isInteger(block) && block >= 0) blocks[fields[1]] = block;
        }
    }
    return blocks;
}

function resolveMonitorBlock(monitorName, activeWorkspace, monitorBlocks) {
    const slots = 10;
    const block = monitorBlocks && Object.prototype.hasOwnProperty.call(monitorBlocks, monitorName)
        ? monitorBlocks[monitorName]
        : undefined;
    if (Number.isInteger(block) && block >= 0)
        return block;
    const activeId = activeWorkspace?.id;
    return Number.isInteger(activeId) && activeId > 0 ? Math.floor((activeId - 1) / slots) : 0;
}

function workspaceIdForDigit(digit, monitorName, activeWorkspace, monitorBlocks) {
    if (!Number.isInteger(digit) || digit < 0 || digit > 9)
        return 0;
    return resolveMonitorBlock(monitorName, activeWorkspace, monitorBlocks) * 10 + workspaceForDigit(digit);
}

const SHIFTED_DIGIT_KEYS = {
    0x21: 1, // !
    0x40: 2, // @
    0x23: 3, // #
    0x24: 4, // $
    0x25: 5, // %
    0x5e: 6, // ^
    0x26: 7, // &
    0x2a: 8, // *
    0x28: 9, // (
    0x29: 0  // )
};

function digitForKeyEvent(key, nativeScanCode) {
    if (Number.isInteger(nativeScanCode) && nativeScanCode >= 10 && nativeScanCode <= 19)
        return nativeScanCode === 19 ? 0 : nativeScanCode - 9;
    if (Number.isInteger(key) && key >= 0x30 && key <= 0x39)
        return key - 0x30;
    return Object.prototype.hasOwnProperty.call(SHIFTED_DIGIT_KEYS, key) ? SHIFTED_DIGIT_KEYS[key] : -1;
}

function nextWorkspaceId(monitorName, activeWorkspace, workspaces, clients, monitorBlocks, excludedIds) {
    const slots = 10;
    const block = resolveMonitorBlock(monitorName, activeWorkspace, monitorBlocks);

    const occupied = new Set(excludedIds);
    if (Number.isInteger(activeWorkspace?.id) && activeWorkspace.id > 0)
        occupied.add(activeWorkspace.id);
    for (const workspace of (workspaces || [])) {
        if (Number.isInteger(workspace?.id) && workspace.id > 0)
            occupied.add(workspace.id);
    }
    for (const client of (clients || [])) {
        const id = client?.workspace?.id;
        if (Number.isInteger(id) && id > 0)
            occupied.add(id);
    }

    const base = block * slots;
    for (let slot = 1; slot <= slots; slot++) {
        if (!occupied.has(base + slot)) return base + slot;
    }
    return 0;
}

function workspaceDropTargets(rows, monitorId, monitorName, activeWorkspace, workspaces, clients, monitorBlocks) {
    const base = resolveMonitorBlock(monitorName, activeWorkspace, monitorBlocks) * 10;
    const blockRows = rows.filter(row => row.id > base && row.id <= base + 10);
    const occupiedByClient = new Set(clients.map(client => client.workspace?.id));
    const workspacesById = new Map(workspaces.map(workspace => [workspace.id, workspace]));
    const afterRow = {};
    const inlineIds = [];

    for (let index = 1; index < blockRows.length; index++) {
        const previousId = blockRows[index - 1].id;
        const ids = [];
        for (let id = previousId + 1; id < blockRows[index].id; id++) {
            const workspace = workspacesById.get(id);
            if (occupiedByClient.has(id) || (workspace && (workspace.monitorID !== monitorId || workspace.windows !== 0)))
                continue;
            ids.push(id);
            inlineIds.push(id);
        }
        if (ids.length > 0)
            afterRow[previousId] = ids;
    }

    return { afterRow, footerId: nextWorkspaceId(monitorName, activeWorkspace, workspaces, clients, monitorBlocks, inlineIds) };
}

function luaString(value) {
    const text = String(value ?? "");
    if (/[\x00-\x1f\x7f]/.test(text)) return null;
    return '"' + text.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
}

function workspaceSelector(workspace) {
    if (!workspace || !isRegularWorkspace(workspace.id, workspace.name))
        return null;
    if (workspace.id > 0)
        return String(workspace.id);
    const name = String(workspace.name || "");
    if (!name || /[\x00-\x1f\x7f]/.test(name))
        return null;
    return "name:" + name;
}

function columnInsertSlot(columnRects, pointerX) {
    if (!Array.isArray(columnRects) || columnRects.length === 0)
        return 0;
    for (let i = 0; i < columnRects.length; i++) {
        const rect = columnRects[i];
        if (pointerX < rect.x + rect.width / 2)
            return i;
    }
    return columnRects.length;
}

function stackInsertSlot(tileRects, pointerY) {
    if (!Array.isArray(tileRects) || tileRects.length === 0)
        return 0;
    for (let i = 0; i < tileRects.length; i++) {
        const rect = tileRects[i];
        if (pointerY < rect.y + rect.height / 2)
            return i;
    }
    return tileRects.length;
}

function tiledColumnIndexBefore(columns, visualSlot) {
    let count = 0;
    const limit = Math.max(0, Math.min(visualSlot, columns.length));
    for (let i = 0; i < limit; i++) {
        if (!columns[i].floating) count++;
    }
    return count;
}

function countTiledColumns(columns) {
    let count = 0;
    for (const column of columns) {
        if (!column.floating) count++;
    }
    return count;
}

function planDrop(rows, source, target) {
    if (!Array.isArray(rows) || !source || !target)
        return null;
    const address = addressKey(source.address);
    if (!address)
        return null;

    const srcRow = rows.find(row => row.id === source.workspaceId);
    if (!srcRow)
        return null;
    const srcCol = srcRow.columns[source.columnIndex];
    const srcWin = srcCol?.windows[source.windowIndex];
    if (!srcWin || srcWin.address !== address)
        return null;

    if (target.workspaceId !== source.workspaceId) {
        const isNew = target.kind === "newWorkspace";
        const dstRow = isNew ? null : rows.find(row => row.id === target.workspaceId);
        if (!isNew && !dstRow)
            return null;
        const targetWorkspace = isNew
            ? { id: target.workspaceId, name: String(target.workspaceName || target.workspaceId) }
            : dstRow;
        const selector = workspaceSelector(targetWorkspace);
        if (!selector)
            return null;

        let targetTiledSlot = null;
        if (!isNew && target.kind === "columnGap" && !srcWin.floating && !srcWin.grouped && isScrollingWorkspace(dstRow)) {
            const rawSlot = Number.isInteger(target.slot) ? target.slot : dstRow.columns.length;
            targetTiledSlot = tiledColumnIndexBefore(dstRow.columns, rawSlot);
        }

        return {
            type: "moveWorkspace",
            address,
            fromWorkspaceId: srcRow.id,
            toWorkspaceId: targetWorkspace.id,
            workspaceSelector: selector,
            targetTiledSlot
        };
    }

    if (srcWin.floating || srcWin.grouped || !isScrollingWorkspace(srcRow))
        return null;

    if (target.kind === "stackGap") {
        if (target.columnIndex !== source.columnIndex || srcCol.windows.length < 2 || !Number.isInteger(target.slot))
            return null;
        const clampedSlot = Math.max(0, Math.min(target.slot, srcCol.windows.length));
        const toWindow = clampedSlot > source.windowIndex ? clampedSlot - 1 : clampedSlot;
        if (toWindow === source.windowIndex)
            return null;
        return {
            type: "reorderInColumn",
            address,
            workspaceId: srcRow.id,
            columnIndex: source.columnIndex,
            fromWindow: source.windowIndex,
            toWindow
        };
    }

    if (target.kind !== "columnGap" || !Number.isInteger(target.slot))
        return null;

    const visualSlot = Math.max(0, Math.min(target.slot, srcRow.columns.length));
    const tiledSlot = tiledColumnIndexBefore(srcRow.columns, visualSlot);
    const fromTiled = tiledColumnIndexBefore(srcRow.columns, source.columnIndex);
    const tiledCount = countTiledColumns(srcRow.columns);

    if (srcCol.windows.length > 1) {
        return {
            type: "promoteAndMoveColumn",
            address,
            workspaceId: srcRow.id,
            fromTiledColumn: fromTiled,
            toTiledColumn: Math.max(0, Math.min(tiledSlot, tiledCount))
        };
    }

    const toTiled = tiledSlot > fromTiled ? tiledSlot - 1 : tiledSlot;
    if (toTiled === fromTiled || toTiled < 0 || toTiled >= tiledCount)
        return null;
    return {
        type: "moveColumn",
        address,
        workspaceId: srcRow.id,
        fromTiledColumn: fromTiled,
        toTiledColumn: toTiled
    };
}

function selectedSource(rows, rowIndex, columnIndex, windowIndex) {
    if (!Array.isArray(rows))
        return null;
    const row = rows[rowIndex];
    const column = row?.columns?.[columnIndex];
    const win = column?.windows?.[windowIndex];
    const address = addressKey(win?.address);
    if (!row || !win || !address)
        return null;
    return {
        workspaceId: row.id,
        columnIndex,
        windowIndex,
        address,
        floating: !!win.floating,
        grouped: !!win.grouped
    };
}

function planKeyboardMoveHorizontal(rows, rowIndex, columnIndex, windowIndex, delta) {
    if (delta !== -1 && delta !== 1)
        return null;
    const source = selectedSource(rows, rowIndex, columnIndex, windowIndex);
    if (!source)
        return null;
    const srcRow = rows[rowIndex];
    const srcCol = srcRow.columns[columnIndex];
    const srcWin = srcCol.windows[windowIndex];
    if (srcWin.floating || srcWin.grouped || !isScrollingWorkspace(srcRow))
        return null;

    if (srcCol.windows.length > 1) {
        const slot = delta < 0 ? columnIndex : columnIndex + 1;
        return planDrop(rows, source, { workspaceId: srcRow.id, kind: "columnGap", slot });
    }

    let neighbor = columnIndex + delta;
    while (neighbor >= 0 && neighbor < srcRow.columns.length && srcRow.columns[neighbor].floating)
        neighbor += delta;
    if (neighbor < 0 || neighbor >= srcRow.columns.length)
        return null;
    const slot = delta < 0 ? neighbor : neighbor + 1;
    return planDrop(rows, source, { workspaceId: srcRow.id, kind: "columnGap", slot });
}

function planKeyboardMoveToWorkspace(rows, allWorkspaces, monitorId, rowIndex, columnIndex, windowIndex, targetWorkspaceId) {
    const source = selectedSource(rows, rowIndex, columnIndex, windowIndex);
    if (!source || !Number.isInteger(targetWorkspaceId) || targetWorkspaceId <= 0 || targetWorkspaceId === source.workspaceId)
        return null;
    const existing = Array.isArray(allWorkspaces)
        ? allWorkspaces.find(workspace => workspace?.id === targetWorkspaceId)
        : null;
    if (existing && Number.isInteger(existing.monitorID) && existing.monitorID !== monitorId)
        return null;
    const hasRow = rows.some(row => row.id === targetWorkspaceId);
    return planDrop(rows, source, {
        workspaceId: targetWorkspaceId,
        workspaceName: String(targetWorkspaceId),
        kind: hasRow ? "workspace" : "newWorkspace",
        slot: hasRow ? -1 : 0
    });
}

function buildMoveLua(plan) {
    if (!plan) return null;
    const address = addressKey(plan.address);
    if (!address) return null;
    const addrLiteral = luaString("address:0x" + address);
    if (!addrLiteral) return null;

    const lines = [
        "local function tiled_cols(ws)",
        "  local wins = {}",
        "  for _, w in ipairs(ws:get_windows()) do",
        "    if w.mapped and not w.hidden and not w.pinned and not w.floating then wins[#wins + 1] = w end",
        "  end",
        "  table.sort(wins, function(a, b)",
        "    if a.at.x ~= b.at.x then return a.at.x < b.at.x end",
        "    return a.at.y < b.at.y",
        "  end)",
        "  local cols, by_x = {}, {}",
        "  for _, w in ipairs(wins) do",
        "    local col = by_x[w.at.x]",
        "    if not col then",
        "      col = {}",
        "      cols[#cols + 1] = col",
        "      by_x[w.at.x] = col",
        "    end",
        "    col[#col + 1] = w",
        "  end",
        "  return cols",
        "end",
        "local function find_pos(cols, addr)",
        "  for ci, col in ipairs(cols) do",
        "    for wi, w in ipairs(col) do",
        "      if string.lower(w.address) == addr then return ci - 1, wi - 1 end",
        "    end",
        "  end",
        "  return nil, nil",
        "end",
        "local function move_col_to(ws, addr, target_col)",
        "  local cols = tiled_cols(ws)",
        "  local cur = find_pos(cols, addr)",
        "  if not cur or #cols < 2 then return end",
        "  local clamped = math.max(0, math.min(target_col, #cols - 1))",
        "  local steps = math.abs(clamped - cur)",
        "  if steps == 0 then return end",
        '  local dir = clamped > cur and "r" or "l"',
        "  for _ = 1, steps do",
        '    hl.dispatch(hl.dsp.layout("swapcol " .. dir))',
        "  end",
        "end",
        "local function focus_verified(addr_literal, addr_lower)",
        "  hl.dispatch(hl.dsp.focus({ window = addr_literal }))",
        "  local fw = hl.get_active_window()",
        '  if not fw or string.lower(fw.address) ~= addr_lower then result = "focus-blocked"; return false end',
        "  return true",
        "end",
        "local target_addr = " + luaString("0x" + address),
        "local win = hl.get_window(" + addrLiteral + ")",
        'if not win then error("missing-window") end',
        "local orig_win = hl.get_active_window()",
        "local orig_win_addr = orig_win and string.lower(orig_win.address) or nil",
        "local orig_ws = hl.get_active_workspace()",
        "local orig_ws_id = orig_ws and orig_ws.id or nil",
        "local orig_ws_name = orig_ws and orig_ws.name or nil",
        "local orig_ws_special = orig_ws and orig_ws.special or false",
        "local orig_cursor = hl.get_cursor_pos()",
        'local orig_anim = hl.get_config("animations.enabled")',
        'local orig_warp = hl.get_config("cursor.warp_on_change_workspace")',
        'local orig_wrap = hl.get_config("scrolling.wrap_swapcol")',
        "local override_cfg, restore_cfg = {}, {}",
        "if orig_anim ~= nil then override_cfg.animations = { enabled = false }; restore_cfg.animations = { enabled = orig_anim } end",
        "if orig_warp ~= nil then override_cfg.cursor = { warp_on_change_workspace = 0 }; restore_cfg.cursor = { warp_on_change_workspace = orig_warp } end",
        "if orig_wrap ~= nil then override_cfg.scrolling = { wrap_swapcol = false }; restore_cfg.scrolling = { wrap_swapcol = orig_wrap } end",
        "local did_focus = false",
        'local result = "ok"',
        "local ok, err = pcall(function()",
        "  if next(override_cfg) ~= nil then hl.config(override_cfg) end"
    ];

    if (plan.type === "moveWorkspace") {
        const selectorLiteral = luaString(plan.workspaceSelector);
        if (!selectorLiteral) return null;
        if (!Number.isInteger(plan.toWorkspaceId) || plan.toWorkspaceId === 0) return null;
        const wsLookup = plan.toWorkspaceId > 0 ? String(plan.toWorkspaceId) : selectorLiteral;
        lines.push("  local dst_ws = hl.get_workspace(" + wsLookup + ")");
        lines.push("  if dst_ws and dst_ws.monitor and win.monitor and dst_ws.monitor.id ~= win.monitor.id then");
        lines.push('    result = "cross-monitor"');
        lines.push("    return");
        lines.push("  end");
        lines.push("  hl.dispatch(hl.dsp.window.move({ workspace = " + selectorLiteral + ", follow = false, window = " + addrLiteral + " }))");
        if (Number.isInteger(plan.targetTiledSlot) && plan.targetTiledSlot >= 0) {
            lines.push('  local sdir = hl.get_config("scrolling.direction")');
            lines.push("  hl.exec_scheduled_prop_refresh_immediately()");
            lines.push("  dst_ws = hl.get_workspace(" + wsLookup + ")");
            lines.push('  if dst_ws and dst_ws.tiled_layout == "scrolling" and sdir ~= "up" and sdir ~= "down" then');
            lines.push("    local cols = tiled_cols(dst_ws)");
            lines.push("    local cur = find_pos(cols, target_addr)");
            lines.push("    if cur and #cols > 1 and math.max(0, math.min(" + plan.targetTiledSlot + ", #cols - 1)) ~= cur then");
            lines.push("      did_focus = true");
            lines.push("      if focus_verified(" + addrLiteral + ", target_addr) then");
            lines.push("        move_col_to(dst_ws, target_addr, " + plan.targetTiledSlot + ")");
            lines.push("      end");
            lines.push("    end");
            lines.push("  end");
        }
    } else if (plan.type === "moveColumn" || plan.type === "promoteAndMoveColumn") {
        if (!Number.isInteger(plan.toTiledColumn) || plan.toTiledColumn < 0) return null;
        lines.push("  local ws = win.workspace");
        lines.push('  local sdir = hl.get_config("scrolling.direction")');
        lines.push('  if not ws or ws.tiled_layout ~= "scrolling" or sdir == "up" or sdir == "down" then result = "not-scrolling"; return end');
        lines.push("  did_focus = true");
        lines.push("  if not focus_verified(" + addrLiteral + ", target_addr) then return end");
        if (plan.type === "promoteAndMoveColumn") {
            lines.push('  hl.dispatch(hl.dsp.layout("promote"))');
            lines.push("  hl.exec_scheduled_prop_refresh_immediately()");
        }
        lines.push("  move_col_to(ws, target_addr, " + plan.toTiledColumn + ")");
    } else if (plan.type === "reorderInColumn") {
        if (!Number.isInteger(plan.toWindow) || plan.toWindow < 0) return null;
        lines.push("  local ws = win.workspace");
        lines.push('  local sdir = hl.get_config("scrolling.direction")');
        lines.push('  if not ws or ws.tiled_layout ~= "scrolling" or sdir == "up" or sdir == "down" then result = "not-scrolling"; return end');
        lines.push("  local cols = tiled_cols(ws)");
        lines.push("  local ci, wi = find_pos(cols, target_addr)");
        lines.push("  if not ci or not wi or #cols[ci + 1] < 2 then return end");
        lines.push("  local target_wi = math.max(0, math.min(" + plan.toWindow + ", #cols[ci + 1] - 1))");
        lines.push("  local steps = math.abs(target_wi - wi)");
        lines.push("  if steps == 0 then return end");
        lines.push('  local dir = target_wi > wi and "d" or "u"');
        lines.push("  did_focus = true");
        lines.push("  if not focus_verified(" + addrLiteral + ", target_addr) then return end");
        lines.push("  for _ = 1, steps do");
        lines.push("    hl.dispatch(hl.dsp.window.swap({ direction = dir }))");
        lines.push("  end");
    } else {
        return null;
    }

    lines.push("  if did_focus then");
    lines.push('    local cur_orig = orig_win_addr and orig_win_addr ~= target_addr and hl.get_window("address:" .. orig_win_addr) or nil');
    lines.push("    if cur_orig and cur_orig.mapped and orig_ws_id ~= nil and cur_orig.workspace and cur_orig.workspace.id == orig_ws_id then");
    lines.push('      hl.dispatch(hl.dsp.focus({ window = "address:" .. orig_win_addr }))');
    lines.push("    elseif orig_ws_id and orig_ws_id > 0 then");
    lines.push("      hl.dispatch(hl.dsp.focus({ workspace = tostring(orig_ws_id) }))");
    lines.push('    elseif orig_ws_name and orig_ws_name ~= "" and not orig_ws_special then');
    lines.push('      hl.dispatch(hl.dsp.focus({ workspace = "name:" .. orig_ws_name }))');
    lines.push("    end");
    lines.push("    if orig_cursor then");
    lines.push("      hl.dispatch(hl.dsp.cursor.move({ x = math.floor(orig_cursor.x), y = math.floor(orig_cursor.y) }))");
    lines.push("    end");
    lines.push("  end");
    lines.push("end)");
    lines.push("if next(restore_cfg) ~= nil then pcall(function() hl.config(restore_cfg) end) end");
    lines.push('if not ok then error("error:" .. tostring(err)) end');
    lines.push('if result ~= "ok" then error(result) end');
    lines.push("return result");
    return lines.join("\n");
}
