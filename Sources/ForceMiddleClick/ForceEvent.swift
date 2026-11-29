import CoreGraphics

/// Reads trackpad force data from session-level gesture events.
///
/// macOS doesn't deliver `NSEvent.EventType.pressure` events to a CGEventTap. The force
/// data instead arrives in gesture events (type 29) whose HID subtype is "force" (32).
/// The fields below are undocumented and were found by inspection, so a macOS update
/// could change them; everything that depends on them is in this file.
enum ForceEvent {
    static let gestureType = CGEventType(rawValue: 29)!

    private static let hidTypeField = CGEventField(rawValue: 110)!
    private static let hidTypeForce: Int64 = 32
    /// 1 = normal click, 2 = force click.
    private static let stageField = CGEventField(rawValue: 143)!
    /// 0…1 progress within the current stage; resets when the stage changes.
    private static let pressureField = CGEventField(rawValue: 148)!

    /// The stage and pressure if `event` is a force sample, otherwise nil.
    static func decode(_ event: CGEvent) -> (stage: Int, pressure: Double)? {
        guard event.getIntegerValueField(hidTypeField) == hidTypeForce else { return nil }
        return (Int(event.getIntegerValueField(stageField)),
                event.getDoubleValueField(pressureField))
    }
}
