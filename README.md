# Scroll Overview

A keyboard-first overview for Omarchy’s Hyprland **scrolling** layout. Zoom out to see your workspaces and jump directly to a window, including windows beyond the desktop viewport.

I built Scroll Overview because I wanted Niri’s zoomed-out workspace view for my Omarchy setup and couldn’t find it among the built-in tools. [Niri Overview](https://niri-wm.github.io/niri/Overview.html)

![Scroll Overview showing the open apps across my Omarchy workspaces](preview.png)

## Install

Requires Omarchy 4.6+, Quickshell 0.3.2+, and Hyprland with Lua configuration. The initial release targets Hyprland 0.57.2.

```sh
omarchy plugin add https://github.com/Tugeru/omarchy-scroll-overview.git --enable
```

### Set the shortcut

Add this line to `~/.config/hypr/bindings.lua`. **Super+Tab** is the recommended shortcut. Omarchy normally uses it for **Next workspace**, so this line replaces that binding.

```lua
o.rebind("SUPER + TAB", "Scroll Overview", { panel = "tugeru.scroll-overview" }, { dont_inhibit = true })
```

Run `hyprctl reload` and `hyprctl configerrors` after saving. Press **Super+Tab** to open or close the overview. If you prefer to keep **Next workspace** on Super+Tab, use `o.bind` with a free shortcut. Keep `dont_inhibit = true` so the shortcut can also close the overview.

You can toggle the overview from a terminal with `omarchy-shell shell toggle tugeru.scroll-overview`.

## Controls

| Key | Action |
| --- | --- |
| Super+A / Super+D or Left / Right | Select the preceding or following column |
| Up / Down | Select a stacked window or move to the neighboring workspace row |
| Super+Shift+A / Super+Shift+D | Move the selected window left or right within the same workspace (promotes out of a stack; stops at edges) |
| Super+1–9 / Super+0 | Select workspace 1–9 / workspace 10 if shown (per-monitor block) |
| Super+Shift+1–9 / Super+Shift+0 | Move the selected window to workspace 1–9 / workspace 10 (creates it if empty) and keep following it in the overview |
| Enter or click a window | Go to the window |
| Drag a window | Reorder it in its workspace, promote it out of a stack into its own column, or move it to another workspace by dropping onto a row or drop box |
| Esc or the toggle hotkey | Cancel an active drag, or close the overview |

You can pan long rows with a horizontal scroll or by dragging empty row space. Dragging a window past a short threshold picks it up instead; dropping it between columns in the same workspace keeps the order of the columns between the source and target, dragging a stacked window vertically inside its column reorders that stack, dragging a stacked window out to a gap promotes it into its own column, and dragging to another workspace creates a new column there at the dropped position. The plugin shows populated regular workspaces on the focused monitor and includes its active workspace when empty. It takes still previews on demand and keeps them in memory until they leave view or the overview closes. Hyprland can decline a capture for windows outside the viewport or on inactive workspaces. Those windows still appear in order with an icon and title, and you can jump directly to them.

While dragging, drop boxes appear for empty numbered workspaces between visible rows and for the first remaining free workspace at the bottom.

To open with icon tiles only, use `omarchy-shell shell toggle tugeru.scroll-overview '{"previews":false}'` as the command in your binding.

Scroll Overview follows **Appearance → Windows → Window Opacity**. Opaque hides the desktop behind the overview, Transparent shows it through a tint, and Glassy adds blur when enabled by Hyprland. The overview reads the preset when opened and updates if Hyprland reloads while it is open.

## Verify a checkout

```sh
omarchy plugin validate .
node --test tests/model.test.cjs
```

## Remove

Delete the line you added, then run `omarchy plugin remove tugeru.scroll-overview` and `hyprctl reload`. Removing the `o.rebind` line restores Omarchy’s default Super+Tab action.
