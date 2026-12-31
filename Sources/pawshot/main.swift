import AppKit
import PawgressArt
import PawgressCore

/// Prints what the readers see right now.
func printStatus() {
    let now = Date()
    let statuses = Watcher().read(now: now)
    print(String(format: "read in %.0f ms", Date().timeIntervalSince(now) * 1000))
    for agent in Agent.allCases {
        let status = statuses[agent]!
        print("\n\(agent.name): \(Mood(status, now: now).rawValue), \(status.workingCount) working" + (status.canGoOn(now: now).map { ", can go on \($0.formatted())" } ?? ""))
        for limit in status.limits { print("  \(limit.name): \(Int((limit.left * 100).rounded()))% left, resets \(limit.resets?.formatted() ?? "after the next use"), seen \(limit.seen.formatted())") }
        for chat in status.recent {
            let (word, date): (String, Date) = switch chat.state {
            case .working(let since): ("working since", since)
            case .waiting(let since): ("waiting since", since)
            case .ended(let at, let failed): (failed ? "failed at" : "finished at", at)
            }
            if now.timeIntervalSince(date) < 3 * 86400 { print("  \(chat.id.prefix(8))  \(word) \(date.formatted(date: .numeric, time: .standard))  \(chat.title.prefix(50))") }
        }
    }
}

/// Asks the agents' own programs for the limits, like the app does.
func printAnswers() {
    for agent in Agent.allCases {
        let start = Date(), limits = Asker().ask(agent)
        print(String(format: "\(agent.name), after %.1f s:", Date().timeIntervalSince(start)), limits?.map { "\($0.name) \(Int(($0.left * 100).rounded()))% left, resets \($0.resets?.formatted() ?? "after the next use")" }.joined(separator: "; ") ?? "no answer")
    }
}

func save(_ image: CGImage, to path: String) throws {
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

func canvas(_ width: Int, _ height: Int) -> CGContext {
    CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

/// Makes the app's icon in all its sizes.
func drawIcon(to folder: String) throws {
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: "Art/Pictures/icon.webp") as CFURL, nil), let icon = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw CocoaError(.fileReadNoSuchFile) }
    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let context = canvas(points * scale, points * scale)
            context.interpolationQuality = .high
            context.draw(icon, in: CGRect(x: 0, y: 0, width: points * scale, height: points * scale))
            try save(context.makeImage()!, to: folder + "/icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png")
        }
    }
}

/// Draws the notch, closed and open, with one creature in each of the given moods, on a make-believe desktop.
@MainActor
func drawNotch(to path: String, moods: [[Mood]], preferences: Preferences, chosen: Agent?) throws {
    let now = Date()
    func state(_ mood: Mood) -> Chat.State {
        switch mood {
        case .working: .working(since: now - 754)
        case .waiting: .waiting(since: now - 60)
        case .cheering: .ended(at: now - 130, failed: false)
        case .resting: .ended(at: now - 760, failed: false)
        case .asleep: .ended(at: now - 4430, failed: false)
        case .faded: .ended(at: now - 19 * 3600, failed: false)
        case .dizzy: .ended(at: now - 900, failed: true)
        }
    }
    let titles = ["Tidy up the photo importer", "Write tests for the parser and fix the ones that fail", "Plan the trip to Kyoto"]
    let limits = [
        [Limit(name: "5h", left: 0.78, resets: now + 11_000, seen: now), Limit(name: "week", left: 0.75, resets: now + 400_000, seen: now)],
        [Limit(name: "5h", left: 0.08, resets: now + 2000, seen: now), Limit(name: "week", left: 0.89, resets: now + 500_000, seen: now)],
        [Limit(name: "5h", left: 1, resets: nil, seen: now - 9000), Limit(name: "week", left: 0.88, resets: now + 300_000, seen: now - 9000)],
    ]
    var statuses: [Agent: AgentStatus] = [:]
    for (i, agent) in Agent.allCases.enumerated() {
        statuses[agent] = AgentStatus(chats: moods[i % moods.count].enumerated().map { Chat(id: "a\($0)", title: titles[(i + $0) % 3], state: state($1), stop: $1 == .dizzy ? LimitStop(until: now + 2000) : nil) } + [Chat(id: "b", title: titles[(i + 1) % 3], state: .ended(at: now - 9000 * Double(i + 1), failed: false)), Chat(id: "c", title: titles[(i + 2) % 3], state: .ended(at: now - 90_000 * Double(i + 1), failed: false))], limits: limits[i].map { moods[i % moods.count].first == .dizzy && $0.name == "5h" ? Limit(name: "5h", left: 0, resets: now + 2000, seen: now) : $0 })
    }
    let scale: CGFloat = 2, size = NotchView(notch: CGSize(width: 185, height: 32), preferences: preferences).frame.size
    let context = canvas(Int(size.width * scale) * 2, Int(size.height * scale))
    context.scaleBy(x: scale, y: scale)
    let sky = CGGradient(colorsSpace: nil, colors: [CGColor(red: 0.98, green: 0.8, blue: 0.67, alpha: 1), CGColor(red: 0.75, green: 0.73, blue: 0.95, alpha: 1)] as CFArray, locations: nil)!
    context.drawLinearGradient(sky, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: 0, y: size.height - 320), options: .drawsAfterEndLocation)
    for open in [false, true] {
        let view = NotchView(notch: CGSize(width: 185, height: 32), preferences: preferences)
        let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        view.setScale(scale)
        view.show(statuses, checked: now, now: now)
        view.setOpen(open)
        if open, let chosen { view.choose(chosen) }
        func draw(_ layer: CALayer) { layer.contentsScale = scale; layer.displayIfNeeded(); layer.sublayers?.forEach(draw) }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        draw(view.layer!)
        context.saveGState()
        context.translateBy(x: open ? size.width : 0, y: 0)
        view.layer!.render(in: context)
        // That has the black shape. The cards are drawn by views, and the creatures stand in front of them.
        let words = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        words.size = size
        view.cacheDisplay(in: view.bounds, to: words)
        context.draw(words.cgImage!, in: view.bounds)
        for creature in view.layer!.sublayers! where creature.zPosition > 0 {
            context.saveGState()
            context.translateBy(x: creature.frame.minX, y: creature.frame.minY)
            creature.render(in: context)
            context.restoreGState()
        }
        context.restoreGState()
    }
    try save(context.makeImage()!, to: path)
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch (arguments.first, arguments.count) {
case ("status", 1): printStatus()
case ("ask", 1): printAnswers()
case ("film", 2): try MainActor.assumeIsolated { try film(to: arguments[1]) }
case ("icon", 2): try drawIcon(to: arguments[1])
case ("notch", 3...5):
    let moods = arguments[2].split(separator: ",").map { $0.split(separator: "+").compactMap { Mood(rawValue: String($0)) } }
    let preferences = try arguments.count > 3 ? JSONDecoder().decode(Preferences.self, from: Data(arguments[3].utf8)) : Preferences()
    try MainActor.assumeIsolated { try drawNotch(to: arguments[1], moods: moods.isEmpty ? [[.working]] : moods, preferences: preferences, chosen: arguments.count > 4 ? Agent(rawValue: arguments[4]) : nil) }
default:
    print("""
    usage: pawshot status
           pawshot ask
           pawshot film <folder>
           pawshot icon <folder.iconset>
           pawshot notch <file.png> <mood,mood,mood> [preferences as JSON] [agent to click]
    several chats of one agent: working+waiting
    moods: \(Mood.allCases.map(\.rawValue).joined(separator: " "))
    """)
}
