import AppKit
import ImageIO
import PawgressCore

/// The pictures of one creature in one style. All of them are on one sheet, and showing another one only moves the part of it that is visible. So nothing has to be drawn while the app runs.
public enum Sheet {
    /// The size of a creature at the notch, in points. The panel shows it twice as large.
    public static let size = CGSize(width: 27, height: 31)
    /// Pictures that follow each other.
    struct Clip {
        var pictures: [Int]
        var seconds: Double

        init(_ pictures: Range<Int>, seconds: Double) { (self.pictures, self.seconds) = (Array(pictures), seconds) }

        /// Half as many pictures in the same time.
        var calmer: Clip {
            var clip = self
            clip.pictures = stride(from: 0, to: pictures.count, by: 2).map { pictures[$0] }
            return clip
        }
    }

    // Every sheet has the same pictures in the same places. Has to match "Art/creatures.py" and "scripts/draw.py".
    static let columns = 12, rows = 8
    static let work = Clip(0..<12, seconds: 1), jump = Clip(12..<28, seconds: 1.4), done = Clip(28..<36, seconds: 2.4), rest = Clip(36..<60, seconds: 6)
    static let sleep = Clip(60..<72, seconds: 4), wait = Clip(72..<84, seconds: 1), stopped = Clip(84..<96, seconds: 2)

    /// The part of the sheet with one picture.
    static func part(_ index: Int) -> CGRect {
        let width = 1 / CGFloat(columns), height = 1 / CGFloat(rows)
        return CGRect(x: CGFloat(index % columns) * width, y: 1 - CGFloat(index / columns + 1) * height, width: width, height: height)
    }

    /// In the app, the pictures are in the bundle. The tools for development run in the project's folder.
    static let folder = Bundle.main.url(forResource: "Pictures", withExtension: nil) ?? URL(fileURLWithPath: "Art/Pictures")

    static func image(_ name: String) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(name + ".webp") as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    /// Pixels need no larger sheet: each dot just gets twice as large.
    static func image(_ pet: Preferences.Pet, large: Bool) -> CGImage? {
        image("\(pet.agent.rawValue)-\(pet.style.rawValue)" + (pet.style == .pixel ? "" : large ? "-large" : "-small"))
    }

    /// Every creature in every style, for the settings.
    @MainActor public static let samples: [Agent: [Style: NSImage]] = {
        guard let sheet = image("samples") else { return [:] }
        let width = sheet.width / Style.allCases.count, height = sheet.height / Agent.allCases.count
        var result: [Agent: [Style: NSImage]] = [:]
        for (row, agent) in Agent.allCases.enumerated() {
            for (column, style) in Style.allCases.enumerated() {
                guard let part = sheet.cropping(to: CGRect(x: column * width, y: row * height, width: width, height: height)) else { continue }
                result[agent, default: [:]][style] = NSImage(cgImage: part, size: CGSize(width: width / 2, height: height / 2))
            }
        }
        return result
    }()
}
