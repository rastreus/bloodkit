import Foundation

/// What the panel reports. `cpuMilliseconds` leaves out time spent waiting for the GPU or the display.
struct Stats {
    /// Frame times the chart keeps.
    static let historyLength = 57

    private(set) var fps = 0.0
    private(set) var cpuMilliseconds = 0.0
    /// Ring of frame intervals in milliseconds.
    private var history: [Float] = []
    private var oldest = 0
    private var since: TimeInterval
    private var frames = 0
    private var cpu: TimeInterval = 0

    init(now: TimeInterval) {
        since = now
        history.reserveCapacity(Self.historyLength)
    }

    /// Counts a frame. The numbers change twice a second, so that they can be read.
    mutating func tick(now: TimeInterval, interval: TimeInterval, cpu: TimeInterval) {
        let milliseconds = Float(interval * 1000)
        if history.count < Self.historyLength {
            history.append(milliseconds)
        } else {
            history[oldest] = milliseconds
            oldest = (oldest + 1) % Self.historyLength
        }
        frames += 1
        self.cpu += cpu
        let took = now - since
        if took >= 0.5 {
            fps = Double(frames) / took
            cpuMilliseconds = self.cpu * 1000 / Double(frames)
            rest(now: now)
        }
    }

    /// Starts counting afresh, so that time spent out of sight is not taken for slow frames.
    mutating func rest(now: TimeInterval) {
        since = now
        frames = 0
        cpu = 0
    }

    /// Frame intervals from oldest to newest.
    var intervals: some Sequence<Float> {
        (0..<history.count).lazy.map { history[(oldest + $0) % Self.historyLength] }
    }
}
