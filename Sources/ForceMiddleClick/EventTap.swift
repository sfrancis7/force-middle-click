import CoreGraphics
import Foundation
import ForceMiddleClickCore

/// Connects `ClickStateMachine` to the system: receives events from a CGEventTap, feeds
/// them to the machine, and carries out what it decides.
final class EventTap {
    /// Tags events this app posts, so the taps let them straight through.
    private static let marker: Int64 = 0x464D_4331
    private static let middleButton: Int64 = 2

    private var machine: ClickStateMachine
    private var heldDown: CGEvent?

    /// Left-button events. Always on while running.
    private var buttonTap: Tap?
    /// Trackpad gesture events. Only on while a press is in progress: gesture events
    /// stream during every scroll and pinch, and an active tap sits in their path.
    private var forceTap: Tap?

    private struct Tap {
        let port: CFMachPort
        let source: CFRunLoopSource
    }

    var isRunning: Bool { buttonTap != nil }

    var enabled = true {
        didSet { if !enabled { apply(machine.reset(), flags: []); syncForceTap() } }
    }

    init(config: ClickConfig) {
        machine = ClickStateMachine(config: config)
    }

    deinit { stop() }

    /// Starts the taps. Fails without Accessibility permission.
    func start() -> Bool {
        if buttonTap != nil { return true }
        guard let buttons = makeTap([.leftMouseDown, .leftMouseUp, .leftMouseDragged]) else { return false }
        guard let force = makeTap([ForceEvent.gestureType]) else {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), buttons.source, .commonModes)
            CFMachPortInvalidate(buttons.port)
            return false
        }
        CGEvent.tapEnable(tap: buttons.port, enable: true)
        CGEvent.tapEnable(tap: force.port, enable: false)
        buttonTap = buttons
        forceTap = force
        return true
    }

    func stop() {
        apply(machine.reset(), flags: [])
        for tap in [buttonTap, forceTap].compactMap({ $0 }) {
            CGEvent.tapEnable(tap: tap.port, enable: false)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), tap.source, .commonModes)
            CFMachPortInvalidate(tap.port)
        }
        buttonTap = nil
        forceTap = nil
        heldDown = nil
    }

    /// Re-arms the taps if the system disabled them (e.g. around sleep) and clears any half-finished press.
    func recover() {
        apply(machine.reset(), flags: [])
        if let port = buttonTap?.port, !CGEvent.tapIsEnabled(tap: port) { CGEvent.tapEnable(tap: port, enable: true) }
        syncForceTap()
    }

    private func makeTap(_ types: [CGEventType]) -> Tap? {
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            let tap = Unmanaged<EventTap>.fromOpaque(refcon!).takeUnretainedValue()
            return tap.handle(type: type, event: event)
        }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                           place: .headInsertEventTap,
                                           options: .defaultTap,
                                           eventsOfInterest: mask,
                                           callback: callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return nil }
        let source = CFMachPortCreateRunLoopSource(nil, port, 0)!
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return Tap(port: port, source: source)
    }

    /// The force tap runs only while the machine is tracking a press.
    private func syncForceTap() {
        guard let port = forceTap?.port else { return }
        let wanted = enabled && machine.state != .idle
        if CGEvent.tapIsEnabled(tap: port) != wanted { CGEvent.tapEnable(tap: port, enable: wanted) }
    }

    // MARK: - Event handling

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            recover()
            return pass
        }
        guard enabled, event.getIntegerValueField(.eventSourceUserData) != Self.marker else { return pass }

        let input: Input
        switch type {
        case .leftMouseDown:
            input = .leftDown(event.location, time: ProcessInfo.processInfo.systemUptime)
        case .leftMouseDragged:
            input = .leftDragged(event.location)
        case .leftMouseUp:
            input = .leftUp(event.location)
        case ForceEvent.gestureType:
            guard let force = ForceEvent.decode(event) else { return pass }
            let cursor = CGEvent(source: nil)?.location ?? event.location
            input = .force(stage: force.stage, pressure: force.pressure, at: cursor)
        default:
            return pass
        }

        let output = machine.handle(input)
        apply(output.effects, flags: event.flags, current: event)
        syncForceTap()

        switch output.disposition {
        case .pass:
            return pass
        case .swallow:
            return nil
        case .repost:
            repost(event)
            return nil
        case .convertToMiddle:
            event.type = (type == .leftMouseDragged) ? .otherMouseDragged : .otherMouseUp
            event.setIntegerValueField(.mouseEventButtonNumber, value: Self.middleButton)
            return pass
        }
    }

    private func apply(_ effects: [Effect], flags: CGEventFlags, current: CGEvent? = nil) {
        for effect in effects {
            switch effect {
            case .holdCurrent:
                heldDown = current?.copy()
            case .releaseHeldDown:
                if let held = heldDown { repost(held) }
                heldDown = nil
            case .discardHeldDown:
                heldDown = nil
            case let .postLeftUp(point):
                post(.leftMouseUp, at: point, button: .left, flags: flags)
            case let .postMiddleDown(point):
                post(.otherMouseDown, at: point, button: .center, flags: flags)
            case let .postMiddleUp(point):
                post(.otherMouseUp, at: point, button: .center, flags: flags)
            case let .scheduleHoldCheck(delay, token):
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self else { return }
                    let effects = self.machine.holdCheck(token: token, time: ProcessInfo.processInfo.systemUptime)
                    self.apply(effects, flags: [])
                    self.syncForceTap()
                }
            }
        }
    }

    // MARK: - Posting

    private func repost(_ event: CGEvent) {
        guard let copy = event.copy() else { return }
        copy.setIntegerValueField(.eventSourceUserData, value: Self.marker)
        copy.post(tap: .cgSessionEventTap)
    }

    private func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton, flags: CGEventFlags) {
        guard let event = CGEvent(mouseEventSource: nil, mouseType: type,
                                  mouseCursorPosition: point, mouseButton: button) else { return }
        event.flags = flags
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        if button == .center { event.setIntegerValueField(.mouseEventButtonNumber, value: Self.middleButton) }
        event.setIntegerValueField(.eventSourceUserData, value: Self.marker)
        event.post(tap: .cgSessionEventTap)
    }
}
