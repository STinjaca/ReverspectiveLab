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
                    Text("Escena original").tag(ModoVista.escena)
                    Text("Pieza invertida").tag(ModoVista.pieza)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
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
                    Slider(value: $estado.parametros.s, in: 0...1)
                }
                .help("Cuánto se invierte el relieve: 0 = plano, 1 = inversión completa")
                // Solo la híbrida deja elegir s_orden; las otras lo fijan solas.
                if estado.parametros.estrategia == .hibrida {
                    LabeledContent("s_orden = \(estado.parametros.sOrdenHibrida, format: .number.precision(.fractionLength(2)))") {
                        Slider(value: $estado.parametros.sOrdenHibrida, in: -1...1)
                    }
                    .help("Cuánto se invierte el orden entre objetos: −1 = como Por objeto, igual a s = como Global")
                }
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
