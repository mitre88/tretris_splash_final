// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SplashKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "SplashCore", targets: ["SplashCore"]),
        .library(name: "SplashScene", targets: ["SplashScene"])
    ],
    targets: [
        // Reglas, gestos y disposición: sin interfaz ni reloj propio.
        .target(name: "SplashCore"),
        // Modelos 3D y física visual en RealityKit.
        .target(name: "SplashScene", dependencies: ["SplashCore"]),
        // Herramienta de Mac: revisa la escena y genera el icono sin simulador.
        .executableTarget(name: "scene-shot", dependencies: ["SplashCore", "SplashScene"]),
        .testTarget(name: "SplashCoreTests", dependencies: ["SplashCore"])
    ]
)
