// test-control-panel.swift — the SL 4's part of controlpaneltest: its stand-in box, and its own checks (its power supply
// row, the rate set on the box). The checks every box shares, and the stand-in driver, are in test-panel-core.swift, which
// test-control-panel.sh builds with this and the app's own source.

import CoreAudio

/// The SL 4 behind the stand-in driver: it reports its power supply by itself (note 0x60), which the driver keeps in its
/// status, and only when it changes, so a box just plugged in hasn't said; it takes Hidi messages (HID 0x41) from the app.
enum BoxStandin {
    static var note60: UInt8 = 0xFF         // 1 the supply in, 0 out, 0xFF not said since it was plugged in
    static var sent = 0                     // commands sent to the box

    /// The box's part of the driver's status: its rate (set on the box), the USB port the Mac is on, the decks on thru,
    /// its power supply as its note 0x60 left it, and its serial number.
    static func status(_ p: inout RaneStatusPacket) {
        p.box_rate = 48000; p.port_a = 2; p.thru = (1, 1, 1, 1)
        p.ext_power = note60 == 1 ? 2 : note60 == 0 ? 1 : 0
        withUnsafeMutableBytes(of: &p.serial) { $0.copyBytes(from: Array("RH.01.00".utf8)) }
    }
    /// A command from the app: its reply (the command echoed, as the box does), or nil where the box doesn't answer. The
    /// app may switch thru, nothing else.
    static func command(_ c: [UInt8]) -> [UInt8]? {
        guard c[0] == 0x41 else { fatalError("sent the box command \(c[0])") }
        sent += 1
        return Standin.answers ? c : nil
    }
    /// Another of the driver's properties: the SL 4's has none the app reads beyond the shared ones.
    static func property(_ s: AudioObjectPropertySelector) -> [UInt8]? { nil }
    /// ... nor any the app writes.
    static func set(_ s: AudioObjectPropertySelector, _ value: UnsafeRawPointer) -> OSStatus? { nil }
    /// The driver has the box's output volume.
    static let volume = true
    /// Back on USB, with the supply in or out, as the box says once it has been plugged in.
    static func plug(power on: Bool) { Standin.plugged(); note60 = on ? 1 : 0 }
    /// Back on USB, the box not having said yet.
    static func plugUnsaid() { Standin.plugged(); note60 = 0xFF }
    /// The supply plugged in or out: the box reports it by itself, and the driver's status has it.
    static func supply(_ on: Bool) { note60 = on ? 1 : 0 }
    /// Firmware older than the newest: a version below 1.02, the only firmware Rane released for the SL 4, for the update
    /// view's check (which the SL 4 doesn't show: its flasher isn't proven).
    static let oldFirmware = (major: 1, minor: 0)
    /// A change in the status, for the window to be told of.
    static func change() { supply(note60 != 1) }
}

enum BoxTest {
    /// The CPU 100 meter ticks may take: the SL 4's 20 meters take about 35 ms on an Apple silicon Mac's performance
    /// cores, about 65 on its efficiency cores.
    static let cpuLimitMs = 60.0
    /// The facts' thru line, as driver-facts.m prints it: each deck's thru note.
    static var thruFact: String { "thru notes" + thisBox.decks.map { String(format: " 0x%02x", $0.thruNote) }.joined() }

    /// The power supply row, from the driver's status (the app never asks the box), and the rate set on the box.
    @MainActor static func checks(_ check: Check) {
        let wait = ControlPanelTest.wait, row = ControlPanelTest.row
        for on in [true, false] {
            BoxStandin.plug(power: on)
            let m = PanelModel(); wait(0.3)
            check("opened with the supply \(on ? "in" : "out")", row(m), on ? "Yes" : "No")
        }
        BoxStandin.sent = 0
        let m = PanelModel(); wait(0.3)
        BoxStandin.supply(true); wait(0.8); check("plugged in while open", row(m), "Yes")
        BoxStandin.supply(false); wait(0.8); check("plugged out again", row(m), "No")
        // As on one SL 4, just after its supply went in: on for about half a second, then off for seconds. The row
        // says what the box says, each time.
        var shown = 0, cleared = 0
        for _ in 0..<3 {
            BoxStandin.supply(true)
            for _ in 0..<5 { wait(0.11); if row(m) == "Yes" { shown += 1; break } }
            BoxStandin.supply(false); wait(0.8); if row(m) == "No" { cleared += 1 }
        }
        check("on for half a second, three times: Yes each time", "\(shown)", "3")
        check("and No after each", "\(cleared)", "3")
        BoxStandin.supply(true); wait(0.8); Standin.unplug(); wait(0.8); check("the box unplugged", row(m), "no box")
        BoxStandin.plugUnsaid(); wait(0.8); check("back, the box not having said", row(m), "—")
        BoxStandin.supply(true); wait(0.8); check("then with the supply in", row(m), "Yes")
        Standin.unplug(); wait(0.8); BoxStandin.plug(power: false); wait(0.8); check("back, with the supply out", row(m), "No")
        check("commands sent to the box", "\(BoxStandin.sent)", "0")
        // The rate set on the box, from its report 0x4B (the new rate in bytes 5-7), as a notice.
        check("the rate set on the box", thisBox.reportNotice?([0x4B, 0, 0, 0, 0, 0x01, 0x77, 0x00]) ?? "no notice",
              "The SL 4's sample rate was changed on the box, to 96 kHz.")
        check("another report", thisBox.reportNotice?([0x40, 0, 0, 0, 0, 0, 0, 0]) ?? "no notice", "no notice")
    }
}
