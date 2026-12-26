// SL4Panel.swift — the Rane SL 4's part of its Control Panel: what the box is, and its own rows. The rest of the app,
// the same in every Rane driver, is tools/controlpanel/RanePanel.swift.

import SwiftUI

/// From the driver's model row (plugin/SL4Models.h, through SL4Panel-Bridging.h), with the driver's own names, which
/// tools/device.sh (APP_NAME, DRIVER_PATH, REPO) and the plug-in's Info.plist (its bundle ID) also hold, and the panel's wording.
/// controlpaneltest compares the result with what the driver serves (driver-facts.m).
let boxModels = (0..<rane_model_count()).map { i in
    BoxModel(
        rane_model_at(i).pointee, family: "SL 4",
        driverID: String(cString: kDriverID), pluginBundleID: "io.github.pepeleedj.sl4device",
        driverBundlePath: "/Library/Audio/Plug-Ins/HAL/SL4Device.driver", propertyPrefix: "sl4",
        projectPage: URL(string: "https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver")!, vendorID: Int(SL4_VID),
        // Its firmware updater runs instead of the firmware while an update is in progress, and at power-up when the firmware
        // fails its checksum: a box there passes no audio until its firmware is written again.
        loaderTitle: "The SL 4 is in its firmware updater",
        loaderText: "The SL 4 started in its firmware updater and passes no audio until its firmware is written again.",
        // The rate set on the box (report 0x4B: the new rate in bytes 5-7, 24-bit big-endian).
        reportNotice: { r in
            r.count >= 8 && r[0] == 0x4B
                ? "The SL 4's sample rate was changed on the box, to \(rateName(Int(r[5]) << 16 | Int(r[6]) << 8 | Int(r[7])))."
                : nil
        })
}

extension PanelView {
    /// The SL 4's own section: its Decks, the thru switches alone (it doesn't report its PHONO / CD switches).
    func boxSections(_ box: BoxState) -> some View {
        decksSection(box, footer: "With a computer on each of the SL 4's USB ports, the decks stay as the DJs set them. Aux has no thru. The PHONO / CD switches on the box are not reported to the computer.") {}
    }
}
