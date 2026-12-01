# C80 Print

iPhone app to print shipping labels and other PDFs on a ByteCintia C80 A4 thermal printer over Bluetooth, straight from the iOS share sheet. No vendor app, no account.

On Vinted or Leboncoin: open the shipping label PDF, tap Share, pick **C80 Print**, tap **Imprimer**.

## Features

- Share extension for PDFs and images, with an exact 1-bit preview of what will print
- Finds the printer automatically (Bluetooth name `C80_XXXX_LE`)
- Darkness setting (light, medium, dark)
- Auto-rotates landscape pages, optional trimming of the blank space at the bottom of the page
- Reports an open cover or missing paper, and shows the battery level after printing
- In-app file picker and an A4 test page with rulers to check alignment

## Requirements

- iPhone on iOS 17 or later, with Developer Mode enabled (Settings > Privacy & Security > Developer Mode)
- Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- An Apple developer account (with a free account the app expires after 7 days)

## Build and install

```sh
xcodegen generate
open C80Print.xcodeproj
```

Set your own team in `project.yml` (`DEVELOPMENT_TEAM`) if you are not building with mine, select your iPhone and run.

On first use:

1. Disconnect the vendor app (SharpFox) from the printer: it accepts only one Bluetooth connection at a time.
2. Open C80 Print, print the test page and allow Bluetooth access. The border should print whole.
3. If C80 Print is missing from the share sheet, scroll the app row to **More** and enable it.

The simulator has no Bluetooth, so printing can only be tested on a real iPhone.

## How it works

Each page is rendered at 203 dpi to the 1664-dot print head width, thresholded to 1 bit and sent as ESC/POS `GS v 0` bands inside the printer's `10 FF` job commands.

Over Bluetooth LE, data is written to `FF02` (service `FF00`) without response. The printer grants one credit per 244-byte packet on `FF03` and answers status queries on `FF01`. Sending only when a credit is available keeps the printer buffer from overflowing.

The protocol comes from the reverse-engineering notes of [BrentIO/a80-airprint-bridge](https://github.com/BrentIO/a80-airprint-bridge). The A80 is made by the same manufacturer as the C80 and uses the same Bluetooth bridge chip.

## Project layout

```
App/             main app: home screen, file picker, test page
ShareExtension/  share sheet entry point
Shared/          printer protocol, Bluetooth client, PDF rendering, print screen
project.yml      XcodeGen spec (the .xcodeproj is generated from it)
```

## Status

Tested on one C80 with Vinted shipping labels. Other printers from the same family (A80, D80...) probably work with a different Bluetooth name prefix in `Shared/C80Printer.swift`, but this is untested.

Not affiliated with ByteCintia, SharpFox or the printer manufacturer.
