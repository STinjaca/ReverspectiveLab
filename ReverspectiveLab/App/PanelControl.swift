//  PanelControl.swift — ReverspectiveLab
//  El inspector (la columna derecha). Lo que se mira o se toca a cada rato
//  va arriba (s, el medidor y las capas); lo que se toca poco (ajustes
//  de cada vista) y lo que es para revisar (pivotes, autoprueba) va abajo,
//  plegado.
//
//  Reglas de diseño (ver también `Componentes.swift`):
//  - Ningún número dentro de un título: los números van en su columna de
//    ancho fijo, así el panel no salta al cambiar un valor.
//  - Nada aparece ni desaparece según la vista: lo que no aplica se
//    desactiva y dice por qué. Así nada se mueve de lugar al cambiar de vista.
//  - Lo que se ve mientras se orbita (θ, θ′, si la ilusión se sostiene)
//    está sobre el visor (`IndicadorVisor`), no aquí.

import Charts
import SwiftUI

struct PanelControl: View {
    /// `@Bindable` deja sacar bindings (`$estado.modo`) de una clase
    /// `@Observable`, para conectarla a pickers y sliders.
    @Bindable var estado: EstadoVisor

    /// Si las secciones plegables están abiertas. `@AppStorage` lo guarda
    /// entre sesiones (en las preferencias de la app).
    @AppStorage("inspector.avanzado") private var avanzadoAbierto = false
    @AppStorage("inspector.diagnostico") private var diagnosticoAbierto = false

    private var esPieza: Bool { estado.modo != .escena }

    var body: some View {
        Form {
            inversion
            medidor
            capas
            avanzado
            diagnostico
        }
        .formStyle(.grouped)
    }

    // MARK: - Inversión

    private var inversion: some View {
        Section {
            FilaDeslizador(titulo: "s", valor: $estado.parametros.s, rango: -1...1,
                           rotulos: ["escena", "cuadro", "inversa"],
                           ayuda: "De G0 a G1: −1 es la escena, 0 un cuadro plano y 1 la reverspectiva. Desde C la imagen no cambia.")
        } header: {
            Text("Inversión")
        } footer: {
            Text(esPieza ? "Desde C la imagen no cambia: orbita para ver la pieza."
                         : "Elige Pieza (foto) o Pieza (malla) para ver la inversión.")
        }
    }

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

    /// La curva del error contra θ, siempre del mismo alto (también vacía).
    private var curva: some View {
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
        // Un margen a los lados para que los rótulos −30 y 30 no se corten.
        .chartXScale(domain: -30...30, range: .plotDimension(padding: 10))
        .chartXAxis { AxisMarks(values: [-30, -15, 0, 15, 30]) }
        .chartXAxisLabel("θ (°)")
        .chartYAxisLabel("error (°)")
        .frame(height: 110)
        .opacity(esPieza && !estado.curvaIlusion.isEmpty ? 1 : 0.3)
        .overlay {
            if esPieza && estado.curvaIlusion.isEmpty {
                Text("Midiendo la curva…").font(.caption).foregroundStyle(.secondary)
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

    // MARK: - Capas de debug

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
            Text("Capas de debug")
        } footer: {
            Text("Usan la homografía (1/z global) con el s de arriba.")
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

    // MARK: - Ajustes avanzados

    /// Los ajustes propios de cada vista. Siempre están todos; los de la
    /// vista que no está activa se ven desactivados.
    private var avanzado: some View {
        Section {
            DisclosureGroup("Ajustes avanzados", isExpanded: $avanzadoAbierto) {
                Group {
                    Text("Pieza (malla)").font(.subheadline.weight(.semibold))
                    Toggle("Corrección q de la textura", isOn: $estado.opcionesMalla.correccionQ)
                        .help("Posición homogénea H·X: la GPU interpola la textura lineal en G0. Apagado: se divide por q y la textura se tuerce dentro de cada triángulo.")
                    Toggle("Solo lo que ve C", isOn: $estado.opcionesMalla.soloLoQueVeC)
                        .help("Descartar lo que no está en la foto de distancia. Apagado: aparece la geometría escondida.")
                    FilaDeslizador(titulo: "Giro del pivote", valor: $estado.pivoteGiro, rango: -40...40,
                                   decimales: 0, unidad: "°")
                    FilaDeslizador(titulo: "Inclinación del pivote", valor: $estado.pivoteInclinacion,
                                   rango: -40...40, decimales: 0, unidad: "°")
                }
                .disabled(estado.modo != .malla)

                Group {
                    Text("Pieza (foto)").font(.subheadline.weight(.semibold))
                        .padding(.top, 6)
                    Picker("Estrategia", selection: $estado.parametros.estrategia) {
                        ForEach(Estrategia.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    FilaDeslizador(titulo: "s_orden", valor: $estado.parametros.sOrdenHibrida, rango: -1...1,
                                   ayuda: "Solo en la estrategia híbrida: −1 = como Por objeto, igual a s = como Global.")
                        .disabled(estado.parametros.estrategia != .hibrida)
                    Toggle("Mipmaps en la foto", isOn: $estado.mipmapsFoto)
                        .help("Apagado: la foto pegada hace moiré cuando la pieza se ve de lado.")
                    Toggle("Resaltar paredes", isOn: $estado.resaltarParedes)
                    FilaDeslizador(titulo: "τ (paredes)", valor: $estado.umbralPared, rango: 0.01...0.3,
                                   ayuda: "Diferencia relativa de d' entre vértices a partir de la cual un triángulo es pared.")
                    Toggle("Caras traseras en azul", isOn: $estado.marcarTraseras)
                }
                .disabled(estado.modo != .pieza)
            }
        }
    }

    // MARK: - Diagnóstico

    private var diagnostico: some View {
        Section {
            DisclosureGroup("Diagnóstico", isExpanded: $diagnosticoAbierto) {
                pivotes
                FilaDato(titulo: "Paredes", valor: estado.porcentajeParedes, decimales: 1, unidad: " %")
                FilaDato(titulo: "Recortados", valor: estado.porcentajeRecortados, decimales: 1, unidad: " %")
                autoprueba
            }
        }
    }

    /// Los pivotes que usa la estrategia elegida, en el espacio activo: D en
    /// la global; un pivote por objeto en la de por objeto; los dos en la
    /// híbrida.
    @ViewBuilder private var pivotes: some View {
        if let todos = estado.pivotes {
            let pivotes = todos.en(estado.parametros.espacio)
            // En 1/z los pivotes son medianas de z, no de d.
            let variable = estado.parametros.espacio == .distancia ? "" : " (z)"
            if estado.parametros.estrategia != .porObjeto {
                FilaDato(titulo: "Pivote D\(variable)", valor: pivotes.global, decimales: 3, unidad: " m")
            }
            if estado.parametros.estrategia != .global {
                ForEach(pivotes.porObjeto.keys.sorted(), id: \.self) { id in
                    FilaDato(titulo: "Pivote \(estado.nombresObjetos[id] ?? "ID \(id)")\(variable)",
                             valor: pivotes.porObjeto[id]!, decimales: 3, unidad: " m")
                }
            }
        }
    }

    /// Un renglón por chequeo; al pasar el cursor se ve el valor medido.
    @ViewBuilder private var autoprueba: some View {
        if estado.autoprueba.isEmpty {
            LabeledContent("Autoprueba", value: "solo en Debug")
        } else {
            let pasaron = estado.autoprueba.filter(\.paso).count
            LabeledContent("Autoprueba",
                           value: "\(pasaron == estado.autoprueba.count ? "✓" : "✗") \(pasaron)/\(estado.autoprueba.count)")
            ForEach(estado.autoprueba, id: \.nombre) { chequeo in
                Text("\(chequeo.paso ? "✓" : "✗") \(chequeo.nombre)")
                    .font(.caption)
                    .foregroundStyle(chequeo.paso ? Color.secondary : Color.red)
                    .help(chequeo.detalle)
            }
        }
    }
}
