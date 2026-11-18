import SwiftUI

@main struct ReverspectiveLab: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        // Grande desde el principio: el visor es lo importante, y el
        // inspector ocupa 320 puntos.
        .defaultSize(width: 1440, height: 900)
        // La ventana respeta el tamaño mínimo del contenido pero no crece
        // sola con él. Sin esto, al cambiar de escena la vista Metal nueva
        // pedía su tamaño ideal y la ventana se agrandaba más allá de la
        // pantalla, con el inspector cortado.
        .windowResizability(.contentMinSize)
    }
}
