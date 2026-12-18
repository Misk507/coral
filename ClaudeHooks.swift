import Foundation

/// Only event names are forwarded. The commands discard the hook input and
/// never interpolate project paths, prompts or model output.
struct ClaudeHooks {
    typealias Object = [String:Any]
    enum State { case on, off, partial }
    struct Problem: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    let settings: URL
    init(directory: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claude", isDirectory: true)) {
        settings = directory.appendingPathComponent("settings.json")
    }

    // Questions and plan reviews are tool calls. Notification alone can miss them.
    static let questionTools = "^(AskUserQuestion|ExitPlanMode)$"
    static let events = [
        ("PreToolUse", "question", questionTools),
        ("PostToolUse", "answered", questionTools),
        ("PostToolUseFailure", "answered", questionTools),
        ("Stop", "done", ""),
        ("Notification", "notify", "^(permission_prompt|elicitation_dialog|elicitation_url_dialog)$")
    ]

    static func command(_ event: String) -> String {
        "/usr/bin/open -g -b local.Coral.ControlStrip 'coral://\(event)' </dev/null >/dev/null 2>&1 || true"
    }

    private func read() throws -> (Data?, Object) {
        let fm = FileManager.default
        if (try? fm.destinationOfSymbolicLink(atPath: settings.path)) != nil {
            throw Problem("This settings file is a symbolic link. Configure the hooks manually.")
        }
        guard fm.fileExists(atPath:settings.path) else { return (nil, [:]) }
        let data = try Data(contentsOf:settings)
        guard let object = try JSONSerialization.jsonObject(with:data) as? Object else {
            throw Problem("Expected a JSON object in Claude Code settings.")
        }
        return (data,object)
    }

    private func groups(_ root: Object) throws -> Object {
        guard let raw = root["hooks"] else { return [:] }
        guard let hooks = raw as? Object else { throw Problem("Unrecognized hooks format.") }
        return hooks
    }

    func state() throws -> State {
        let root = try read().1
        let hooks = try groups(root)
        var found = 0
        for (event, verb, matcher) in Self.events {
            let entries = hooks[event] as? [Object] ?? []
            if entries.contains(where: { group in
                (group["matcher"] as? String ?? "") == matcher &&
                (group["hooks"] as? [Object] ?? []).contains {
                    $0["type"] as? String == "command" && $0["command"] as? String == Self.command(verb)
                }
            }) { found += 1 }
        }
        if found == 0 { return .off }
        return found == Self.events.count ? .on : .partial
    }

    func setEnabled(_ enable: Bool) throws {
        let (old, original) = try read()
        if enable && original["disableAllHooks"] as? Bool == true {
            throw Problem("Claude Code has all hooks disabled. Your settings were left unchanged.")
        }
        var root = original
        var hooks = try groups(root)
        for (event, verb, matcher) in Self.events {
            var entries = [Object]()
            if let raw = hooks[event] {
                guard let current = raw as? [Object] else { throw Problem("Unrecognized \(event) settings.") }
                for var group in current {
                    guard let items = group["hooks"] as? [Object] else {
                        throw Problem("Invalid hook group in \(event).")
                    }
                    let other = items.filter {
                        $0["type"] as? String != "command" || $0["command"] as? String != Self.command(verb)
                    }
                    if other.count == items.count { entries.append(group) }
                    else if !other.isEmpty { group["hooks"] = other; entries.append(group) }
                }
            }
            if enable {
                let action: Object = ["type":"command", "command":Self.command(verb), "timeout":5]
                var group: Object = ["hooks":[action]]
                if !matcher.isEmpty { group["matcher"] = matcher }
                entries.append(group)
            }
            if entries.isEmpty { hooks.removeValue(forKey:event) } else { hooks[event] = entries }
        }
        if hooks.isEmpty { root.removeValue(forKey:"hooks") } else { root["hooks"] = hooks }
        let format: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try JSONSerialization.data(withJSONObject:root, options:format) + Data([10])
        if old == data || (!enable && old == nil) { return }
        let fm = FileManager.default
        let dir = settings.deletingLastPathComponent()
        try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let temp = dir.appendingPathComponent(".coral-" + UUID().uuidString)
        guard fm.createFile(atPath:temp.path,contents:nil,attributes:[.posixPermissions:0o600]) else {
            throw Problem("Could not stage Claude Code settings.")
        }
        defer { try? fm.removeItem(at:temp) }
        try data.write(to:temp)
        if let old {
            let backup = dir.appendingPathComponent("settings.json.before-coral")
            if !fm.fileExists(atPath:backup.path) {
                try old.write(to:backup,options:.withoutOverwriting)
                try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:backup.path)
            }
        }
        guard try read().0 == old else { throw Problem("Settings changed. Please try again.") }
        if rename(temp.path, settings.path) != 0 { throw POSIXError(POSIXErrorCode(rawValue:errno) ?? .EIO) }
    }
}
