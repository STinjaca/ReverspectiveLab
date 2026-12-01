//  PanelControl.swift — ReverspectiveLab
//  El inspector (la columna derecha), en cuatro secciones: Inversión,
//  Oclusión (v0.6), Medidor y Capas. Desde v0.5 solo tiene lo que se usa de verdad (R24); las
//  demostraciones de hitos pasados quedaron como argumentos de lanzamiento,
//  y la autoprueba en "Ayuda → Autoprueba…".
//
//  Reglas de diseño (ver también `Componentes.swift`):
//  - Ningún número dentro de un título: los números van en su columna de
//    ancho fijo, así el panel no salta al cambiar un valor.
//  - Nada aparece ni desaparece según la vista: lo que no aplica se
//    desactiva y dice por qué.
//  - Lo que se ve mientras se orbita (θ, θ′, si la ilusión se sostiene)
//    está sobre el visor (`IndicadorVisor`), no aquí.

import Charts
import SwiftUI

struct PanelControl: View {
    /// `@Bindable` deja sacar bindings (`$estado.parametros.s`) de una clase
    /// `@Observable`, para conectarla a deslizadores y toggles.
    @Bindable var estado: EstadoVisor

    private var esPieza: Bool { estado.modo != .escena }

    var body: some View {
        Form {
            inversion
            oclusion
            medidor
            capas
        }
        .formStyle(.grouped)
    }

    // MARK: - Inversión

    private var inversion: some View {
        Section {
            // lp> panel-estrategia
            Picker("Estrategia", selection: $estado.parametros.estrategia) {
                ForEach(Estrategia.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .help("Global: una homografía para toda la escena. Por objeto: cada objeto gira alrededor de su propio pivote. Híbrida: entre las dos, según s_orden.")
            FilaDeslizador(titulo: "s", valor: $estado.parametros.s, rango: -1...1,
                           rotulos: ["escena", "cuadro", "inversa"],
                           ayuda: "De G0 a G1: −1 es la escena, 0 un cuadro plano y 1 la reverspectiva. Desde C la imagen no cambia.")
            // Siempre presente (para que nada se mueva); solo se usa en la híbrida.
            FilaDeslizador(titulo: "s_orden", valor: $estado.parametros.sOrdenHibrida, rango: -1...1,
                           rotulos: ["por objeto", "", "global"],
                           ayuda: "Cuánto se invierte el orden entre objetos: −1 = como Por objeto; igual a s = como Global.")
                .disabled(estado.parametros.estrategia != .hibrida)
            // lp< panel-estrategia
        } header: {
            Text("Inversión")
        } footer: {
            Text(pie)
        }
    }

    /// El pie de Inversión: qué hacer si no se ve la pieza, y los `s`
    /// propios que haya (vienen de `--s-objeto`).
    private var pie: String {
        guard esPieza else { return "Pasa a Pieza (⌘2) para ver la inversión." }
        let propios = estado.sPorObjeto.sorted { $0.key < $1.key }
            .map { "\($0.key) = \(String(format: "%.2f", $0.value))" }
        return "Desde C la imagen no cambia: orbita para ver la pieza."
            + (propios.isEmpty ? "" : " s propio: " + propios.joined(separator: ", ") + ".")
    }

    // MARK: - Oclusión

    // lp> panel-oclusion
    /// Quién tapa a quién en la pieza (R30). Cambiarla no mueve la
    /// geometría: θ, θ′ y el medidor quedan igual; solo cambia el dibujo.
    private var oclusion: some View {
        Section {
            Picker("Oclusión", selection: $estado.opcionesMalla.oclusion) {
                ForEach(Oclusion.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .help("Física: como una pieza real, lo invertido puede tapar. Original: el z-buffer usa la distancia de la escena, y lo que estaba más cerca de C siempre gana.")
            Toggle("Capas por objeto", isOn: $estado.opcionesMalla.capasPorObjeto)
                .disabled(estado.opcionesMalla.oclusion != .original)
                .help("Cada objeto se compara con su propia foto: aparece lo que otro objeto le tapaba a C (el piso debajo del cubo). Solo con oclusión Original.")
            Toggle("Ver huecos", isOn: $estado.opcionesMalla.verHuecos)
                .help("Pinta de magenta lo que el visor ve y C nunca vio (el piso detrás del cubo).")
            HStack {
                Text("Huecos")
                Spacer()
                ValorNumerico(valor: estado.huecos?.porcentaje, decimales: 1, unidad: "%")
                Button("Medir") { estado.pedidoHuecos += 1 }
                    .help("Cuenta qué parte de la pieza en pantalla es hueco, desde donde está el visor.")
            }
        } header: {
            Text("Oclusión")
        } footer: {
            Text(pieOclusion)
        }
        .disabled(estado.modo != .malla)
    }
    /// Qué significa la oclusión elegida y, si hay, dónde se midieron los huecos.
    private var pieOclusion: String {
        let que = estado.opcionesMalla.oclusion == .fisica
            ? "Como una pieza construida: desde un lado, el piso puede tapar al cubo. Las capas piden Original: en una pieza real lo escondido quedaría delante."
            : "Solo en pantalla: gana lo que estaba más cerca de C en la escena."
        guard let theta = estado.huecos?.theta else { return que }
        return que + String(format: " Huecos medidos en θ = %.0f°.", theta)
    }
    // lp< panel-oclusion

    // MARK: - Medidor

    // lp> panel-medidor
    /// El medidor de ilusión (R21). θ y θ′ están sobre el visor; aquí va lo
    /// que necesita más espacio: el error, el umbral, θ_max y la curva.
    private var medidor: some View {
        let m = esPieza ? estado.medicion : nil
        let (neg, pos) = MedidorIlusion.thetaMax(estado.curvaIlusion, umbral: estado.umbralIlusion)
        return Section {
            FilaDato(titulo: "Error en este punto", valor: m?.errorGrados, unidad: "°")
            FilaDato(titulo: "θ′ / θ", valor: m.flatMap { abs($0.theta) > 0.5 ? $0.thetaAparente / $0.theta : nil })
            HStack {
                Text("θ_max predicho")
                Spacer()
                Text(!esPieza ? "—" : estado.curvaIlusion.isEmpty ? "midiendo…" : textoThetaMax(neg, pos))
                    .monospacedDigit()
                    .frame(width: 96, alignment: .trailing)
            }
            FilaDeslizador(titulo: "Umbral", valor: $estado.umbralIlusion, rango: 0.1...5,
                           decimales: 1, unidad: "°",
                           ayuda: "Error a partir del cual se considera rota la ilusión. Es una hipótesis: calibrarla con personas es la pregunta de investigación.")
            curva
        } header: {
            Text("Medidor de ilusión")
        } footer: {
            Text("θ′/θ negativo: la escena gira al revés y te sigue. El error es lo que un observador quieto no alcanza a explicar.")
        }
        .disabled(!esPieza)
    }

    /// La curva del error (°) contra θ (°), siempre del mismo alto (también
    /// vacía). Las unidades van en el rótulo de arriba y no como etiquetas de
    /// los ejes de Charts: con `chartXAxisLabel` y `chartYAxisLabel` la
    /// consola imprimía un aviso de Charts sobre el `anchor` (R21.3).
    private var curva: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Error (°) según θ (°)").font(.caption).foregroundStyle(.secondary)
            Chart {
                ForEach(estado.curvaIlusion, id: \.theta) { m in
                    LineMark(x: .value("θ", m.theta), y: .value("Error", m.errorGrados))
                }
                RuleMark(y: .value("Umbral", estado.umbralIlusion))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.secondary)
                if let m = estado.medicion, esPieza, abs(m.theta) <= 30 {
                    RuleMark(x: .value("θ actual", m.theta))
                        .foregroundStyle(.orange)
                }
            }
            .chartXScale(domain: -30...30)
            // Los rótulos se declaran a mano, con anclas estándar: con los
            // de Charts por defecto la consola imprimía un aviso sobre un
            // `anchor` (R21.3). `.aligned` mete los rótulos de los extremos
            // dentro del área: sin él, el "30" del borde no se dibujaba.
            .chartXAxis {
                AxisMarks(preset: .aligned, values: [-30, -15, 0, 15, 30]) { _ in
                    AxisGridLine()
                    AxisValueLabel(anchor: .top)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing) { _ in
                    AxisGridLine()
                    AxisValueLabel(anchor: .leading)
                }
            }
            .frame(height: 110)
            .opacity(esPieza && !estado.curvaIlusion.isEmpty ? 1 : 0.3)
            .overlay {
                if esPieza && estado.curvaIlusion.isEmpty {
                    Text("Midiendo la curva…").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// "±7°" si es igual a los dos lados; si no, "−7° · +8°". Un lado que no
    /// se rompe dentro del barrido sale como "> 30°".
    private func textoThetaMax(_ neg: Float?, _ pos: Float?) -> String {
        func t(_ x: Float?, _ signo: String) -> String { x.map { "\(signo)\(Int($0.rounded()))°" } ?? "> 30°" }
        if Int(neg?.rounded() ?? -1) == Int(pos?.rounded() ?? -1) { return pos == nil ? "> 30°" : t(pos, "±") }
        return "\(t(neg, "−")) · \(t(pos, "+"))"
    }
    // lp< panel-medidor

    // MARK: - Capas

    private var capas: some View {
        Section {
            // Un toggle por capa, sacado de la tabla `CapaDebug`.
            ForEach(CapaDebug.allCases, id: \.self) { capa in
                Toggle(isOn: capaEncendida(capa)) {
                    HStack(spacing: 8) {
                        Circle().fill(color(capa)).frame(width: 8, height: 8)
                        Text(capa.rawValue)
                    }
                }
            }
        } header: {
            Text("Capas")
        }
    }

    /// Un binding a "esta capa está en el conjunto": SwiftUI necesita un
    /// `Binding<Bool>` por toggle y el estado guarda un `Set`.
    private func capaEncendida(_ capa: CapaDebug) -> Binding<Bool> {
        Binding(get: { estado.capasDebug.contains(capa) },
                set: { encendida in
                    if encendida { estado.capasDebug.insert(capa) } else { estado.capasDebug.remove(capa) }
                })
    }

    /// El color de la capa, opaco, para la muestra del panel.
    private func color(_ capa: CapaDebug) -> Color {
        Color(red: Double(capa.color.x), green: Double(capa.color.y), blue: Double(capa.color.z))
    }
}
