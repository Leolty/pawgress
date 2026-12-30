import AppKit
import Metal
import PawgressArt
import PawgressCore
import QuartzCore

/// Plays a short scene at the notch as in the app and saves what the Mac would show, 20 times a second. Nothing appears on the screen.
@MainActor
func film(to folder: String) throws {
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    let size = CGSize(width: 185, height: 32), scale: CGFloat = 2, height: CGFloat = 400
    let view = NotchView(notch: size, preferences: Preferences(), height: height), root = CALayer()
    root.anchorPoint = .zero
    root.bounds = CGRect(x: 0, y: 0, width: view.frame.width * scale, height: height * scale)
    root.sublayerTransform = CATransform3DMakeScale(scale, scale, 1)
    view.setScale(scale)
    // A layer can only be in a window or in the renderer, but views only draw in a window. So a twin in a window that is never shown draws the cards.
    let twin = NotchView(notch: size, preferences: Preferences(), height: height), window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = twin
    twin.setScale(scale)
    let sheet = CALayer()
    sheet.zPosition = 0.5 // In front of the black shape and behind the creatures.
    view.layer!.addSublayer(sheet)
    func cards() -> CGImage? {
        let panel = twin.subviews[0], bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(panel.bounds.width * scale), pixelsHigh: Int(panel.bounds.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = panel.bounds.size
        panel.cacheDisplay(in: panel.bounds, to: bitmap)
        return bitmap.cgImage
    }
    view.layer!.anchorPoint = .zero
    view.layer!.position = .zero
    root.addSublayer(view.layer!)
    let device = MTLCreateSystemDefaultDevice()!, queue = device.makeCommandQueue()!
    let kind = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(root.frame.width), height: Int(root.frame.height), mipmapped: false)
    kind.usage = [.renderTarget, .shaderRead]
    kind.storageMode = .shared
    let texture = device.makeTexture(descriptor: kind)!
    let renderer = CARenderer(mtlTexture: texture, options: [kCARendererColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, kCARendererMetalCommandQueue: queue])
    renderer.layer = root
    renderer.bounds = root.frame

    let start = Date(), old = start - 800
    var codex = Chat.State.working(since: old)
    func statuses(_ now: Date) -> [Agent: AgentStatus] {
        func limits(_ a: Double, _ b: Double) -> [Limit] { [Limit(name: "5h", left: a, resets: now + 11_000, seen: now), Limit(name: "week", left: b, resets: now + 400_000, seen: now)] }
        return [.claude: AgentStatus(chats: [Chat(id: "a", title: "Tidy up the photo importer", state: .working(since: old)), Chat(id: "b", title: "Rename the old icons", state: .ended(at: start - 9000, failed: false))], limits: limits(0.78, 0.75)),
                .gpt: AgentStatus(chats: [Chat(id: "a", title: "Write tests for the parser", state: codex), Chat(id: "b", title: "Explain this stack trace", state: .ended(at: start - 16_000, failed: false))], limits: limits(0.42, 0.89)),
                .gemini: AgentStatus(chats: [Chat(id: "a", title: "Plan the trip to Kyoto", state: .ended(at: start - 4430, failed: false))], limits: limits(1, 0.88))]
    }
    var acts: [(Double, () -> Void)] = [
        (1.2, { codex = .ended(at: Date(), failed: false) }),
        (4.0, { view.setOpen(true); CATransaction.flush(); twin.setOpen(true) }),
        (6.0, { view.choose(.gpt) }),
        (6.2, { twin.choose(.gpt) }),
        (8.0, { [view, twin].forEach { $0.setOpen(false) } }),
    ]
    [view, twin].forEach { $0.show(statuses(start), checked: start, now: start) }
    for frame in 0..<180 {
        let time = Double(frame) / 20
        RunLoop.main.run(until: start + time)
        while let (at, act) = acts.first, at <= time { act(); acts.removeFirst() }
        if view.isOpen, sheet.isHidden, let appear = view.subviews[0].layer?.animation(forKey: "opacity") { sheet.add(appear, forKey: "opacity") }
        for one in [view, twin] {
            one.show(statuses(Date()), checked: Date(), now: Date())
            one.layoutSubtreeIfNeeded()
        }
        func fresh(_ layer: CALayer) { layer.contentsScale = scale; layer.displayIfNeeded(); layer.sublayers?.forEach(fresh) }
        fresh(view.layer!)
        CATransaction.setDisableActions(true)
        sheet.isHidden = !view.isOpen
        if view.isOpen {
            sheet.frame = view.body
            sheet.contents = cards()
        }
        CATransaction.flush()
        let commands = queue.makeCommandBuffer()!, pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        commands.makeRenderCommandEncoder(descriptor: pass)!.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
        let done = queue.makeCommandBuffer()!
        done.commit()
        done.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: texture.width * texture.height * 4)
        texture.getBytes(&bytes, bytesPerRow: texture.width * 4, from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        let context = CGContext(data: &bytes, width: texture.width, height: texture.height, bitsPerComponent: 8, bytesPerRow: texture.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        // Metal starts at the top, Core Animation at the bottom.
        let picture = canvas(texture.width, texture.height)
        picture.translateBy(x: 0, y: CGFloat(texture.height))
        picture.scaleBy(x: 1, y: -1)
        picture.draw(context.makeImage()!, in: root.bounds)
        try save(picture.makeImage()!, to: folder + String(format: "/%03d.png", frame))
    }
}
