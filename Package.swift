// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Jarvis",
    platforms: [.macOS(.v14)],
    targets: [
        // La lógica pura (entender órdenes, tareas, resumen, instrucciones al modelo).
        // Solo conoce Foundation: no puede importar pantallas, voz ni Recordatorios.
        .target(
            name: "JarvisCore",
            path: "Sources/JarvisCore"
        ),
        // La app: pantallas, voz, Recordatorios, calendario y el cliente del modelo.
        .executableTarget(
            name: "Jarvis",
            dependencies: ["JarvisCore"],
            path: "Sources/Jarvis"
        ),
        // Pruebas automáticas de la lógica pura. Se corren con: swift test
        .testTarget(
            name: "JarvisCoreTests",
            dependencies: ["JarvisCore"],
            path: "Tests/JarvisCoreTests"
        ),
    ]
)
