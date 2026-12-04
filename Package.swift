// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DeskTodo",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "DeskTodo", targets: ["DeskTodo"])
    ],
    targets: [
        .executableTarget(
            name: "DeskTodo",
            path: "Sources/DeskTodo",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
