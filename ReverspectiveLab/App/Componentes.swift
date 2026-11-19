//  Componentes.swift — ReverspectiveLab
//  Piezas pequeñas de interfaz que se repiten en el inspector y en el
//  indicador del visor.
//
//  La regla que siguen todas: **un número nunca cambia el ancho de nada**.
//  Van en su propia columna, con ancho fijo, alineados a la derecha y con
//  dígitos tabulares (todos del mismo ancho). Si el número estuviera dentro
//  del título ("s = 1,00"), cada cambio movería el resto de la fila.

import SwiftUI

// lp> valor-numerico
/// Un número con unidad, en una columna de ancho fijo.
struct ValorNumerico: View {
    let valor: Float?
    var decimales = 2
    var unidad = ""
    /// Ancho de la columna, en puntos. Alcanza para "−30,00°".
    var ancho: CGFloat = 64

    var body: some View {
        Group {
            if let valor {
                // Lo que se redondea a 0 se muestra como 0 y no como "−0,0".
                let limpio = abs(valor) < 0.5 * pow(10, -Float(decimales)) ? 0 : valor
                Text("\(limpio, format: .number.precision(.fractionLength(decimales)))\(unidad)")
            } else {
                Text("—")
            }
        }
        .monospacedDigit()
        .foregroundStyle(valor == nil ? .tertiary : .primary)
        .frame(width: ancho, alignment: .trailing)
    }
}
// lp< valor-numerico

// lp> fila-deslizador
/// Un deslizador con su título y su valor en una fila, y debajo, si se dan,
/// los rótulos de los extremos (y del medio). El valor nunca empuja al
/// título: está en `ValorNumerico`.
struct FilaDeslizador: View {
    let titulo: String
    @Binding var valor: Float
    let rango: ClosedRange<Float>
    var decimales = 2
    var unidad = ""
    /// Rótulos bajo la barra: izquierda, centro (opcional) y derecha.
    var rotulos: [String] = []
    var ayuda = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(titulo)
                Spacer()
                ValorNumerico(valor: valor, decimales: decimales, unidad: unidad)
            }
            Slider(value: $valor, in: rango)
                .labelsHidden()
            if !rotulos.isEmpty {
                HStack {
                    ForEach(Array(rotulos.enumerated()), id: \.offset) { i, r in
                        if i > 0 { Spacer() }
                        Text(r)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .help(ayuda)
    }
}
// lp< fila-deslizador

/// Un título con un número a la derecha, en columna fija.
struct FilaDato: View {
    let titulo: String
    let valor: Float?
    var decimales = 2
    var unidad = ""

    var body: some View {
        HStack {
            Text(titulo)
            Spacer()
            ValorNumerico(valor: valor, decimales: decimales, unidad: unidad)
        }
    }
}

// lp> estado-ilusion
/// En qué estado está la ilusión, para pintarlo igual en el indicador del
/// visor y en el inspector. Es una tabla: texto y color por caso.
enum EstadoIlusion {
    case escenaReal, cuadroPlano, seSostiene, seRompe, calculando, noAplica

    /// Clasifica una medición: `s` cerca de −1 es la escena tal cual y cerca
    /// de 0 es un cuadro; si no, decide el umbral.
    init(medicion: MedicionIlusion?, s: Float, umbral: Float, aplica: Bool) {
        if !aplica { self = .noAplica; return }
        if s < -0.98 { self = .escenaReal; return }
        if abs(s) < 0.02 { self = .cuadroPlano; return }
        guard let m = medicion else { self = .calculando; return }
        self = m.errorGrados > umbral ? .seRompe : .seSostiene
    }

    var texto: String {
        switch self {
        case .escenaReal:  "escena real"
        case .cuadroPlano: "cuadro plano"
        case .seSostiene:  "se sostiene"
        case .seRompe:     "se rompe"
        case .calculando:  "midiendo…"
        case .noAplica:    "solo en la pieza"
        }
    }

    var color: Color {
        switch self {
        case .seSostiene:  .green
        case .seRompe:     .red
        case .cuadroPlano: .orange
        case .escenaReal, .calculando, .noAplica: .secondary
        }
    }
}
// lp< estado-ilusion

/// Una píldora de color con el estado de la ilusión.
struct PildoraIlusion: View {
    let estado: EstadoIlusion

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(estado.color).frame(width: 7, height: 7)
            Text(estado.texto)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(estado.color.opacity(0.15), in: .capsule)
    }
}

// lp> pildora-camara
extension EstadoCamara {
    /// El color de la píldora: verde siguiendo, rojo con un problema.
    var color: Color {
        switch self {
        case .siguiendo:                 .green
        case .sinPermiso, .sinCamara:    .red
        case .buscandoCara:              .orange
        case .apagada, .pidiendoPermiso: .secondary
        }
    }
}

/// Una píldora con el estado de la cámara (R28), del mismo estilo que la de
/// la ilusión. Ancho fijo: pasar de "buscando cara" a "siguiendo" no cambia
/// el tamaño de nada.
struct PildoraCamara: View {
    let estado: EstadoCamara

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "camera.fill").imageScale(.small)
            Text(estado.texto)
        }
        .foregroundStyle(estado.color)
        .font(.caption.weight(.medium))
        .frame(width: 128, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(estado.color.opacity(0.15), in: .capsule)
    }
}
// lp< pildora-camara
