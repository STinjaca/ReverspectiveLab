//  EscenaCubo.swift — ReverspectiveLab
//  La pieza clásica de Hughes: una caja vista de esquina sobre un piso.
//
//  Mundo: Y arriba, 1 unidad = 1 m. C en el origen mirando al centro del
//  cubo, un poco hacia abajo (10.8°), para que se vea la tapa.
//
//  Medidas: cubo de 1.2 m girado 45° alrededor de Y, centro en
//  (0, −0.8, −4.2), apoyado en el piso (y = −1.4). Piso de 8 × 8 m, de
//  z = −1 a z = −9. Arriba de la foto hay cielo (ID 0).
//
//  Qué ve C del cubo: la tapa y las dos caras que dan hacia +Z (la +Z
//  local y la −X local, después del giro). La arista entre esas dos caras
//  está en x = 0, sobre el plano vertical que contiene el eje de C, a
//  z = −4.2 + 0.6·√2 = −3.351.
//
//  Valor esperado en el centro: el rayo del centro va hacia el centro del
//  cubo y cruza esa arista a profundidad 3.351 en −Z; su distancia es
//  3.351 · |centro| / 4.2 = 3.412 (ver `distanciaCentro`).
//
//  Familias de paralelas: las dos direcciones horizontales del cubo (a ±45°)
//  tienen fugas a izquierda y derecha; en G1 las dos se vuelven puntos
//  reales. Como C mira 10.8° hacia abajo, el plano pivote (perpendicular a
//  su eje) no es vertical: las verticales también tienen fuga física, lejos
//  y por debajo de la pieza.

import MetalKit
import simd

enum EscenaCubo {
    static let idCubo: UInt16 = 1
    static let idPiso: UInt16 = 2

    static let centro: SIMD3<Float> = [0, -0.8, -4.2]
    static let lado: Float = 1.2
    static let giro: Float = .pi / 4
    static let pisoY: Float = -1.4

    /// Distancia de C a la arista frontal del cubo por el rayo del centro.
    static var distanciaCentro: Float {
        let semidiagonal: Float = lado / 2 * Float(2).squareRoot()
        let zCentro: Float = -centro.z
        let zArista: Float = zCentro - semidiagonal          // profundidad de la arista
        return zArista * simd_length(centro) / zCentro
    }

    static let chequeos = ChequeosEsperados(distanciaCentro: distanciaCentro, idCentro: idCubo,
                                            queHayEnElCentro: "arista frontal del cubo",
                                            idPiso: idPiso, hayFondo: true)

    static func crear(device: MTLDevice) throws -> Escena {
        let texturas = TexturasProcedurales(device: device)
        let cubo = Superficie(malla: try Construir.caja(SIMD3(repeating: lado), device: device),
                              modelo: traslacion(centro) * Construir.rotacionY(giro),
                              material: Material(textura: texturas.textura(.tablero)))
        // Ajedrez de cuadros de 0.5 m: la textura (2×2 cuadros) cada 1 m.
        let piso = Superficie(malla: try Construir.plano([8, 8], device: device),
                              modelo: Construir.cara(u: [1, 0, 0], normal: [0, 1, 0], v: [0, 0, 1],
                                                     centro: [0, pisoY, -5]),
                              material: Material(textura: texturas.textura(.ajedrez), uvEscala: [8, 8]))
        let camaraC = Camara(posicion: [0, 0, 0], objetivo: centro, fovGrados: 45)
        return Escena(objetos: [ObjetoEscena(nombre: "cubo", id: idCubo, superficies: [cubo]),
                                ObjetoEscena(nombre: "piso", id: idPiso, superficies: [piso])],
                      camaraC: camaraC, luz: [-2, 3, -1], guias: guias())
    }

    // lp> cubo-guias
    /// Las nueve aristas del cubo que ve C (las de la tapa, las tres
    /// verticales de adelante y las dos de abajo de las caras visibles), y
    /// el borde y tres líneas del piso.
    static func guias() -> GuiasEscena {
        let h = lado / 2
        let giroM = simd_quatf(angle: giro, axis: [0, 1, 0])
        func w(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { centro + giroM.act([x * h, y * h, z * h]) }
        var a = GuiasEscena.contorno([w(-1, 1, 1), w(1, 1, 1), w(1, 1, -1), w(-1, 1, -1)])
        a += [(w(1, -1, 1), w(1, 1, 1)), (w(-1, -1, 1), w(-1, 1, 1)), (w(-1, -1, -1), w(-1, 1, -1)),
              (w(-1, -1, 1), w(1, -1, 1)), (w(-1, -1, -1), w(-1, -1, 1))]
        for x: Float in [-2, 0, 2] {
            a.append(([x, pisoY, -1.5], [x, pisoY, -9]))
        }
        a.append(([-4, pisoY, -6], [4, pisoY, -6]))
        return GuiasEscena(aristas: a, familias: [
            FamiliaParalelas(nombre: "cubo, una diagonal", direccion: giroM.act([1, 0, 0])),
            FamiliaParalelas(nombre: "cubo, la otra", direccion: giroM.act([0, 0, 1])),
            FamiliaParalelas(nombre: "verticales", direccion: [0, 1, 0]),
            FamiliaParalelas(nombre: "piso hacia el fondo", direccion: [0, 0, -1]),
            FamiliaParalelas(nombre: "piso transversal", direccion: [1, 0, 0]),
        ])
    }
    // lp< cubo-guias
}
