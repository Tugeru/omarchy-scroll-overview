# Scroll Overview

A keyboard-first overview for Omarchy's Hyprland scrolling layout. Scroll through workspaces, preview open windows, and jump to windows beyond the edge of the screen. The workspace layout is based on [Niri's overview](https://niri-wm.github.io/niri/Overview.html).

![Scroll Overview with three workspace rows. The centered row shows T3 Code, a terminal, and a file manager tile.](preview.png)

## Install

Use Omarchy 4.6 or later, Quickshell 0.3.2 or later, and Hyprland with Lua configuration. The plugin targets Hyprland 0.57.2.

```sh
omarchy plugin add https://github.com/Tugeru/omarchy-scroll-overview.git --enable
```

### Set the shortcut

To use **Super+Tab**, add the following binding to `~/.config/hypr/bindings.lua`. The binding replaces Omarchy's **Next workspace** shortcut.

```lua
o.rebind("SUPER + TAB", "Scroll Overview", { panel = "tugeru.scroll-overview" }, { dont_inhibit = true })
```

If you want to keep **Next workspace** on **Super+Tab**, use `o.bind` with a free shortcut. Keep `dont_inhibit = true` so the same shortcut can close the overview.

Save the file and reload Hyprland. Check for configuration errors before you try the shortcut.

```sh
hyprctl reload
hyprctl configerrors
```

## Browse workspaces

Press **Super+Tab** or run `omarchy-shell shell toggle tugeru.scroll-overview`. The overview centers the active workspace and shows the regular workspaces with open windows on the focused monitor.

Scroll up or down to browse workspaces. To pan a long row, scroll horizontally, hold **Shift** while you scroll, or drag empty row space. Window previews keep their size as you add workspaces. Workspace rows follow the layout of your windows, including stacks with unequal heights.

| To | Use |
| --- | --- |
| Select the previous or next column | Left or Right, or Super+A or Super+D |
| Select another window in a stack or move to an adjacent workspace row | Up or Down |
| Select a numbered workspace on the focused monitor | Super with a digit. Use 0 for workspace 10 in the monitor's block. |
| Focus a window | Enter or click the window |
| Cancel a drag or close the overview | Esc or the overview shortcut |

## Move windows

To reorder columns, press **Super+Shift+A** or **Super+Shift+D**, or drag the window between columns. To reorder a stack, drag a window up or down within it. Drag a stacked window out of the stack to give it its own column.

To send a window to another workspace, drop it on that row or press **Super+Shift** with a workspace digit. Use **0** for workspace 10 in the monitor's block. If the target workspace is empty, the shortcut creates it. The overview follows the moved window.

During a drag, drop boxes mark empty numbered workspaces between visible rows. The last drop box represents the first remaining free workspace in the monitor's block.

## Use icon tiles

If Hyprland can't capture a window, Scroll Overview shows its icon and title. This can happen when the window is fully off-screen. To open with icon tiles for every window, use the following command in your binding.

```sh
omarchy-shell shell toggle tugeru.scroll-overview '{"previews":false}'
```

Scroll Overview follows the **Window Opacity** setting under **Appearance** and **Windows**. **Opaque** hides the desktop. **Transparent** shows it through a tint. **Glassy** adds blur when Hyprland enables it.

## Try a local checkout

Run the following command from the checkout. Press **Esc** to exit. Pass `--icons` to test with icon tiles.

```sh
./run-overview
```

To test a shortcut, bind the full path to `run-overview` with `--toggle`. Set `dont_inhibit = true` so the shortcut can close the overview.

Scroll Overview captures windows while their previews are in view. The selected preview updates up to 30 times per second. Other previews update less often. The `--toggle` command releases captures when you close the overview and keeps the process ready for 45 seconds. A separate Quickshell process keeps capture failures isolated from the Omarchy shell.

## Verify a checkout

```sh
omarchy plugin validate .
node --test tests/model.test.cjs
```

## Remove

Delete the shortcut from `~/.config/hypr/bindings.lua`. Remove the plugin and reload Hyprland.

```sh
omarchy plugin remove tugeru.scroll-overview
hyprctl reload
```
