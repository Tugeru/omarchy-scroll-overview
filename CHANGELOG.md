# Changelog

## [Unreleased]

### Added

- Live window previews in the overview. The active workspace opens centered, and scrolling moves between workspaces without shrinking the previews.
- A reusable viewer for the `run-overview --toggle` shortcut. It reopens in about 90 ms instead of about 395 ms, releases captures when closed, and exits after 45 seconds idle.

### Fixed

- The workspace scrollbar can be dragged where a window tile reaches the right edge.
- `run-overview` resolves a relative `OMARCHY_PATH` before creating its module symlinks.
- The overview waits for the window opacity setting instead of briefly showing the default transparent style on open.

## [0.2.0] - 2026-12-21

### Added

- Drag windows into empty workspaces directly from the overview. If Workspace 4 is empty between Workspaces 3 and 5, **Drop here for Workspace 4** appears between them while you drag.
- Reorder columns and stacked windows by dragging. Use **Super+Shift+A/D** to move a window left or right, or **Super+Shift+0–9** to send it to another workspace on the current monitor.
- The overview now follows Omarchy’s **Opaque**, **Transparent**, and **Glassy** window opacity presets.

### Fixed

- Clicking a window in the overview now focuses it reliably.
- Drag reordering works when Hyprland needs to change focus to complete the move.

[0.2.0]: https://github.com/Tugeru/omarchy-scroll-overview/compare/v0.1.0...v0.2.0
