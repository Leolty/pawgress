// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Pawgress",
    platforms: [.macOS(.v14)],
    targets: [
        // Finds out what the agents are doing, from the files they keep on this Mac. No windows, no drawing.
        .target(name: "PawgressCore"),
        // The creatures, what a person can change about them, and the view at the notch. The pictures come from "Art".
        .target(name: "PawgressArt", dependencies: ["PawgressCore"]),
        // The app at the notch.
        .executableTarget(name: "Pawgress", dependencies: ["PawgressCore", "PawgressArt"]),
        // A tool for development: prints what the readers see and draws the app without running it.
        .executableTarget(name: "pawshot", dependencies: ["PawgressCore", "PawgressArt"]),
        .testTarget(name: "PawgressTests", dependencies: ["PawgressCore", "PawgressArt"]),
    ]
)
