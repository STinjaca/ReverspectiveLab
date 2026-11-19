//  VentanaAutoprueba.swift — ReverspectiveLab
//  "Ayuda → Autoprueba…": lo que antes era la sección Diagnóstico del
//  inspector. Son datos para revisar que todo está bien (los chequeos de
//  arranque y los pivotes de la escena), no para usar mientras se mira la
//  pieza; por eso viven en una ventana aparte (R24).

import SwiftUI

struct VentanaAutoprueba: View {
    static let id = "autoprueba"
    let estado: EstadoVisor

    var body: some View {
        Form {
            Section {
                if estado.autoprueba.isEmpty {
                    Text("La autoprueba corre solo en Debug.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(estado.autoprueba, id: \.nombre) { chequeo in
                        VStack(alignment: .leading, spacing: 2) {
                            Label(chequeo.nombre, systemImage: chequeo.paso ? "checkmark.circle.fill" : "xmark.octagon.fill")
                                .foregroundStyle(chequeo.paso ? Color.primary : Color.red)
                                .symbolRenderingMode(.multicolor)
                            Text(chequeo.detalle)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                }
            } header: {
                Text(resumen)
            }

            Section("Pivotes de \(estado.escena.nombre)") {
                pivotes
            }
        }
        .formStyle(.grouped)
    }

    private var resumen: String {
        let pasaron = estado.autoprueba.filter(\.paso).count
        return estado.autoprueba.isEmpty ? "Autoprueba de arranque"
            : "Autoprueba de arranque: \(pasaron) de \(estado.autoprueba.count)"
    }

    /// La mediana de z de toda la foto (el D de la homografía) y la de cada
    /// objeto (los pivotes de la estrategia por objeto).
    @ViewBuilder private var pivotes: some View {
        if let todos = estado.pivotes {
            let z = todos.profundidad
            FilaDato(titulo: "D (mediana de z, global)", valor: z.global, decimales: 3, unidad: " m")
            ForEach(z.porObjeto.keys.sorted(), id: \.self) { id in
                FilaDato(titulo: estado.nombresObjetos[id] ?? "ID \(id)",
                         valor: z.porObjeto[id]!, decimales: 3, unidad: " m")
            }
        } else {
            Text("Cargando…").foregroundStyle(.secondary)
        }
    }
}
