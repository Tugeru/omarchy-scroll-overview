# Scroll Overview

A keyboard-first overview for Omarchy’s Hyprland **scrolling** layout. Browse live window previews in a vertical stack of workspaces and jump directly to a window, including windows beyond the desktop viewport.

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

The overview opens centered on the active workspace. Scroll up or down to browse workspace rows. The previews stay the same size as more workspaces open. Use horizontal scrolling, Shift+wheel, or drag empty row space to pan a long row. Previews follow the dimensions of the original windows, including uneven stacks.

Dragging a window past a short threshold picks it up. Drop between columns to reorder, drag vertically inside a stack to reorder its windows, or drag a stacked window out to promote it into a new column. Drop onto another workspace to move the window there.

The plugin shows populated regular workspaces on the focused monitor and includes its active workspace when empty. It streams the windows visible in the overview and releases their capture when they scroll out of view or the overview closes. Video plays in the preview as long as Hyprland and the app are delivering new frames. If capture is unavailable, for example when a window is fully off-screen in the compositor, its icon and title remain available for navigation. A separate Quickshell process hosts the overview so a Hyprland capture disconnect closes only the overview.

While dragging, drop boxes appear for empty numbered workspaces between visible rows and for the first remaining free workspace at the bottom.

To open with icon tiles only, use `omarchy-shell shell toggle tugeru.scroll-overview '{"previews":false}'` as the command in your binding.

Scroll Overview follows **Appearance → Windows → Window Opacity**. Opaque hides the desktop behind the overview, Transparent shows it through a tint, and Glassy adds blur when enabled by Hyprland. The overview reads the preset when opened and updates if Hyprland reloads while it is open.

## Try a local checkout

From the checkout, run the following in an Omarchy terminal while a video or another animated window is open. This launches the checkout in a separate Quickshell instance and exits when you dismiss it. Pass `--icons` to try the fallback layout.

```sh
./run-overview
```

For a Hyprland test shortcut, bind the full path to `run-overview` with `--toggle` and keep `dont_inhibit = true` so the same key closes the overview.

The shortcut keeps the isolated viewer ready for 45 seconds after closing. It releases the overlay and window captures immediately, then exits if you leave it idle. The selected preview updates up to 30 times per second, and surrounding previews update less often.

## Verify a checkout

```sh
omarchy plugin validate .
node --test tests/model.test.cjs
```

## Remove

Delete the line you added, then run `omarchy plugin remove tugeru.scroll-overview` and `hyprctl reload`. Removing the `o.rebind` line restores Omarchy’s default Super+Tab action.
