import SwiftUI

@main struct ReverspectiveLab: App {
    /// El estado vive aquí, y no en la ventana, porque lo comparten varias
    /// ventanas: la principal, la de la autoprueba y la del experimento.
    @State private var estado = EstadoVisor()
    /// `respuestas.txt` (R27), también compartido: lo escriben la ventana
    /// Experimento y el comando "Registrar ruptura" (⌘R).
    @State private var archivo = ArchivoRespuestas()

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
        // El visor se abre siempre al arrancar. Sin esto, si la app se cerró
        // con solo la Autoprueba o el Experimento abiertos, macOS restauraba
        // esas ventanas y no la principal: no había visor ni Renderer.
        .defaultLaunchBehavior(.presented)
        .commands {
            CommandGroup(after: .help) { BotonAutoprueba() }
            // lp> menu-experimento
            CommandMenu("Experimento") {
                BotonVentanaExperimento()
                // ⌘R funciona con cualquier ventana al frente: mientras se
                // hace la prueba, al frente está el visor.
                Button("Registrar ruptura") { registrarRuptura(estado: estado, archivo: archivo) }
                    .keyboardShortcut("r")
                    .disabled(estado.modo == .escena)
            }
            // lp< menu-experimento
        }

        // La autoprueba y los datos de las fotos, fuera del inspector (R24):
        // son para revisar, no para usar a cada rato.
        Window("Autoprueba", id: VentanaAutoprueba.id) {
            VentanaAutoprueba(estado: estado)
        }
        .defaultSize(width: 520, height: 560)
        // Las ventanas auxiliares no vuelven solas al reabrir la app.
        .restorationBehavior(.disabled)

        Window("Experimento", id: VentanaExperimento.id) {
            VentanaExperimento(estado: estado, archivo: archivo)
        }
        .defaultSize(width: 460, height: 720)
        .restorationBehavior(.disabled)
    }
}

/// "Experimento → Abrir ventana" (⌘E).
private struct BotonVentanaExperimento: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Abrir ventana…") { openWindow(id: VentanaExperimento.id) }
            .keyboardShortcut("e")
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
