import Foundation

struct MenuBarReveal: StateMachine {
    enum Mode: Equatable {
        case idle
        case waiting(until: TimeInterval)
        case pushing(since: TimeInterval, distance: Int64)
        case revealed
    }

    enum Event {
        case edge(at: TimeInterval, delay: Double)
        case push(at: TimeInterval, deltaY: Int64)
        case leftEdge
        case leftBar
    }

    enum Effect { case hold, reveal }

    private(set) var mode = Mode.idle

    var deadline: TimeInterval? {
        if case let .waiting(until) = mode { return until }
        return nil
    }

    mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .leftBar:
            mode = .idle
            return []
        case .leftEdge:
            if mode != .revealed { mode = .idle }
            return []
        case let .edge(now, delay):
            guard mode != .revealed else { return [] }
            let until = deadline ?? now + delay / 1000
            if now < until {
                mode = .waiting(until: until)
                return [.hold]
            }
            mode = .revealed
            return []
        case let .push(now, deltaY):
            guard mode != .revealed else { return [] }
            guard case let .pushing(since, distance) = mode else {
                mode = .pushing(since: now, distance: 0)
                return [.hold]
            }
            guard now - since >= 0.16 else { return [.hold] }
            let pushed = max(0, distance - deltaY)
            if pushed < 16 {
                mode = .pushing(since: since, distance: pushed)
                return [.hold]
            }
            mode = .revealed
            return [.reveal]
        }
    }
}
