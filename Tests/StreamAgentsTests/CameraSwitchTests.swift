//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Testing

@testable import StreamAgentsCore

@Suite struct CameraSwitchTests {
    /// A second on while the first is starting, as a double tap sends, does nothing: the first
    /// stands, and nothing of the second can stop what it starts.
    @Test func anOnWhileOneIsStartingIsIgnored() throws {
        var camera = CameraSwitch()

        let first = camera.turnOn()
        let second = camera.turnOn()
        let started = try camera.started(#require(first))

        #expect(second == nil)
        #expect(started)
        #expect(camera.step == .on)
    }

    @Test func anOnWhileTheCameraIsOnIsIgnored() throws {
        var camera = CameraSwitch()
        let first = camera.turnOn()
        _ = try camera.started(#require(first))

        let again = camera.turnOn()

        #expect(again == nil)
        #expect(camera.step == .on)
    }

    /// An off while a start waits wins, and an on after it starts the camera again: the first
    /// start finds itself overtaken, and only the newest is the one wanted.
    @Test func onOffOnLeavesTheLastOnWanted() throws {
        var camera = CameraSwitch()

        let firstTurn = camera.turnOn()
        let first = try #require(firstTurn)
        camera.turnOff()
        let thirdTurn = camera.turnOn()
        let third = try #require(thirdTurn)
        let firstCurrent = camera.isCurrent(first)
        let firstStarted = camera.started(first)
        let thirdStarted = camera.started(third)

        #expect(!firstCurrent)
        #expect(!firstStarted)
        #expect(thirdStarted)
        #expect(camera.step == .on)
    }

    @Test func anOffWhileStartingLeavesTheCameraOff() throws {
        var camera = CameraSwitch()

        let startingTurn = camera.turnOn()
        let starting = try #require(startingTurn)
        camera.turnOff()
        let started = camera.started(starting)

        #expect(!started)
        #expect(camera.step == .off)
    }

    /// A start that failed leaves the camera off and can be tried again. One that failed after an
    /// off came is nobody's to report.
    @Test func aFailedStartCanBeTriedAgainUnlessAnOffCameFirst() throws {
        var camera = CameraSwitch()

        let failingTurn = camera.turnOn()
        let failing = try #require(failingTurn)
        let failed = camera.failed(failing)
        #expect(failed)
        #expect(camera.step == .off)

        let overtakenTurn = camera.turnOn()
        let overtaken = try #require(overtakenTurn)
        camera.turnOff()
        let overtakenFailed = camera.failed(overtaken)
        let again = camera.turnOn()
        #expect(!overtakenFailed)
        #expect(again != nil)
    }
}
