import Foundation

struct Motion {
    enum Reaction { case hop, heart, wake }
    var started: Double = 0
    var lastTouch: Double = 0
    var reaction = Reaction.wake
    var sleep: Bool = false
    mutating func tap(_ now: Double, holding: Bool = false) {
        reaction = holding ? .heart : (sleep || now-lastTouch > 120 ? .wake : .hop)
        started = now
        lastTouch = now
        sleep = false
    }
    func sample(_ now: Double, reduced: Bool) -> (String, Int) {
        let elapsed = max(0,now-started)
        let n = Int(elapsed*10)
        if sleep || now-lastTouch > 120 {
            return (reduced || n/9%2==0 ? "sleep1_r":"sleep2_r",0)
        }
        if elapsed < 0.8 && reaction == .hop {
            return (reduced ? "jump_r" : ["crouch_r","rise_r","jump_r","jump_r","jump_r","fall_r","crouch_r","idle_r"][min(n,7)],0)
        }
        if elapsed < 1.55 && reaction == .heart {
            return (reduced || n/2%2==0 ? "happy_r":"cheer_r",0)
        }
        if elapsed < 0.5 && reaction == .wake { return ("wake_r",0) }
        if reduced { return ("idle_r",0) }
        let phase = n % 84
        let right = phase < 42
        let t = phase % 42
        let x = min(6, max(-6, t - 6)) * (right ? 1 : -1)
        let dir = right ? "_r" : "_l"
        if t < 13 { return ("walk" + String((t%4)+1) + dir,x) }
        return ((t==25 || t==26 ? "blink" : "idle")+dir,x)
    }
}
