import Dispatch
import Foundation

public enum LoomMainProbe {
    public static var after: ((String, UInt) -> Void)?

    public static func async(file: String = #fileID, line: UInt = #line, execute body: @escaping () -> Void) {
        DispatchQueue.main.async {
            body()
            after?(file, line)
        }
    }

    public static func async(file: String = #fileID, line: UInt = #line, execute item: DispatchWorkItem) {
        DispatchQueue.main.async {
            if !item.isCancelled { item.perform() }
            after?(file, line)
        }
    }

    public static func asyncAfter(deadline: DispatchTime, file: String = #fileID, line: UInt = #line, execute body: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: deadline) {
            body()
            after?(file, line)
        }
    }

    public static func asyncAfter(deadline: DispatchTime, file: String = #fileID, line: UInt = #line, execute item: DispatchWorkItem) {
        DispatchQueue.main.asyncAfter(deadline: deadline) {
            if !item.isCancelled { item.perform() }
            after?(file, line)
        }
    }

    public static func perform(inModes modes: [RunLoop.Mode], file: String = #fileID, line: UInt = #line, block: @escaping () -> Void) {
        RunLoop.main.perform(inModes: modes) {
            block()
            after?(file, line)
        }
    }
}
