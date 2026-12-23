enum LoomViewportSlides {
    static let prefix = "loom.viewportSlide."

    static func key(start: Double) -> String { prefix + String(start) }

    static func missing(from keys: [String], isRunning: (String) -> Bool) -> [String] {
        keys.filter { $0.hasPrefix(prefix) && !isRunning($0) }
    }
}
