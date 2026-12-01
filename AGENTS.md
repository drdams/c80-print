# C80 Print

iOS app (SwiftUI, also built for Mac Catalyst) plus a share extension that prints PDFs and images on a ByteCintia C80 A4 thermal printer over Bluetooth LE.

- The Xcode project is generated: edit `project.yml`, then run `xcodegen generate`.
- `Shared/` is compiled into both the app and the share extension.
- The printer protocol comes from the A80 notes in https://github.com/BrentIO/a80-airprint-bridge (`PROTOCOL.md`): same maker and same BLE bridge as the C80. Write to `FF02`, replies on `FF01`, one credit per packet on `FF03`.
- The simulator has no Bluetooth: printing can only be tested on a real iPhone or the Mac Catalyst build.
- Mac-only sandbox entitlements (Bluetooth, user-selected files) live in `Mac.entitlements`.
