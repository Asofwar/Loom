import Foundation
import XCTest
@testable import LinuxPortal

final class IdleSmokeTests: XCTestCase {
    func testIdleTimeOfTheRunningSession() throws {
        guard let input = ProcessInfo.processInfo.environment["LOOM_IDLE_SMOKE"] else { throw XCTSkip("LOOM_IDLE_SMOKE is not set") }
        let idle = LinuxPlatform.systemIdleTime()
        try send(input)
        XCTAssertLessThan(idle.current, 1)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(idle.current, 2, accuracy: 0.8)
        try send(input)
        XCTAssertLessThan(idle.current, 1)
    }

    private func send(_ input: String) throws {
        let process = try Process.run(URL(fileURLWithPath: input), arguments: [])
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
    }
}
