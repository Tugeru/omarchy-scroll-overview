function addressKey(value) {
    const address = String(value || "").toLowerCase().replace(/^0x/, "");
    return /^[0-9a-f]+$/.test(address) ? address : "";
}

function isRegularWorkspace(id, name) {
    return Number.isInteger(id) && id !== 0 && name !== "special" && !String(name || "").startsWith("special:");
}

function workspaceRows(clients, monitorId, activeWorkspace) {
    const workspaces = new Map();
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
        const width = client.size?.[0] || 1;
        const height = client.size?.[1] || 1;
        workspaces.get(workspace.id).windows.push({
            address,
            title: String(client.title || "").slice(0, 512),
            appId: String(client.class || "").slice(0, 256),
            x: client.at?.[0] || 0,
            y: client.at?.[1] || 0,
            ratio: width / height,
            floating: !!client.floating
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
                column = { windows: [] };
                columns.push(column);
                if (!window.floating) tiledAtX.set(window.x, column);
            }
            column.windows.push(window);
        }
        return { id: workspace.id, name: workspace.name, columns };
    });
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
        return { backdropAlpha: 0.75, workspaceAlpha: 0.22, blur: true };
    default:
        return { backdropAlpha: 0.86, workspaceAlpha: 0.22, blur: false };
    }
}
