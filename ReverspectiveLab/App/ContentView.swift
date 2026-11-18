//  ContentView.swift — ReverspectiveLab
//  La ventana: el visor ocupa todo, la barra de herramientas tiene lo que
//  se cambia a cada rato (escena, vista, Ir a C) y el inspector de la
//  derecha tiene el resto (ver `PanelControl`).

import SwiftUI

struct ContentView: View {
    /// `@State` hace que el estado viva lo mismo que la ventana, y no se
    /// cree de nuevo cada vez que SwiftUI recalcula `body`.
    @State private var estado = EstadoVisor()
    /// El inspector abierto o cerrado; se recuerda entre sesiones.
    @AppStorage("inspector.visible") private var mostrarInspector = true

    var body: some View {
        // lp> visor-con-id
        // `.id(escena)`: cuando cambia la escena, SwiftUI descarta esta vista
        // y crea otra, con su propio Renderer (fotos, pivotes, autoprueba).
        // Es la forma más simple de "reconstruir todo" sin que el Renderer
        // tenga que saber cambiar de escena.
        MetalView(estado: estado)
            .id(estado.escena)
            .frame(minWidth: 640, minHeight: 480)
        // lp< visor-con-id
            .overlay(alignment: .topLeading) {
                IndicadorVisor(estado: estado).padding(12)
            }
            .overlay(alignment: .bottomLeading) {
                if estado.mostrarFotos { etiquetasMiniaturas }
            }
            .overlay {
                if estado.cargandoEscena { avisoCargando }
            }
            .navigationTitle(estado.escena.nombre)
            .toolbar { barraDeHerramientas }
            .inspector(isPresented: $mostrarInspector) {
                PanelControl(estado: estado)
                    .inspectorColumnWidth(min: 300, ideal: 320, max: 400)
            }
            .background { atajosDeVista }
    }

    // MARK: - Barra de herramientas

    // lp> barra-herramientas
    @ToolbarContentBuilder private var barraDeHerramientas: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Picker("Escena", selection: escenaElegida) {
                ForEach(CatalogoEscenas.ordenMenu, id: \.self) { Text($0.nombre).tag($0) }
            }
            .pickerStyle(.menu)
            .help("La escena G0. Cambiarla vuelve a tomar las fotos desde C.")
        }
        ToolbarItem(placement: .principal) {
            Picker("Vista", selection: $estado.modo) {
                Text("Escena").tag(ModoVista.escena)
                Text("Pieza (foto)").tag(ModoVista.pieza)
                Text("Pieza (malla)").tag(ModoVista.malla)
            }
            .pickerStyle(.segmented)
            .help("⌘1 escena · ⌘2 pieza con la foto pegada · ⌘3 pieza como malla transformada")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { estado.irAC() } label: { Label("Ir a C", systemImage: "scope") }
                .keyboardShortcut("0")
                .help("Poner el visor en C (⌘0): desde ahí la pieza se ve igual que la escena")
            Button { estado.reiniciarOrbita() } label: {
                Label("Reiniciar órbita", systemImage: "arrow.uturn.backward")
            }
            .help("Volver a la línea de C sin cambiar el zoom")
            Toggle(isOn: $estado.mostrarFotos) {
                Label("Fotos de C", systemImage: "photo.on.rectangle")
            }
            .keyboardShortcut("f", modifiers: [.command, .shift])
            .help("Mostrar las fotos de C: color, distancia e ID (⇧⌘F)")
            Button { mostrarInspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.right") }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .help("Mostrar u ocultar el inspector (⌥⌘I)")
        }
    }
    // lp< barra-herramientas

    /// La escena del selector. Al elegir otra, primero se muestra el aviso
    /// y un instante después se cambia: armar la escena bloquea el hilo
    /// principal unos segundos (fotos y autoprueba), y si se cambiara de
    /// inmediato el aviso no alcanzaría a dibujarse.
    private var escenaElegida: Binding<CatalogoEscenas> {
        Binding(get: { estado.escena },
                set: { nueva in
                    guard nueva != estado.escena else { return }
                    estado.cargandoEscena = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { estado.escena = nueva }
                })
    }

    /// ⌘1, ⌘2 y ⌘3 para las vistas. Los segmentos de un picker no aceptan
    /// atajos, así que van en botones invisibles.
    private var atajosDeVista: some View {
        HStack {
            Button("Escena") { estado.modo = .escena }.keyboardShortcut("1")
            Button("Pieza (foto)") { estado.modo = .pieza }.keyboardShortcut("2")
            Button("Pieza (malla)") { estado.modo = .malla }.keyboardShortcut("3")
        }
        .opacity(0)
        .accessibilityHidden(true)
    }

    // MARK: - Avisos y etiquetas

    private var avisoCargando: some View {
        VStack(spacing: 8) {
            ProgressView()
            Text("Tomando las fotos desde C…").font(.callout)
        }
        .padding(20)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
    }

    /// Los nombres de las miniaturas, encima de cada una. Las miniaturas las
    /// dibuja Metal; el texto es más fácil en SwiftUI. Las dos partes usan las
    /// mismas medidas en puntos (`Miniaturas.lado`, …) para quedar alineadas.
    private var etiquetasMiniaturas: some View {
        HStack(alignment: .top, spacing: Miniaturas.separacion) {
            ForEach(Miniaturas.nombres, id: \.self) { nombre in
                Text(nombre)
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.black.opacity(0.6), in: .rect(cornerRadius: 3))
                    .padding(3)
                    .frame(width: Miniaturas.lado, height: Miniaturas.lado, alignment: .topLeading)
            }
        }
        .padding(Miniaturas.margen)
        .allowsHitTesting(false)    // que los gestos sigan llegando a la vista Metal
    }
}

#Preview {
    ContentView()
}
