import CoreGraphics
import Testing
@testable import ForceMiddleClickCore

private let origin = CGPoint(x: 100, y: 100)
private let nearby = CGPoint(x: 102, y: 101)  // within the 4 pt slop
private let far = CGPoint(x: 140, y: 100)

private func machine() -> ClickStateMachine { ClickStateMachine(config: ClickConfig()) }

/// The token of the hold check scheduled by `effects`.
private func scheduledToken(_ effects: [Effect]) -> Int? {
    for case let .scheduleHoldCheck(_, token) in effects { return token }
    return nil
}

@Suite struct ClickStateMachineTests {
    @Test func leftDownIsHeldBack() {
        var m = machine()
        let out = m.handle(.leftDown(origin, time: 0))
        #expect(out.disposition == .swallow)
        #expect(out.effects.first == .holdCurrent)
        #expect(scheduledToken(out.effects) != nil)
        #expect(m.state == .holding)
    }

    @Test func quickClickIsReplayedInOrder() {
        var m = machine()
        _ = m.handle(.leftDown(origin, time: 0))
        let up = m.handle(.leftUp(origin))
        #expect(up == Output([.releaseHeldDown], .repost))
        #expect(m.state == .idle)
    }

    @Test func smallMovementStaysHeld() {
        var m = machine()
        _ = m.handle(.leftDown(origin, time: 0))
        #expect(m.handle(.leftDragged(nearby)) == Output(.swallow))
        #expect(m.state == .holding)
    }

    @Test func dragPastSlopBecomesLeftDrag() {
        var m = machine()
        _ = m.handle(.leftDown(origin, time: 0))
        #expect(m.handle(.leftDragged(far)) == Output([.releaseHeldDown], .repost))
        #expect(m.state == .left)
        #expect(m.handle(.leftDragged(far)) == Output(.pass))
        #expect(m.handle(.leftUp(far)) == Output(.pass))
        #expect(m.state == .idle)
    }

    @Test func forceClickBecomesMiddleWithoutAnyLeftPress() {
        var m = machine()
        _ = m.handle(.leftDown(origin, time: 0))
        #expect(m.handle(.force(stage: 1, pressure: 0.4, at: origin)) == Output(.pass))
        let force = m.handle(.force(stage: 2, pressure: 0, at: origin))
        #expect(force == Output([.discardHeldDown, .postMiddleDown(origin)], .swallow))
        #expect(m.state == .middle)
    }

    @Test func forceDragAndReleaseAreMiddleEvents() {
        var m = machine()
        _ = m.handle(.leftDown(origin, time: 0))
        _ = m.handle(.force(stage: 2, pressure: 0, at: origin))
        #expect(m.handle(.force(stage: 2, pressure: 0.3, at: origin)) == Output(.swallow))
        #expect(m.handle(.leftDragged(far)) == Output(.convertToMiddle))
        #expect(m.handle(.leftUp(far)) == Output(.convertToMiddle))
        #expect(m.state == .idle)
    }

    @Test func holdTimeoutLetsLeftPressThrough() {
        var m = machine()
        let down = m.handle(.leftDown(origin, time: 0))
        let token = try! #require(scheduledToken(down.effects))
        #expect(m.holdCheck(token: token, time: 0.25) == [.releaseHeldDown])
        #expect(m.state == .left)
    }

    @Test func firmPressExtendsTheHold() {
        var m = machine()
        let down = m.handle(.leftDown(origin, time: 0))
        _ = m.handle(.force(stage: 1, pressure: 0.6, at: origin))
        let token = try! #require(scheduledToken(down.effects))
        let effects = m.holdCheck(token: token, time: 0.25)
        let next = try! #require(scheduledToken(effects))
        #expect(m.state == .holding)
        // Still firm but past maxHold: give up and deliver the left press.
        #expect(m.holdCheck(token: next, time: 5) == [.releaseHeldDown])
    }

    @Test func staleHoldCheckIsIgnored() {
        var m = machine()
        let down = m.handle(.leftDown(origin, time: 0))
        let token = try! #require(scheduledToken(down.effects))
        _ = m.handle(.leftUp(origin))
        _ = m.handle(.leftDown(origin, time: 1))
        #expect(m.holdCheck(token: token, time: 1.3) == [])
        #expect(m.state == .holding)
    }

    @Test func lateForceEndsLeftPressThenGoesMiddle() {
        var m = machine()
        let down = m.handle(.leftDown(origin, time: 0))
        _ = m.holdCheck(token: try! #require(scheduledToken(down.effects)), time: 0.25)
        let force = m.handle(.force(stage: 2, pressure: 0, at: origin))
        #expect(force == Output([.postLeftUp(origin), .postMiddleDown(origin)], .swallow))
        #expect(m.state == .middle)
    }

    @Test func resetWhileMiddleReleasesTheButton() {
        var m = machine()
        _ = m.handle(.leftDown(origin, time: 0))
        _ = m.handle(.force(stage: 2, pressure: 0, at: origin))
        _ = m.handle(.leftDragged(far))
        #expect(m.reset() == [.postMiddleUp(far)])
        #expect(m.state == .idle)
        // The real release that follows is passed through untouched.
        #expect(m.handle(.leftUp(far)) == Output(.pass))
    }

    @Test func resetWhileHoldingDeliversTheHeldPress() {
        var m = machine()
        _ = m.handle(.leftDown(origin, time: 0))
        #expect(m.reset() == [.releaseHeldDown])
    }

    @Test func forceEventsOutsideAPressPassThrough() {
        var m = machine()
        #expect(m.handle(.force(stage: 2, pressure: 0, at: origin)) == Output(.pass))
        #expect(m.state == .idle)
    }
}
