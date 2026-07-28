# Nibble

A tiny macOS app showing battery levels of connected Bluetooth devices —
AirPods (pods + case), Magic Mouse, keyboards, etc. — as both a floating
desktop widget and a menubar item.

## Menubar

- Shows a compact summary per device (e.g. `🎧100  🖱️17`, red at ≤20%),
  or an idle icon when nothing is connected.
- Click it for a dark stats panel with one card per device: big percentage,
  per-component rows (Left / Right / Case) or a level bar for single-battery
  devices.
- The `⋯` menu in the panel has: Show Widget (toggles the floating widget,
  persisted), Widget Transparency (None / Translucent / Full, persisted),
  Refresh, Open at Startup, Quit.

## Floating widget

- Small translucent, blurred, rounded panel that floats above other windows
  and is visible on all Spaces (including full-screen apps).
- One battery ring per item: earbuds show the lower of left/right, the charging
  case gets its own ring, single-battery devices (mouse, keyboard) get one ring.
  Rings are green / orange (≤50%) / red (≤20%), with an SF Symbol device icon
  in the middle and the percentage below. Hover for the device name.
- Drag anywhere on the widget to move it; the position is remembered.
  Defaults to the top-right corner under the menubar.
- Right-click for: last-updated time, Refresh Now, Transparency, Open at
  Startup, Quit.
- Transparency levels: None (solid background), Translucent (frosted blur,
  the default), Full (invisible background — only the rings and labels show;
  drag by the rings to move it).

Both surfaces share one poller: `system_profiler SPBluetoothDataType -json`
every 30 seconds on a background queue (the tool takes a second or two),
refreshed immediately when the menubar panel opens.

Note: the AirPods case level only appears while the case is open / recently
active — that's a limitation of what macOS reports, not of the app.

## Build & run

```sh
make          # builds build/Nibble.app
make run      # builds and opens it
make install  # copies to /Applications (needed for Launch at Login)
make clean
```

Requires macOS 13+ and Xcode command line tools (`swiftc`). No dependencies,
no Xcode project — AppKit + SwiftUI compiled by the Makefile into a proper
`.app` bundle (LSUIElement, ad-hoc signed).

## Launch at Login

Use "Launch at Login" in the right-click menu. It uses `SMAppService`, which
requires the app to run from a stable bundle location — run `make install`
first and launch it from /Applications.

## Layout

- `Sources/main.swift` — app entry point (accessory activation policy)
- `Sources/StatusItemController.swift` — menubar item + dark stats popover
- `Sources/MenuPanelView.swift` — SwiftUI device cards + ⋯ menu
- `Sources/FloatingPanelController.swift` — borderless non-activating NSPanel,
  behind-window blur with rounded mask, sizing, position + visibility persistence
- `Sources/WidgetView.swift` — SwiftUI rings + context menu
- `Sources/BatteryViewModel.swift` — polling model, device → ring mapping
- `Sources/BluetoothBatteryMonitor.swift` — system_profiler + JSON parsing
- `Sources/LaunchAtLogin.swift` — SMAppService helper
- `Resources/Info.plist`, `Resources/logo.svg` (vector master), `Makefile`
- `tools/makeicon.swift` — renders the Twin Rings app icon (concentric
  battery gauges; outer ring only at small sizes) into `build/AppIcon.icns`
  (run automatically by `make`)
