import SwiftUI

@main struct ReverspectiveLab: App {
    /// El estado vive aquí, y no en la ventana, porque lo comparten dos
    /// ventanas: la principal y la de la autoprueba.
    @State private var estado = EstadoVisor()

    var body: some Scene {
        WindowGroup {
            ContentView(estado: estado)
        }
        // Grande desde el principio: el visor es lo importante, y el
        // inspector ocupa 320 puntos.
        .defaultSize(width: 1440, height: 900)
        // La ventana respeta el tamaño mínimo del contenido pero no crece
        // sola con él. Sin esto, al cambiar de escena la vista Metal nueva
        // pedía su tamaño ideal y la ventana se agrandaba más allá de la
        // pantalla, con el inspector cortado.
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .help) { BotonAutoprueba() }
        }

        // La autoprueba y los datos de las fotos, fuera del inspector (R24):
        // son para revisar, no para usar a cada rato.
        Window("Autoprueba", id: VentanaAutoprueba.id) {
            VentanaAutoprueba(estado: estado)
        }
        .defaultSize(width: 520, height: 560)
    }
}

/// "Ayuda → Autoprueba…" (⇧⌘A). Es una vista para poder leer `openWindow`
/// del entorno; los menús de `.commands` aceptan vistas.
private struct BotonAutoprueba: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Autoprueba…") { openWindow(id: VentanaAutoprueba.id) }
            .keyboardShortcut("a", modifiers: [.command, .shift])
    }
}
