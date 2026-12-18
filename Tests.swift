import Foundation
@main struct Test {
 static func checkHooks() throws {
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at:folder,withIntermediateDirectories:true)
    defer { try? fm.removeItem(at:folder) }
    let hooks = ClaudeHooks(directory:folder)
    let initial = try hooks.state()
    precondition(initial == .off)
    let custom = #"{"theme":"dark","hooks":{"Stop":[{"hooks":[{"type":"command","command":"keep-coral-example"}]}],"Other":[]}}"#
    try Data(custom.utf8).write(to:hooks.settings)
    try hooks.setEnabled(true)
    let active = try hooks.state()
    precondition(active == .on)
    let first = try Data(contentsOf:hooks.settings)
    try hooks.setEnabled(true)
    let second = try Data(contentsOf:hooks.settings)
    precondition(first == second)
    // Simulate an existing 1.2 installation with just Notification and Stop.
    var legacy = try JSONSerialization.jsonObject(with:first) as! ClaudeHooks.Object
    var groups = legacy["hooks"] as! ClaudeHooks.Object
    let questionEvents = ["PreToolUse":"question", "PostToolUse":"answered", "PostToolUseFailure":"answered"]
    for (event, verb) in questionEvents {
        let rules = groups.removeValue(forKey:event) as! [ClaudeHooks.Object]
        precondition(rules.count == 1)
        let matcher = rules[0]["matcher"] as! String
        for name in ["AskUserQuestion","ExitPlanMode","Bash","Edit","AskUserQuestionExtra"] {
            let match = name.range(of:matcher, options:.regularExpression) != nil
            precondition(match == (name == "AskUserQuestion" || name == "ExitPlanMode"))
        }
        let action = (rules[0]["hooks"] as! [ClaudeHooks.Object])[0]
        precondition(action["command"] as? String == ClaudeHooks.command(verb))
    }
    legacy["hooks"] = groups
    try JSONSerialization.data(withJSONObject:legacy).write(to:hooks.settings)
    let partial = try hooks.state()
    precondition(partial == .partial)
    try hooks.setEnabled(true)
    let upgraded = try Data(contentsOf:hooks.settings)
    precondition(upgraded == first)
    let backup = try String(contentsOf:folder.appendingPathComponent("settings.json.before-coral"), encoding:.utf8)
    precondition(backup == custom)
    try hooks.setEnabled(false)
    let expected = try JSONSerialization.jsonObject(with:Data(custom.utf8)) as! NSDictionary
    let actual = try JSONSerialization.jsonObject(with:Data(contentsOf:hooks.settings)) as! NSDictionary
    precondition(expected == actual)
    for invalid in ["{", "[]", #"{"hooks":"unknown"}"#, #"{"disableAllHooks":true}"#] {
        try Data(invalid.utf8).write(to:hooks.settings)
        do { try hooks.setEnabled(true); preconditionFailure("Should preserve invalid or disabled settings") }
        catch { let saved = try String(contentsOf:hooks.settings,encoding:.utf8); precondition(saved == invalid) }
    }
    try fm.removeItem(at:hooks.settings)
    try hooks.setEnabled(true)
    let fresh = try hooks.state()
    precondition(fresh == .on)
    for (_,verb,_) in ClaudeHooks.events {
        let cmd = ClaudeHooks.command(verb)
        precondition(cmd.contains("</dev/null") && cmd.contains("coral://" + verb))
        precondition(!cmd.contains("$") && !cmd.contains("http"))
    }
    print("Passed local hook setup, backup, repeat setup, removal and invalid-settings tests.")
 }
 static func main() throws {
    try checkHooks()
    var m = Motion()
    for i in 0...1500 {
        for mode in [false,true] {
            for hold in [false,true] {
                if i%115==0 {m.tap(Double(i)*0.1,holding: hold)}
                let (name,shift) = m.sample(Double(i)*0.1,reduced:mode)
                precondition(abs(shift) <= 6 && FileManager.default.fileExists(atPath: "Art/"+name+".png"))
            }
        }
    }
    m.tap(151)
    precondition(m.sample(151.4,reduced:false).0=="jump_r")
    let outside = m.sample(153, reduced:false).1
    m.tap(153,holding:true)
    precondition(m.sample(153,reduced:false).1 == outside)
    precondition(m.sample(153.1 + Double(abs(outside)) * 0.1,reduced:false).0=="happy_r")
    precondition(m.sample(274,reduced:false).0.hasPrefix("sleep"))
    m.tap(275)
    precondition(m.sample(275.1,reduced:false).0=="wake_r")
    m.tap(400,holding:true)
    precondition(m.sample(400.1,reduced:false).0=="happy_r")
    // Attention: shows even when asleep, blinks now and then, and stops when cleared or after the limit.
    var a = Motion()
    a.tap(0)
    precondition(a.sample(500,reduced:false).0.hasPrefix("sleep"))
    a.callForAttention(500)
    precondition(a.sample(500.0,reduced:false).0=="alert1_r")
    precondition(a.sample(500.3,reduced:false).0=="alert1_r")
    precondition(a.sample(502.35,reduced:false).0=="alert2_r")
    precondition(a.sample(502.65,reduced:false).0=="alert1_r")
    precondition(a.sample(502.35,reduced:true).0=="alert1_r")
    a.tap(501,holding:true)
    precondition(a.sample(501.1,reduced:false).0=="happy_r")
    precondition(a.sample(503,reduced:false).0.hasPrefix("alert"))
    for i in 0...600 { precondition(FileManager.default.fileExists(atPath:"Art/"+a.sample(503+Double(i)*0.1,reduced:i%2==0).0+".png")) }
    precondition(!a.wantsAttention(500+Motion.attentionLimit+1))
    precondition(!a.sample(500+Motion.attentionLimit+1,reduced:false).0.hasPrefix("alert"))
    a.clearAttention(510)
    precondition(!a.wantsAttention(511) && !a.sample(511,reduced:false).0.hasPrefix("alert"))
    // Done: check mark for 5 seconds (one blink), then back to walking; "!" takes over.
    var d = Motion()
    d.tap(0)
    d.celebrate(1000)
    precondition(d.sample(1000.1,reduced:false).0=="done1_r")
    precondition(d.sample(1002.55,reduced:false).0=="done2_r")
    precondition(d.sample(1002.55,reduced:true).0=="done1_r")
    precondition(d.sample(1004.9,reduced:false).0=="done1_r")
    let after = d.sample(1005.1,reduced:false).0
    precondition(!after.hasPrefix("done") && !after.hasPrefix("sleep") && !after.hasPrefix("alert"))
    d.celebrate(1100)
    d.callForAttention(1101)
    precondition(d.sample(1101.1,reduced:false).0=="alert1_r" && !d.showingDone(1101.1))
    d.celebrate(1102)
    precondition(!d.wantsAttention(1102) && d.sample(1102.1,reduced:false).0=="done1_r")
    // Coral walks back to the middle before showing "!" or a check mark, then walks on from there.
    var e = Motion()
    e.tap(0)
    precondition(e.sample(20,reduced:false).1 == 6)
    e.callForAttention(20)
    precondition(e.sample(20.0,reduced:false) == ("walk1_l", 6))
    precondition(e.sample(20.35,reduced:false) == ("walk4_l", 3))
    precondition(e.sample(20.65,reduced:false) == ("alert1_r", 0))
    precondition(e.sample(20.0,reduced:true) == ("alert1_r", 0))
    e.clearAttention(30)
    let resumed = e.sample(30.05,reduced:false)
    precondition(resumed.0.hasPrefix("walk") && abs(resumed.1) <= 1)
    var f = Motion()
    f.tap(0)
    precondition(f.sample(6,reduced:false).1 == -6)
    f.celebrate(6)
    precondition(f.sample(6.15,reduced:false) == ("walk2_r", -5))
    precondition(f.sample(6.65,reduced:false) == ("done1_r", 0))
    precondition(f.sample(11.5,reduced:false) == ("done1_r", 0))
    let walkedOn = f.sample(11.7,reduced:false)
    precondition(walkedOn.0.hasPrefix("walk") && abs(walkedOn.1) <= 1)
    var previous = -6
    for i in 0...200 {
        let x = f.sample(6 + Double(i) * 0.1, reduced:false).1
        precondition(abs(x - previous) <= 1)   // never jumps across the strip
        previous = x
    }
    for side in ["_r","_l"] { for f in ["alert1","alert2","done1","done2"] { precondition(FileManager.default.fileExists(atPath:"Art/"+f+side+".png")) } }
    let source = try! String(contentsOfFile:"main.swift", encoding:.utf8)
    precondition(source.contains("button.action = #selector(openClaude)"))
    precondition(source.components(separatedBy:"openApplication(at:").count == 2)
    precondition(source.contains("case \"notify\": notify("))
    precondition(source.contains("case \"done\": done("))
    // Interrupt the patrol at every phase, then interrupt each new animation.
    // Sample at subframe resolution to catch one-off jumps at route boundaries.
    typealias Action = (inout Motion, Double) -> Void
    let actions: [Action] = [
        { $0.tap($1) }, { $0.tap($1, holding:true) }, { $0.callForAttention($1) },
        { $0.celebrate($1) }, { $0.clearAttention($1) },
        { $0.clearAttention($1); $0.tap($1) },
        { $0.clearAttention($1); $0.tap($1, holding:true) }
    ]
    var count = 0
    for phase in 0..<84 {
        let start = 1.03 + Double(phase) / 10
        for first in actions {
            for second in actions {
                var pet = Motion()
                pet.tap(0)
                var last = pet.sample(start, reduced:false).1
                first(&pet, start)
                for i in 0...350 {
                    let time = start + Double(i)/50
                    if i == 13 { second(&pet, time) }
                    _ = pet.expireDone(time)
                    let frame = pet.sample(time, reduced:false)
                    precondition(abs(frame.1 - last) <= 1 && abs(frame.1) <= 6,
                                 "phase \(phase), frame \(i), \(last) -> \(frame)")
                    if frame.1 != 0 { precondition(["walk","idle","blink"].contains { frame.0.hasPrefix($0) }) }
                    last = frame.1
                    count += 1
                }
            }
        }
    }
    // Sleep, wake and delayed render ticks, including a tap during the walk to bed.
    for event in 0...6 {
        var pet = Motion()
        pet.tap(0)
        var last = pet.sample(119.5,reduced:false).1
        for step in 0...250 {
            let time = 119.5 + Double(step)/50
            if step == 36 { actions[event](&pet,time) }
            let x = pet.sample(time,reduced:false).1
            precondition(abs(x-last) <= 1)
            last = x
        }
    }
    var slow = Motion()
    slow.tap(0)
    var t = 0.0
    var x = 0
    for i in 0..<10000 {
        t += [0.1,0.11,0.09,0.1,0.03,0.2,0.6,0.09,0.33][i%9]
        if i % 27 == 0 { actions[(i/27)%actions.count](&slow,t) }
        let frame = slow.displayFrame(t, reduced:false)
        precondition(abs(frame.1 - x) <= 1 && abs(frame.1) <= 6)
        x = frame.1
    }
    var sleeping = Motion()
    sleeping.tap(0)
    precondition(sleeping.sample(120.9, reduced:false).0.hasPrefix("sleep"))
    sleeping.tap(121)
    precondition(sleeping.sample(121.1, reduced:false) == ("wake_r",0))
    precondition(sleeping.sample(121.51, reduced:false).1 == 0)
    var pending = Motion()
    pending.tap(0)
    pending.tap(2,holding:true)
    pending.celebrate(2.2)
    precondition(pending.sample(4.2,reduced:false).0.hasPrefix("done"))
    precondition(pending.sample(9.14,reduced:false).0.hasPrefix("done"))
    precondition(pending.sample(9.16,reduced:false).1 == 0)
    precondition(source.contains("case \"question\": notify("))
    precondition(source.contains("guard !questionPending, motion.wantsAttention(now)"))
    precondition(!source.contains("frontmostApplication"))
    print("Passed \(count) transition samples, 10000 delayed frames, sleep and existing app checks.")
 }
}
