import AppKit

@MainActor
final class CoralApp: NSObject, NSApplicationDelegate {
    private let id = NSTouchBarItem.Identifier("local.Coral.ControlStrip.pet")
    private lazy var pet = NSCustomTouchBarItem(identifier: id)
    private let button = NSButton(frame: NSRect(x:0,y:0,width:40,height:30))
    private let menuIcon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel = NSWindow(contentRect: NSRect(x:0,y:0,width:420,height:338), styleMask:[.titled,.closable], backing:.buffered, defer:false)
    private let state = NSTextField(labelWithString:"Connecting to the Control Strip…")
    private let info = NSTextField(wrappingLabelWithString:"")
    private let preview = NSImageView()
    private let hooks = ClaudeHooks()
    private let hookSwitch = NSButton(checkboxWithTitle:"Claude Code alerts",target:nil,action:nil)
    private let hookInfo = NSTextField(wrappingLabelWithString:"")
    private var attached = false
    private var frames = [String:NSImage]()
    private var rendered = [String:NSImage]()
    private var motion = Motion()
    private var timer: Timer?
    private var lastKey = ""
    private var checkedAt = 0.0
    private var ignoreUntil: TimeInterval = 0
    private let claudeID = "com.anthropic.claudefordesktop"
    /// App to open when Coral is tapped during an alert (nil means Claude Desktop).
    private var attentionTarget: String?
    private var attentionMessage = ""
    private var questionPending = false
    private var pendingURLs = [URL]()
    private var launched = false
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    // Draw the menu icon separately so the Touch Bar keeps its full-color sprites.
    private static func menuPet() -> NSImage {
        let icon = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { _ in
            let parts = [NSRect(x: 3, y: 4, width: 14, height: 9),
                         NSRect(x: 1, y: 6, width: 18, height: 3)]
                + [4, 7, 11, 14].map { NSRect(x: $0, y: 2, width: 2, height: 2) }
            // A thin dark edge keeps the white silhouette legible on light wallpapers.
            NSColor.black.withAlphaComponent(0.38).setFill()
            for part in parts { part.insetBy(dx: -0.5, dy: -0.5).fill() }
            NSColor.white.setFill()
            for part in parts { part.fill() }
            NSColor.black.setFill()
            for x in [5, 13] { NSRect(x: x, y: 8, width: 2, height: 3).fill() }
            return true
        }
        icon.isTemplate = false
        return icon
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        for url in Bundle.main.urls(forResourcesWithExtension:"png",subdirectory:nil) ?? [] {
            guard let img = NSImage(contentsOf:url) else {continue}
            img.size = NSSize(width:24,height:24)
            img.isTemplate = false
            frames[url.deletingPathExtension().lastPathComponent]=img
        }
        motion.tap(now)
        menuIcon.button?.image = Self.menuPet()
        menuIcon.button?.toolTip = "Coral • Touch Bar"
        let menu = NSMenu()
        func add(_ title:String,_ action:Selector,_ key:String="") {
            let item = menu.addItem(withTitle:title,action:action,keyEquivalent:key)
            item.target = self
        }
        add("Coral on the Touch Bar",#selector(showWindow))
        menu.addItem(.separator())
        add("Open Claude",#selector(openClaude))
        add("Clear Alert",#selector(clearAlert))
        add("Test Alert",#selector(testAlert))
        add("Test Question",#selector(testQuestion))
        add("Test Done",#selector(testDone))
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
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(activated(_:)),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        launched = true
        let waiting = pendingURLs
        pendingURLs = []
        for url in waiting { handle(url) }
    }

    // MARK: coral:// messages
    // coral://notify?message=Claude%20is%20done&open=com.apple.Terminal
    // coral://clear   coral://hop   coral://heart

    func application(_ application: NSApplication, open urls: [URL]) {
        if launched {
            for url in urls { handle(url) }
        } else {
            pendingURLs += urls
        }
    }

    private func handle(_ url: URL) {
        guard url.scheme?.lowercased() == "coral" else { return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ key: String) -> String? {
            guard let item = items.first(where: { $0.name == key }),
                  let text = item.value, !text.isEmpty else { return nil }
            return text
        }
        switch (url.host ?? "").lowercased() {
        case "notify": notify(message: value("message"), open: value("open"))
        case "question": notify(message: "Claude is waiting for your input", open: nil, question: true)
        case "answered":
            if questionPending { clearAlert() }
        case "done": done(message: value("message"), open: value("open"))
        case "clear": clearAlert()
        case "hop", "jump": jump()
        case "heart": heart()
        default: break
        }
    }

    private func cleanBundleID(_ raw: String?) -> String? {
        guard let raw, raw.count <= 200 else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        return raw.unicodeScalars.allSatisfy({ allowed.contains($0) }) ? raw : nil
    }

    private func notify(message: String?, open: String?, question: Bool = false) {
        // A delayed permission notification must not replace a pending question.
        if questionPending && motion.wantsAttention(now) && !question { return }
        questionPending = question
        let target = cleanBundleID(open)
        attentionTarget = target
        attentionMessage = String((message ?? "Claude needs you").prefix(120))
        motion.callForAttention(now)
        updateLabel()
        tick()
    }

    private func done(message: String?, open: String?) {
        questionPending = false
        attentionTarget = cleanBundleID(open)
        attentionMessage = String((message ?? "Claude is done").prefix(120))
        motion.celebrate(now)
        updateLabel()
        tick()
    }

    @objc func testDone() { sendTest("done") }

    // Exercise the same local URL delivery used by Claude Code.
    private func sendTest(_ verb: String) {
        guard let url = URL(string:"coral://" + verb) else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        NSWorkspace.shared.open([url], withApplicationAt:Bundle.main.bundleURL, configuration:config) {
            [weak self] _, error in
            if let error {
                DispatchQueue.main.async { self?.showClaudeError(error.localizedDescription) }
            }
        }
    }

    @objc func clearAlert() {
        guard motion.attentionSince != nil || motion.doneUntil != nil else { return }
        questionPending = false
        motion.clearAttention(now)
        attentionTarget = nil
        attentionMessage = ""
        updateLabel()
        tick()
    }

    @objc func testAlert() { sendTest("notify") }
    @objc func testQuestion() { sendTest("question") }

    @objc func activated(_ note: Notification) {
        guard !questionPending, motion.wantsAttention(now),
              let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.bundleIdentifier == (attentionTarget ?? claudeID) else { return }
        clearAlert()
    }

    private func updateLabel() {
        if motion.wantsAttention(now) || motion.showingDone(now) {
            button.setAccessibilityLabel("Coral: \(attentionMessage). Tap to open it.")
            menuIcon.button?.toolTip = "Coral • \(attentionMessage)"
        } else {
            button.setAccessibilityLabel("Coral. Tap to open Claude, hold for a heart.")
            menuIcon.button?.toolTip = "Coral • Touch Bar"
        }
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
        place(bar,22,261,68,54)
        preview.frame=NSRect(x:4,y:4,width:60,height:46)
        preview.imageScaling = .scaleProportionallyUpOrDown
        bar.addSubview(preview)
        let title = NSTextField(labelWithString:"Coral")
        title.font = .systemFont(ofSize:22,weight:.bold)
        place(title,104,287,295,29)
        state.font = .systemFont(ofSize:13,weight:.medium)
        place(state,105,263,303,21)
        info.textColor = .secondaryLabelColor
        info.font = .systemFont(ofSize:13)
        place(info,23,194,376,60)
        hookSwitch.target = self
        hookSwitch.action = #selector(toggleHooks)
        place(hookSwitch,22,157,376,25)
        hookInfo.font = .systemFont(ofSize:12)
        hookInfo.textColor = .secondaryLabelColor
        place(hookInfo,24,85,374,66)
        let actions=NSStackView(views:[
            NSButton(title:"Open Claude",target:self,action:#selector(openClaude)),
            NSButton(title:"Heart",target:self,action:#selector(heart)),
            NSButton(title:"Refresh",target:self,action:#selector(reconnect)),
            NSButton(title:"Hide Window",target:self,action:#selector(hidePanel))
        ])
        actions.spacing=6
        actions.distribution = .fillProportionally
        place(actions,19,44,382,32)
        let hint=NSTextField(labelWithString:"Use the white menu bar icon to reopen this window or quit.")
        hint.font = .systemFont(ofSize:12)
        hint.textColor = .secondaryLabelColor
        place(hint,23,15,380,20)
    }

    private func refreshHooks() {
        do {
            let mode = try hooks.state()
            hookSwitch.isEnabled = true
            hookSwitch.state = mode == .on ? .on : .off
            switch mode {
            case .on:
                hookInfo.stringValue = "Connected for local Code sessions. Start a new session to see alerts. Uncheck to remove Coral’s hooks."
            case .off:
                hookInfo.stringValue = "Add local hooks to ~/.claude/settings.json for all local Code projects. Only completion and attention signals reach Coral."
            case .partial:
                hookInfo.stringValue = "Update available. Check this box to include questions and plan reviews."
            }
        } catch {
            hookSwitch.isEnabled = false
            hookInfo.stringValue = error.localizedDescription
        }
    }
    @objc private func toggleHooks() {
        do { try hooks.setEnabled(hookSwitch.state == .on) }
        catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t update Claude Code alerts"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
        refreshHooks()
    }

    private func status() {
        let visible = pet.isVisible
        let connected = button.window != nil
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier:"Toxblh.MTMR").isEmpty
        let line: String
        let detail: String
        if motion.showingDone(now) {
            line="Done: \(attentionMessage)"
            detail="Coral shows the check mark for five seconds, then goes back to walking. Tap it to open the app."
        } else if motion.wantsAttention(now) {
            line="Waiting: \(attentionMessage)"
            detail = questionPending
                ? "The alert stays visible while you switch apps. Answer in Claude, tap Coral, or choose Clear Alert to dismiss it."
                : "Tap Coral to open it, or choose Clear Alert in the menu. Coral stops when you switch to that app."
        } else if !attached {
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
        if motion.attentionSince != nil && !motion.wantsAttention(now) { clearAlert(); return }
        if motion.expireDone(now) {
            updateLabel()
        }
        if panel.isVisible && now - checkedAt > 0.8 { status(); checkedAt=now }
        let (name,offset)=motion.displayFrame(now,reduced:NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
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
            clearAlert()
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
        let alerting = motion.wantsAttention(now) || motion.showingDone(now)
        let other = alerting ? attentionTarget : nil
        clearAlert()
        jump()
        let workspace = NSWorkspace.shared
        if let other, let url = workspace.urlForApplication(withBundleIdentifier: other) {
            launch(url)
            return
        }
        let installed = URL(fileURLWithPath: "/Applications/Claude.app", isDirectory: true)
        let target = Bundle(url: installed)?.bundleIdentifier == claudeID
            ? installed : workspace.urlForApplication(withBundleIdentifier: claudeID)
        guard let target else {
            showClaudeError("Claude Desktop could not be found on this Mac.")
            return
        }
        launch(target)
    }

    private func launch(_ target: URL) {
        let workspace = NSWorkspace.shared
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
    @objc func showWindow(){ refreshHooks(); status(); panel.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true) }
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
