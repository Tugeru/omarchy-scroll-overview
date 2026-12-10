# Scroll Overview

A keyboard-first overview for Omarchy’s Hyprland **scrolling** layout. Zoom out on the focused monitor to see a row for each workspace and move through its columns, including windows beyond the desktop viewport.

![Scroll Overview showing three workspaces with terminal previews and an offscreen window tile](preview.png)

## Install

Requires Omarchy 4.6+, Quickshell 0.3.2+, and Hyprland with Lua configuration. The initial release targets Hyprland 0.57.2.

```sh
omarchy plugin add https://github.com/Tugeru/omarchy-scroll-overview.git --enable
```

Choose a free hotkey in `~/.config/hypr/bindings.lua`. The following example uses Super+F9. Keep `dont_inhibit` so the same hotkey can close the overview while it has keyboard focus.

```lua
o.bind("SUPER + F9", "Scroll Overview", { panel = "tugeru.scroll-overview" }, { dont_inhibit = true })
```

Run `hyprctl reload` and `hyprctl configerrors` after saving. You can also toggle the overview from a terminal with `omarchy-shell shell toggle tugeru.scroll-overview`.

## Controls

| Key | Action |
| --- | --- |
| Super+A / Super+D or Left / Right | Select the preceding or following column |
| Up / Down | Select a stacked window or move to the neighboring workspace row |
| Super+1–9 / Super+0 | Select workspace 1–9 / workspace 10 if shown |
| Enter or click a window | Go to the window |
| Esc or the toggle hotkey | Close the overview |

You can pan long rows with a horizontal scroll or drag. The plugin shows populated regular workspaces on the focused monitor and includes its active workspace when empty. It takes still previews on demand and keeps them in memory until they leave view or the overview closes. Hyprland can decline a capture for windows outside the viewport or on inactive workspaces. Those windows still appear in order with an icon and title, and you can jump directly to them.

To open with icon tiles only, use `omarchy-shell shell toggle tugeru.scroll-overview '{"previews":false}'` as the command in your binding.

## Verify a checkout

```sh
omarchy plugin validate .
node --test tests/model.test.cjs
```

## Remove

Delete the binding you added, then run `omarchy plugin remove tugeru.scroll-overview` and `hyprctl reload`.
