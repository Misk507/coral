import Foundation
@main struct Test {
 static func main(){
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
    m.tap(153,holding:true)
    precondition(m.sample(153.1,reduced:false).0=="happy_r")
    precondition(m.sample(274,reduced:false).0.hasPrefix("sleep"))
    m.tap(275)
    precondition(m.sample(275.1,reduced:false).0=="wake_r")
    m.tap(400,holding:true)
    precondition(m.sample(400.1,reduced:false).0=="happy_r")
    let source = try! String(contentsOfFile:"main.swift", encoding:.utf8)
    precondition(source.contains("button.action = #selector(openClaude)"))
    precondition(source.components(separatedBy:"openApplication(at:").count == 2)
    print("Motion, sleep, heart and button binding checks passed.")
 }
}
