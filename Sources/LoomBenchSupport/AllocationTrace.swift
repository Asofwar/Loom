#if (DEBUG || LOOM_BENCH) && os(macOS)
import Darwin
import Foundation

private let traceDepth = 40
private let traceLimit = 1500
private let traceFrames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: traceDepth * traceLimit)
private let traceLengths = UnsafeMutablePointer<Int32>.allocate(capacity: traceLimit)
private let traceCount = UnsafeMutablePointer<Int>.allocate(capacity: 2)

private typealias AllocationLogger = @convention(c) (UInt32, UInt, UInt, UInt, UInt, UInt32) -> Void

private let recordAllocation: AllocationLogger = { kind, _, _, _, _, _ in
    guard kind & 2 != 0, pthread_main_np() != 0, traceCount[1] == 0, traceCount[0] < traceLimit else { return }
    traceCount[1] = 1
    let index = traceCount[0]
    traceLengths[index] = backtrace(traceFrames + index * traceDepth, Int32(traceDepth))
    traceCount[0] = index + 1
    traceCount[1] = 0
}

enum AllocationTrace {
    private static let slot: UnsafeMutablePointer<AllocationLogger?>? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger") else { return nil }
        return symbol.assumingMemoryBound(to: AllocationLogger?.self)
    }()

    static var available: Bool { slot != nil }

    static func start() {
        traceCount[0] = 0
        traceCount[1] = 0
        traceLengths[0] = 0
        traceFrames[0] = nil
        slot?.pointee = recordAllocation
    }

    static func stop() { slot?.pointee = nil }

    static func pause(_ paused: Bool) { traceCount[1] = paused ? 1 : 0 }

    static var count: Int { traceCount[0] }

    static func describe(_ address: UInt) -> String { UnsafeMutableRawPointer(bitPattern: address).map(name) ?? "?" }

    private static func name(_ address: UnsafeMutableRawPointer) -> String {
        var info = Dl_info()
        guard dladdr(address, &info) != 0 else { return "?" }
        let image = info.dli_fname.map { String(cString: $0).split(separator: "/").last.map(String.init) ?? "?" } ?? "?"
        let offset = info.dli_saddr.map { UInt(bitPattern: address) &- UInt(bitPattern: $0) } ?? 0
        return image + ": " + (info.dli_sname.map { String(cString: $0) } ?? "?") + " + \(offset)"
    }

    static func report(from first: Int, to last: Int) -> [(count: Int, lines: [String])] {
        var order: [String] = [], groups: [String: (count: Int, lines: [String])] = [:]
        for index in first..<max(first, last) {
            let lines = (0..<Int(traceLengths[index])).compactMap { traceFrames[index * traceDepth + $0] }.map(name)
            guard let quartz = lines.firstIndex(where: { $0.hasPrefix("QuartzCore") }) else { continue }
            let kept = Array(lines[quartz...].prefix(16))
            let key = kept.joined(separator: "\n")
            if groups[key] == nil { order.append(key) }
            groups[key, default: (0, kept)].count += 1
        }
        return order.compactMap { groups[$0] }
    }

    static func callouts(from first: Int, to last: Int) -> [String: Int] {
        var result: [String: Int] = [:]
        for index in first..<max(first, last) {
            let lines = (0..<Int(traceLengths[index])).compactMap { traceFrames[index * traceDepth + $0] }.map(name)
            guard let loop = lines.firstIndex(where: { $0.contains("CFRunLoopRunSpecific") || $0.contains("__CFRunLoopRun") }) else { continue }
            result[lines[max(0, loop - 5)..<loop].reversed().joined(separator: " > "), default: 0] += 1
        }
        return result
    }
}
#endif
