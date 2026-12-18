import Foundation

struct Motion {
    typealias Frame = (String, Int)
    enum Reaction { case hop, heart, wake }
    static let attentionLimit: Double = 30 * 60
    static let doneLength: Double = 5
    static let idleLimit: Double = 120
    private static let strideTime = 0.1
    private static func ticks(_ seconds: Double) -> Int {
        // Keep exact tenths stable even when system uptime is large.
        Int(max(0, seconds) / strideTime + 1e-7)
    }

    /// A route to the centre can be interrupted without losing the last step.
    private struct Approach {
        let from: Int
        let start: Double
        var arrival: Double { start + Double(abs(from)) * Motion.strideTime }
        func frame(_ now: Double) -> Frame? {
            let steps = Motion.ticks(now - start)
            guard steps < abs(from) else { return nil }
            let sign = from > 0 ? -1 : 1
            return Motion.walk(steps, right: sign > 0, x: from + sign * steps)
        }
    }

    private var approach = Approach(from: 0, start: 0)
    private var reaction: Reaction = .wake
    private var started = 0.0
    private var reactionEnd = 0.0
    private var lastTouch = 0.0
    private var resume = 0.0
    private var headingRight = true
    private(set) var attentionSince: Double?
    private(set) var doneUntil: Double?

    private mutating func approachCentre(_ now: Double) {
        if approach.frame(now) != nil { return }
        let current = sample(now, reduced: false)
        approach = Approach(from: current.1, start: now)
        if current.1 != 0 { headingRight = current.1 < 0 }
        else if current.0.hasPrefix("walk") { headingRight = current.0.hasSuffix("_r") }
    }

    mutating func tap(_ now: Double, holding: Bool = false) {
        let asleep = !wantsAttention(now) && sample(now, reduced: false).0.hasPrefix("sleep")
        approachCentre(now)
        reaction = holding ? .heart : (asleep ? .wake : .hop)
        started = max(now, approach.arrival)
        reactionEnd = started + (holding ? 1.55 : (asleep ? 0.5 : 0.8))
        resume = max(reactionEnd, doneUntil ?? 0)
        lastTouch = now
    }

    mutating func callForAttention(_ now: Double) {
        approachCentre(now)
        attentionSince = now
        doneUntil = nil
        lastTouch = now
        resume = now + Self.attentionLimit
    }

    mutating func clearAttention(_ now: Double) {
        guard attentionSince != nil || doneUntil != nil else { return }
        attentionSince = nil
        doneUntil = nil
        lastTouch = now
        // Finish any walk already in progress, even if the message was cancelled.
        resume = max(now, approach.arrival, reactionEnd)
    }

    mutating func celebrate(_ now: Double) {
        approachCentre(now)
        attentionSince = nil
        lastTouch = now
        resume = max(now, approach.arrival, reactionEnd) + Self.doneLength
        doneUntil = resume
    }

    func wantsAttention(_ now: Double) -> Bool {
        guard let since = attentionSince else { return false }
        return now - since < Self.attentionLimit
    }
    func showingDone(_ now: Double) -> Bool {
        guard let until = doneUntil else { return false }
        return now < until
    }

    mutating func expireDone(_ now: Double) -> Bool {
        guard let until = doneUntil, now >= until else { return false }
        doneUntil = nil
        return true
    }

    private static func walk(_ step: Int, right: Bool, x: Int) -> Frame {
        ("walk" + String(1 + step % 4) + (right ? "_r" : "_l"), x)
    }

    private func patrol(_ now: Double) -> Frame {
        // Enter the existing 84-frame cycle at its centre, in the direction of arrival.
        let phase = (Self.ticks(now - resume) + 6) % 84
        let right = (phase < 42) == headingRight
        let t = phase % 42
        let x = (right ? 1 : -1) * min(6, t - 6)
        if t < 13 { return Self.walk(t, right: right, x: x) }
        return ((t == 25 || t == 26 ? "blink" : "idle") + (right ? "_r" : "_l"), x)
    }

    func sample(_ now: Double, reduced: Bool) -> Frame {
        if !reduced, let step = approach.frame(now) { return step }
        if now < reactionEnd {
            let n = Self.ticks(now - started)
            switch reaction {
            case .hop:
                let hop = ["crouch_r","rise_r","jump_r","jump_r","jump_r","fall_r","crouch_r","idle_r"]
                return (reduced ? "jump_r" : hop[min(n, hop.count - 1)], 0)
            case .heart:
                return (reduced || n / 2 % 2 == 0 ? "happy_r" : "cheer_r", 0)
            case .wake: return ("wake_r", 0)
            }
        }
        if let since = attentionSince, wantsAttention(now) {
            let w = Self.ticks(now - max(since, approach.arrival))
            return (!reduced && w % 25 >= 23 ? "alert2_r" : "alert1_r", 0)
        }
        if let until = doneUntil, now < until {
            let w = Self.ticks(now - (until - Self.doneLength))
            return (!reduced && (w == 25 || w == 26) ? "done2_r" : "done1_r", 0)
        }
        let bedtime = lastTouch + Self.idleLimit
        if now >= bedtime {
            let route = Approach(from: patrol(bedtime).1, start: bedtime)
            if !reduced, let step = route.frame(now) { return step }
            let n = Self.ticks(now - route.arrival)
            if !reduced && n < 2 { return ("crouch_r", 0) }
            return (reduced || (n - 2) / 9 % 2 == 0 ? "sleep1_r" : "sleep2_r", 0)
        }
        return reduced ? ("idle_r", 0) : patrol(now)
    }

    // A late timer, an extra message between ticks, or a stalled main thread
    // must never skip across the strip to catch up with the animation clock.
    private var drawnX = 0
    private var lastStep: Double?
    private var gait = 0
    mutating func displayFrame(_ now: Double, reduced: Bool) -> Frame {
        let target = sample(now, reduced: reduced)
        if reduced {
            drawnX = 0
            lastStep = nil
            return target
        }
        guard target.1 != drawnX else {
            if !target.0.hasPrefix("walk") { gait = 0 }
            return target
        }
        let right = target.1 > drawnX
        if let last = lastStep, now - last < 0.07 {
            return Self.walk(gait, right: right, x: drawnX)
        }
        lastStep = now
        drawnX += right ? 1 : -1
        gait = (gait + 1) % 4
        if drawnX == target.1 { return target }
        return Self.walk(gait, right: right, x: drawnX)
    }
}
