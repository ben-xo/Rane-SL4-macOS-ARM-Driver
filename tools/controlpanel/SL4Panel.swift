// SL4Panel.swift — the Rane SL 4's part of its Control Panel: what the box is, and its own rows. The rest of the app,
// the same in every Rane driver, is tools/controlpanel/RanePanel.swift.

import SwiftUI

/// Written by hand, until it is built from the driver's model rows: it must match the driver (plugin/SL4Device.m: its model
/// row, MODEL_ROWS, for the first product ID and the full name; VID; the device's name and UID; the 'sl4' properties;
/// NDECKS, DECK_BASE and DECK_STRIDE for the thru notes; NCH; RATES), tools/sl4panel.m (SL4_PRODUCT_ID_ALT, the second
/// product ID), tools/device.sh (APP_NAME, DRIVER_PATH) and the plug-in's Info.plist (its bundle ID). controlpaneltest
/// compares them (driver-facts.m). The newest firmware, the loader's text and the notices are the panel's own.
let thisBox = BoxModel(
    name: "SL 4", fullName: "Rane SL 4",
    deviceUID: "com.rane.sl4.hal.device", pluginBundleID: "io.github.pepeleedj.sl4device",
    driverBundlePath: "/Library/Audio/Plug-Ins/HAL/SL4Device.driver", propertyPrefix: "sl4",
    // 0x000F, running its firmware or its firmware updater; 0x0010, the same box after HID command 0x1a until it is
    // power-cycled (the driver doesn't open it under that ID).
    vendorID: 0x1cc5, productIDs: [0x000F, 0x0010],
    // 1.02, the firmware in Rane's last driver (SL4Api 2.0.1f1).
    latestFirmware: (major: 1, minor: 2),
    // Its firmware updater runs instead of the firmware while an update is in progress, and at power-up when the firmware
    // fails its checksum: a box there passes no audio until its firmware is written again.
    loaderTitle: "The SL 4 is in its firmware updater",
    loaderText: "The SL 4 started in its firmware updater and passes no audio until its firmware is written again.",
    // The decks as the box marks them: deck n is channels 2n-1/2n, for inputs and outputs alike, its thru note 0x5C + n - 1
    // (docs/SL4-COMMANDS.md).
    decks: [BoxModel.Deck(name: "Deck 1 (1/2)", called: "deck 1", thruNote: 0x5C),
            BoxModel.Deck(name: "Deck 2 (3/4)", called: "deck 2", thruNote: 0x5D),
            BoxModel.Deck(name: "Deck 3 (5/6)", called: "deck 3", thruNote: 0x5E),
            BoxModel.Deck(name: "Deck 4 (7/8)", called: "deck 4", thruNote: 0x5F)],
    // Channels 9/10, metered, with no thru.
    otherPairs: ["Aux (9/10)"],
    // Its PHONO / CD switches are not reported to the computer.
    phonoSwitches: 0,
    // Set with the SAMPLE RATE switch on the box; the driver follows it.
    rates: [48000, 96000], rateSetOnBox: true,
    // Two USB ports, a computer on each; the power supply reported (note 0x60); its firmware update not yet proven on an
    // SL 4, so not offered.
    usbPorts: 2, reportsPower: true, flasherProven: false,
    // The rate set on the box (report 0x4B: the new rate in bytes 5-7, 24-bit big-endian).
    reportNotice: { r in
        r.count >= 8 && r[0] == 0x4B
            ? "The SL 4's sample rate was changed on the box, to \(rateName(Int(r[5]) << 16 | Int(r[6]) << 8 | Int(r[7])))."
            : nil
    })

extension PanelView {
    /// The SL 4 has no row of its own in the Decks section: it doesn't report its PHONO / CD switches.
    static func boxDeckRows(_ box: BoxState) -> some View { EmptyView() }
    /// The end of the Decks section's footer.
    static let decksFooterNote = "With a computer on each of the SL 4's USB ports, the decks stay as the DJs set them. Aux has no thru. The PHONO / CD switches on the box are not reported to the computer."
}
