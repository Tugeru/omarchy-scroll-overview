# Changelog

## [0.3.0] - 2026-12-29

### Added

- Larger live window previews in the overview. The active workspace opens centered, stacked windows preserve proportional heights, titles show on hover for live previews, and scrolling moves between workspaces without shrinking the previews.
- Isolated overview captures in a separate Quickshell process so Hyprland screencopy disconnects cannot take down the Omarchy shell.
- A `run-overview` launcher script (`--icons`, `--toggle`, `--payload JSON`). With `--toggle`, the viewer stays ready for 45 seconds after closing, reopens in about 90 ms instead of about 395 ms, and releases captures immediately on close.
- Adaptive live preview refresh rates (up to 30 fps for the selected tile, slower for surrounding and inactive workspaces) and automatic capture release for offscreen tiles.

### Fixed

- The workspace scrollbar can be dragged where a window tile reaches the right edge.
- `run-overview` resolves a relative `OMARCHY_PATH` before creating its module symlinks and rejects `--payload` without a value.
- The overview waits for the window opacity setting instead of briefly showing the default transparent style on fresh opens (with a cached style for warm reopens and a 2-second failsafe).
- Stacked column sizing handles Qt 6 `V4Sequence` window lists and empty inputs in `previewColumnSize`.

## [0.2.0] - 2026-12-21

### Added

- Drag windows into empty workspaces directly from the overview. If Workspace 4 is empty between Workspaces 3 and 5, **Drop here for Workspace 4** appears between them while you drag.
- Reorder columns and stacked windows by dragging. Use **Super+Shift+A/D** to move a window left or right, or **Super+Shift+0–9** to send it to another workspace on the current monitor.
- The overview now follows Omarchy’s **Opaque**, **Transparent**, and **Glassy** window opacity presets.

### Fixed

- Clicking a window in the overview now focuses it reliably.
- Drag reordering works when Hyprland needs to change focus to complete the move.

[0.3.0]: https://github.com/Tugeru/omarchy-scroll-overview/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/Tugeru/omarchy-scroll-overview/compare/v0.1.0...v0.2.0
