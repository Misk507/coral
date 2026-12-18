import AppKit

@MainActor
final class CoralApp: NSObject, NSApplicationDelegate {
    private let id = NSTouchBarItem.Identifier("local.Coral.ControlStrip.pet")
    private lazy var pet = NSCustomTouchBarItem(identifier: id)
    private let button = NSButton(frame: NSRect(x:0,y:0,width:40,height:30))
    private let menuIcon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel = NSWindow(contentRect: NSRect(x:0,y:0,width:420,height:266), styleMask:[.titled,.closable], backing:.buffered, defer:false)
    private let state = NSTextField(labelWithString:"Connecting to the Control Strip…")
    private let info = NSTextField(wrappingLabelWithString:"")
    private let preview = NSImageView()
    private var attached = false
    private var frames = [String:NSImage]()
    private var rendered = [String:NSImage]()
    private var motion = Motion()
    private var timer: Timer?
    private var lastKey = ""
    private var checkedAt = 0.0
    private var ignoreUntil: TimeInterval = 0
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_ note: Notification) {
        for url in Bundle.main.urls(forResourcesWithExtension:"png",subdirectory:nil) ?? [] {
            guard let img = NSImage(contentsOf:url) else {continue}
            img.size = NSSize(width:24,height:24)
            img.isTemplate = false
            frames[url.deletingPathExtension().lastPathComponent]=img
        }
        motion.tap(now)
        menuIcon.button?.image = frames["idle_r"]?.copy() as? NSImage
        menuIcon.button?.image?.size = NSSize(width:19,height:19)
        menuIcon.button?.toolTip = "Coral • Touch Bar"
        let menu = NSMenu()
        func add(_ title:String,_ action:Selector,_ key:String="") {
            let item = menu.addItem(withTitle:title,action:action,keyEquivalent:key)
            item.target = self
        }
        add("Coral on the Touch Bar",#selector(showWindow))
        menu.addItem(.separator())
        add("Open Claude",#selector(openClaude))
        add("Jump",#selector(jump))
        add("Show a heart",#selector(heart))
        add("Refresh Control Strip",#selector(reconnect))
        menu.addItem(.separator())
        add("Quit Coral",#selector(quit),"q")
        menuIcon.menu = menu
        let appMenu = NSMenu()
        let rootItem = appMenu.addItem(withTitle:"Coral", action:nil, keyEquivalent:"")
        rootItem.submenu = menu.copy() as? NSMenu
        NSApp.mainMenu = appMenu

        button.imagePosition = .imageOnly
        button.isBordered = false
        button.imageScaling = .scaleProportionallyDown
        button.setButtonType(.momentaryChange)
        button.setAccessibilityLabel("Coral. Tap to open Claude, hold for a heart.")
        button.target = self
        button.action = #selector(openClaude)
        button.widthAnchor.constraint(equalToConstant:40).isActive=true
        let press = NSPressGestureRecognizer(target:self,action:#selector(held(_:)))
        press.allowedTouchTypes = .direct
        press.minimumPressDuration = 0.5
        button.addGestureRecognizer(press)
        pet.view = button
        pet.customizationLabel = "Coral"
        tick()
        buildWindow()
        reconnect()
        // At login, the Control Strip can finish starting after the menu bar.
        for delay in [4.0, 12.0, 30.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.button.window == nil, !self.pet.isVisible else { return }
                self.reconnect()
            }
        }
        let timer = Timer(timeInterval:0.10,repeats:true){ [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.02
        RunLoop.main.add(timer,forMode:.common)
        self.timer=timer
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(woke(_:)),name:NSWorkspace.didWakeNotification,object:nil)
    }

    private func buildWindow() {
        panel.title="Coral"
        panel.isReleasedWhenClosed=false
        panel.center()
        let root=panel.contentView!
        func place(_ v:NSView,_ x:Int,_ y:Int,_ w:Int,_ h:Int) {
            v.frame=NSRect(x:x,y:y,width:w,height:h)
            root.addSubview(v)
        }
        let bar=NSView()
        bar.wantsLayer=true
        bar.layer?.backgroundColor=NSColor.black.cgColor
        bar.layer?.cornerRadius=9
        place(bar,22,189,68,54)
        preview.frame=NSRect(x:4,y:4,width:60,height:46)
        preview.imageScaling = .scaleProportionallyUpOrDown
        bar.addSubview(preview)
        let title = NSTextField(labelWithString:"Coral")
        title.font = .systemFont(ofSize:22,weight:.bold)
        place(title,104,215,295,29)
        state.font = .systemFont(ofSize:13,weight:.medium)
        place(state,105,191,303,21)
        info.textColor = .secondaryLabelColor
        info.font = .systemFont(ofSize:13)
        place(info,23,101,376,76)
        let actions=NSStackView(views:[
            NSButton(title:"Open Claude",target:self,action:#selector(openClaude)),
            NSButton(title:"Heart",target:self,action:#selector(heart)),
            NSButton(title:"Refresh",target:self,action:#selector(reconnect)),
            NSButton(title:"Hide Window",target:self,action:#selector(hidePanel))
        ])
        actions.spacing=6
        actions.distribution = .fillProportionally
        place(actions,19,44,382,32)
        let hint=NSTextField(labelWithString:"Use the peach menu bar icon to reopen this window or quit.")
        hint.font = .systemFont(ofSize:12)
        hint.textColor = .secondaryLabelColor
        place(hint,23,15,380,20)
    }

    private func status() {
        let visible = pet.isVisible
        let connected = button.window != nil
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier:"Toxblh.MTMR").isEmpty
        let line: String
        let detail: String
        if !attached {
            line="Control Strip unavailable"
            detail="This macOS session does not expose the Touch Bar interface."
        } else if running {
            line="MTMR is running"
            detail="Quit MTMR to let Apple show app shortcuts and the Control Strip. Your saved MTMR preset stays intact."
        } else if visible || (connected && button.window?.isVisible == true && !button.visibleRect.isEmpty) {
            line="Connected to the Control Strip"
            detail="Tap Coral to open Claude, even when Coral is asleep. Hold for half a second to see a heart without opening Claude."
        } else {
            line="Waiting for the Control Strip"
            detail="Check that App Controls and Show Control Strip are enabled in Keyboard settings. If the strip is expanded, collapse it to see Coral."
        }
        if state.stringValue != line {state.stringValue=line}
        if info.stringValue != detail {info.stringValue=detail}
    }

    private func tick() {
        if panel.isVisible && now - checkedAt > 0.8 { status(); checkedAt=now }
        let (name,offset)=motion.sample(now,reduced:NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        let key=name+String(offset)
        if key==lastKey {return}
        guard let source=frames[name] else {return}
        if rendered[key] == nil {
            rendered[key]=NSImage(size:NSSize(width:36,height:24),flipped:false){ _ in
                NSGraphicsContext.current?.imageInterpolation = .none
                source.draw(in:NSRect(x:6+offset,y:0,width:24,height:24))
                return true
            }
        }
        button.image=rendered[key]
        preview.image=rendered[key]
        lastKey=key
    }
    @objc func held(_ sender:NSPressGestureRecognizer) {
        switch sender.state {
        case .began:
            ignoreUntil = .infinity
            heart()
        case .ended, .cancelled:
            ignoreUntil = now + 0.18
        default: break
        }
    }

    private func showClaudeError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Couldn’t open Claude"
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc func openClaude() {
        guard now >= ignoreUntil else { return }
        jump()
        let workspace = NSWorkspace.shared
        let bundleID = "com.anthropic.claudefordesktop"
        let installed = URL(fileURLWithPath: "/Applications/Claude.app", isDirectory: true)
        let target = Bundle(url: installed)?.bundleIdentifier == bundleID
            ? installed : workspace.urlForApplication(withBundleIdentifier: bundleID)
        guard let target else {
            showClaudeError("Claude Desktop could not be found on this Mac.")
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.createsNewApplicationInstance = false
        workspace.openApplication(at: target, configuration: config) { [weak self] _, error in
            if let error {
                DispatchQueue.main.async { self?.showClaudeError(error.localizedDescription) }
            }
        }
    }
    @objc func jump(){ if now>=ignoreUntil {motion.tap(now);tick()} }
    @objc func heart(){ motion.tap(now,holding:true);tick() }
    @objc func woke(_ note:Notification){ if attached {CoralSet(id.rawValue,true)} }
    @objc func reconnect(){
        guard CoralAvailable() else {return}
        detach()
        NSTouchBarItem.addSystemTrayItem(pet)
        CoralSet(id.rawValue,true)
        attached=true
        DispatchQueue.main.asyncAfter(deadline:.now()+0.9){[weak self] in
            guard let self, self.attached else {return}
            if !self.pet.isVisible { CoralSet(self.id.rawValue,true) }
        }
    }
    private func detach(){
        if attached {
            CoralSet(id.rawValue,false)
            NSTouchBarItem.removeSystemTrayItem(pet)
            attached=false
        }
    }
    @objc func showWindow(){ status(); panel.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true) }
    @objc func hidePanel(){ panel.orderOut(nil) }
    @objc func quit(){NSApp.terminate(nil)}
    func applicationWillTerminate(_ n:Notification){timer?.invalidate(); detach()}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {showWindow();return true}
}
let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { CoralApp() }
app.delegate=delegate
app.setActivationPolicy(.accessory)
app.run()
