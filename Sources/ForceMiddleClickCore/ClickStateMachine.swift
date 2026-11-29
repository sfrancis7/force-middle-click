import CoreGraphics

/// Tuning for how presses are classified.
public struct ClickConfig: Equatable, Sendable {
    /// How long a press is held back before it is let through as a normal left press.
    public var holdDelay: Double
    /// Upper bound on the hold while the press keeps getting firmer.
    public var maxHold: Double
    /// Movement (points) that turns a held press into a normal left drag.
    public var moveSlop: Double
    /// Stage-1 pressure (0…1) above which a press is treated as heading for a force click.
    public var firmPressure: Double

    public init(holdDelay: Double = 0.25, maxHold: Double = 1.2,
                moveSlop: Double = 4, firmPressure: Double = 0.25) {
        self.holdDelay = holdDelay
        self.maxHold = maxHold
        self.moveSlop = moveSlop
        self.firmPressure = firmPressure
    }
}

/// What to do with the event that was just handled.
public enum Disposition: Equatable, Sendable {
    /// Let it through unchanged.
    case pass
    /// Drop it.
    case swallow
    /// Drop it and post a copy, so it lands after the effects that were just posted.
    case repost
    /// Rewrite it as the matching middle-button event (drag or up).
    case convertToMiddle
}

/// Side effects, applied in order before the disposition.
public enum Effect: Equatable, Sendable {
    /// Keep a copy of the current left-down event; it is not delivered yet.
    case holdCurrent
    /// Deliver the held left-down event.
    case releaseHeldDown
    /// Forget the held left-down event without delivering it.
    case discardHeldDown
    case postLeftUp(CGPoint)
    case postMiddleDown(CGPoint)
    case postMiddleUp(CGPoint)
    /// Call `holdCheck(token:time:)` after this many seconds.
    case scheduleHoldCheck(after: Double, token: Int)
}

public struct Output: Equatable, Sendable {
    public var effects: [Effect]
    public var disposition: Disposition

    public init(_ effects: [Effect], _ disposition: Disposition) {
        self.effects = effects
        self.disposition = disposition
    }

    public init(_ disposition: Disposition) {
        self.init([], disposition)
    }
}

public enum Input: Equatable, Sendable {
    case leftDown(CGPoint, time: Double)
    case leftDragged(CGPoint)
    case leftUp(CGPoint)
    /// A trackpad force sample: stage 1 = click, 2 = force click; pressure is 0…1 within the stage.
    case force(stage: Int, pressure: Double, at: CGPoint)
}

/// Decides, without touching any system API, how left-button and force events map to
/// left clicks, left drags, or middle-button presses.
///
/// Every left press is held back briefly. Released quickly, it is replayed as a click;
/// moved past the slop, as a drag; pushed to force stage 2, it becomes a middle press
/// and never reaches the app as a left press at all.
public struct ClickStateMachine: Sendable {
    public enum State: Equatable, Sendable {
        case idle
        /// Left down seen and held back; not yet decided.
        case holding
        /// Delivered as a normal left press.
        case left
        /// Converted to a middle press.
        case middle
    }

    public private(set) var state = State.idle
    public var config: ClickConfig

    private var downPoint = CGPoint.zero
    private var downTime = 0.0
    private var lastPoint = CGPoint.zero
    private var pressure = 0.0
    private var token = 0

    public init(config: ClickConfig = ClickConfig()) {
        self.config = config
    }

    public mutating func handle(_ input: Input) -> Output {
        switch input {
        case let .leftDown(point, time):
            var effects: [Effect] = []
            switch state {
            case .holding: effects.append(.releaseHeldDown)
            case .middle: effects.append(.postMiddleUp(lastPoint))
            case .idle, .left: break
            }
            state = .holding
            downPoint = point
            lastPoint = point
            downTime = time
            pressure = 0
            token += 1
            effects += [.holdCurrent, .scheduleHoldCheck(after: config.holdDelay, token: token)]
            return Output(effects, .swallow)

        case let .force(stage, p, point):
            lastPoint = point
            switch state {
            case .holding where stage >= 2:
                state = .middle
                token += 1
                return Output([.discardHeldDown, .postMiddleDown(point)], .swallow)
            case .holding:
                pressure = p
                return Output(.pass)
            case .left where stage >= 2:
                // Pressed past the hold delay before forcing: end the left press, then go middle.
                state = .middle
                return Output([.postLeftUp(point), .postMiddleDown(point)], .swallow)
            case .middle:
                // Swallowed so apps don't also run Look Up / Quick Look.
                return Output(.swallow)
            case .idle, .left:
                return Output(.pass)
            }

        case let .leftDragged(point):
            lastPoint = point
            switch state {
            case .holding:
                guard hypot(point.x - downPoint.x, point.y - downPoint.y) > config.moveSlop else {
                    return Output(.swallow)
                }
                state = .left
                token += 1
                return Output([.releaseHeldDown], .repost)
            case .middle:
                return Output(.convertToMiddle)
            case .idle, .left:
                return Output(.pass)
            }

        case let .leftUp(point):
            lastPoint = point
            let previous = state
            state = .idle
            switch previous {
            case .holding:
                token += 1
                return Output([.releaseHeldDown], .repost)
            case .middle:
                return Output(.convertToMiddle)
            case .idle, .left:
                return Output(.pass)
            }
        }
    }

    /// Called when a scheduled hold check fires.
    public mutating func holdCheck(token: Int, time: Double) -> [Effect] {
        guard state == .holding, token == self.token else { return [] }
        if pressure >= config.firmPressure && time - downTime < config.maxHold {
            self.token += 1
            return [.scheduleHoldCheck(after: 0.05, token: self.token)]
        }
        state = .left
        return [.releaseHeldDown]
    }

    /// Ends whatever is in progress so no button is left held down, e.g. when disabling.
    public mutating func reset() -> [Effect] {
        defer { state = .idle; token += 1 }
        switch state {
        case .holding: return [.releaseHeldDown]
        case .middle: return [.postMiddleUp(lastPoint)]
        case .idle, .left: return []
        }
    }
}
