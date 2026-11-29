import Foundation
import ForceMiddleClickCore

/// User settings in UserDefaults. Only `enabled` is in the menu; the timing values are
/// for advanced tuning, e.g. `defaults write io.github.sfrancis7.ForceMiddleClick holdDelay -float 0.3`.
enum Settings {
    private static let defaults = UserDefaults.standard

    static var enabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }

    static var clickConfig: ClickConfig {
        var config = ClickConfig()
        if let v = double("holdDelay", in: 0.05...2) { config.holdDelay = v }
        if let v = double("maxHold", in: 0.1...5) { config.maxHold = v }
        if let v = double("moveSlop", in: 0...50) { config.moveSlop = v }
        if let v = double("firmPressure", in: 0...1) { config.firmPressure = v }
        return config
    }

    private static func double(_ key: String, in range: ClosedRange<Double>) -> Double? {
        guard defaults.object(forKey: key) != nil else { return nil }
        return min(max(defaults.double(forKey: key), range.lowerBound), range.upperBound)
    }
}
