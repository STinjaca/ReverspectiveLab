//  PanelControl.swift — ReverspectiveLab
//  El panel lateral con los controles de la demo: qué se ve, cómo se
//  invierte, dónde está el visor y los datos de la inversión.

import SwiftUI

struct PanelControl: View {
    /// `@Bindable` deja sacar bindings (`$estado.modo`) de una clase
    /// `@Observable`, para conectarla a pickers y sliders.
    @Bindable var estado: EstadoVisor

    var body: some View {
        Form {
            Section("Vista") {
                Picker("Vista", selection: $estado.modo) {
                    Text("Escena").tag(ModoVista.escena)
                    Text("Pieza (foto)").tag(ModoVista.pieza)
                    Text("Pieza (malla)").tag(ModoVista.malla)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if estado.modo == .pieza {
                    Toggle("Mipmaps en la foto", isOn: $estado.mipmapsFoto)
                        .help("Apagado: la foto pegada hace moiré cuando la pieza se ve de lado")
                }
            }

            Section("Inversión") {
                // Cambiar el espacio cambia `parametros`: el Renderer lo ve
                // distinto y recalcula la pieza, igual que con `s`.
                Picker("Espacio", selection: $estado.parametros.espacio) {
                    ForEach(EspacioInversion.allCases, id: \.self) { espacio in
                        Text(espacio.rawValue).tag(espacio)
                    }
                }
                .pickerStyle(.segmented)
                .help("Distancia: voltea la distancia radial (dobla los planos). 1/z: voltea el inverso de la profundidad (conserva los planos)")
                Picker("Estrategia", selection: $estado.parametros.estrategia) {
                    ForEach(Estrategia.allCases, id: \.self) { estrategia in
                        Text(estrategia.rawValue).tag(estrategia)
                    }
                }
                LabeledContent("s = \(estado.parametros.s, format: .number.precision(.fractionLength(2)))") {
                    Slider(value: $estado.parametros.s, in: -1...1)
                }
                .help("De G0 a G1: −1 = la escena, 0 = plano (un cuadro), 1 = inversión completa")
                // Solo la híbrida deja elegir s_orden; las otras lo fijan solas.
                if estado.parametros.estrategia == .hibrida {
                    LabeledContent("s_orden = \(estado.parametros.sOrdenHibrida, format: .number.precision(.fractionLength(2)))") {
                        Slider(value: $estado.parametros.sOrdenHibrida, in: -1...1)
                    }
                    .help("Cuánto se invierte el orden entre objetos: −1 = como Por objeto, igual a s = como Global")
                }
            }

            if estado.modo == .malla {
                malla
            }

            Section("Modo debug") {
                // Un toggle por capa, sacado de la tabla `CapaDebug`.
                ForEach(CapaDebug.allCases, id: \.self) { capa in
                    Toggle(isOn: capaEncendida(capa)) {
                        HStack {
                            Circle().fill(color(capa)).frame(width: 8, height: 8)
                            Text(capa.rawValue)
                        }
                    }
                }
                Text("Las guías usan la homografía (1/z global) con el s y el pivote de arriba.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Paredes") {
                Toggle("Resaltar paredes", isOn: $estado.resaltarParedes)
                LabeledContent("τ = \(estado.umbralPared, format: .number.precision(.fractionLength(2)))") {
                    Slider(value: $estado.umbralPared, in: 0.01...0.3)
                }
                .help("Diferencia relativa de d' entre vértices a partir de la cual un triángulo es pared")
                Toggle("Caras traseras en azul", isOn: $estado.marcarTraseras)
            }

            Section("Cámara") {
                HStack {
                    Button("Ir a C") { estado.irAC() }
                    Button("Reiniciar órbita") { estado.reiniciarOrbita() }
                }
                LabeledContent("θ") {
                    Text(estado.theta.map { "\($0, format: .number.precision(.fractionLength(1)))°" } ?? "—")
                        .monospacedDigit()
                }
            }

            Section("Datos") {
                pivotes
                LabeledContent("Paredes") {
                    Text("\(estado.porcentajeParedes, format: .number.precision(.fractionLength(1))) % de triángulos")
                        .monospacedDigit()
                }
                LabeledContent("Recortados") {
                    Text("\(estado.porcentajeRecortados, format: .number.precision(.fractionLength(1))) %")
                        .monospacedDigit()
                }
                autoprueba
            }
        }
        .formStyle(.grouped)
    }

    /// Controles de la vista malla (G0 → G1). Solo la homografía global:
    /// las estrategias por objeto e híbrida serían una H por pedazos.
    @ViewBuilder private var malla: some View {
        Section("Malla (G0 → G1)") {
            Text("Homografía global en 1/z: la estrategia y el espacio de arriba no aplican.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Toggle("Corrección q de la textura", isOn: $estado.opcionesMalla.correccionQ)
                .help("Posición homogénea H·X: la GPU interpola la textura lineal en G0. Apagado: se divide por q y la textura se tuerce dentro de cada triángulo")
            Toggle("Solo lo que ve C", isOn: $estado.opcionesMalla.soloLoQueVeC)
                .help("Descartar lo que no está en la foto de distancia. Apagado: aparece la geometría escondida")
            LabeledContent("Giro del pivote = \(estado.pivoteGiro, format: .number.precision(.fractionLength(0)))°") {
                Slider(value: $estado.pivoteGiro, in: -40...40)
            }
            LabeledContent("Inclinación = \(estado.pivoteInclinacion, format: .number.precision(.fractionLength(0)))°") {
                Slider(value: $estado.pivoteInclinacion, in: -40...40)
            }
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

    /// Los pivotes que usa la estrategia elegida, en el espacio elegido: D en
    /// la global; un d_b por objeto en la de por objeto; los dos en la híbrida.
    @ViewBuilder private var pivotes: some View {
        if let todos = estado.pivotes {
            let pivotes = todos.en(estado.parametros.espacio)
            // En 1/z los pivotes son medianas de z, no de d.
            let variable = estado.parametros.espacio == .distancia ? "" : " (z)"
            if estado.parametros.estrategia != .porObjeto {
                LabeledContent("Pivote D\(variable)") { distancia(pivotes.global) }
            }
            if estado.parametros.estrategia != .global {
                ForEach(pivotes.porObjeto.keys.sorted(), id: \.self) { id in
                    LabeledContent("Pivote \(estado.nombresObjetos[id] ?? "ID \(id)")\(variable)") {
                        distancia(pivotes.porObjeto[id]!)
                    }
                }
            }
        }
    }

    private func distancia(_ d: Float) -> some View {
        Text(d, format: .number.precision(.fractionLength(3))).monospacedDigit()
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
