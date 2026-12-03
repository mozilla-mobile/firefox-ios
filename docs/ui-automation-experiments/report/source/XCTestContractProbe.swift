import Foundation
import XCTest

// Runs against Apple's installed macOS XCTest. No app or simulator is launched.
// This probes XCTest expectation semantics, not XCUIAutomation scheduling.
final class ContractProbe: XCTestCase {
    @objc func testSeparateExpectationsCanCompleteWithoutConjunction() {
        // Start the mutually exclusive phases at the first A observation, so
        // runner startup cannot consume the initial true interval.
        var firstAObservation: TimeInterval?
        var evaluationsA = 0
        var evaluationsB = 0
        let a = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            evaluationsA += 1
            if firstAObservation == nil { firstAObservation = ProcessInfo.processInfo.systemUptime }
            return ProcessInfo.processInfo.systemUptime - firstAObservation! < 0.25
        }, object: nil)
        let b = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            evaluationsB += 1
            guard let start = firstAObservation else { return false }
            return ProcessInfo.processInfo.systemUptime - start >= 0.25
        }, object: nil)
        let result = XCTWaiter.wait(for: [a, b], timeout: 3)
        let elapsed = ProcessInfo.processInfo.systemUptime - (firstAObservation ?? ProcessInfo.processInfo.systemUptime)
        let aNow = elapsed < 0.25
        let bNow = elapsed >= 0.25
        print("PROBE conjunction result=\(result.rawValue) A_now=\(aNow) B_now=\(bNow) both_now=\(aNow && bNow) A_evaluations=\(evaluationsA) B_evaluations=\(evaluationsB)")
        // A and B are mathematically complementary for every time value.
        if result != .completed || aNow && bNow {
            recordFailure(withDescription: "Unexpected contract probe outcome", inFile: #filePath, atLine: #line, expected: true)
        }
    }

    @objc func testUnassertedWaiterTimeoutDoesNotFailTest() {
        let never = XCTNSPredicateExpectation(predicate: NSPredicate(value: false), object: nil)
        let result = XCTWaiter.wait(for: [never], timeout: 0.1)
        print("PROBE unasserted waiter result=\(result.rawValue) (2 means timedOut)")
        // Intentionally no assertion/delegate: represents a discarded required wait.
    }

    @objc func testInvertedPredicateCanMissTransientViolation() {
        var firstObservation: TimeInterval?
        var evaluations = 0
        let violation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            evaluations += 1
            if firstObservation == nil { firstObservation = ProcessInfo.processInfo.systemUptime }
            let elapsed = ProcessInfo.processInfo.systemUptime - firstObservation!
            // This condition is true for 100 ms, regardless of whether it is read.
            return elapsed >= 0.1 && elapsed < 0.2
        }, object: nil)
        violation.isInverted = true
        let result = XCTWaiter.wait(for: [violation], timeout: 3)
        let observedWindow = firstObservation.map { ProcessInfo.processInfo.systemUptime - $0 } ?? 0
        print("PROBE inverted result=\(result.rawValue) evaluations=\(evaluations) pulse_window_elapsed=\(observedWindow >= 0.2) violation_detected=\(result == .invertedFulfillment)")
        // Sampling cadence is an implementation detail. Either detection result
        // is recorded, not asserted as an invariant across XCTest versions.
        if evaluations == 0 || observedWindow < 0.2 {
            recordFailure(withDescription: "Probe did not span the violation window", inFile: #filePath, atLine: #line, expected: true)
        }
    }
}

let suite = XCTestSuite(forTestCaseClass: ContractProbe.self)
suite.run()
if let run = suite.testRun {
    print("PROBE suite executed=\(run.executionCount) failures=\(run.totalFailureCount) passed=\(run.hasSucceeded)")
    exit(run.hasSucceeded && run.executionCount == 3 ? 0 : 1)
}
exit(2)
