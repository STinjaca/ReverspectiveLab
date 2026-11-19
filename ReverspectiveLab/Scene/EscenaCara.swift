//  EscenaCara.swift — ReverspectiveLab
//  El relieve de una cara delante de una pared: el pariente de la
//  reverspectiva, la ilusión de la cara hueca. Invertida, la cara convexa
//  queda como una máscara hueca que desde C se ve igual y que, al moverse,
//  "sigue" al observador.
//
//  Mundo: Y arriba, 1 unidad = 1 m. C en el origen mirando hacia −Z.
//
//  Medidas: el relieve ocupa un óvalo de 1.24 × 1.7 m con la base en
//  z = −4.2 y sobresale hacia C según `alto(x:y:)` (hasta 0.6 m en la
//  nariz). Pared de 5 × 5 m en z = −5: a esa distancia la foto cubre
//  ±2.07 m, así que no hay cielo.
//
//  Valor esperado en el centro: la rejilla polar tiene un vértice justo en
//  (x, y) = (0, 0), sobre el eje de C, así que la distancia es
//  4.2 − alto(0, 0) (ver `distanciaCentro`).

import MetalKit
import simd

enum EscenaCara {
    static let idCara: UInt16 = 1
    static let idPared: UInt16 = 2

    nonisolated static let baseZ: Float = -4.2
    static let paredZ: Float = -5
    /// Semiejes del óvalo de la cara, en metros.
    nonisolated static let semiancho: Float = 0.62
    nonisolated static let semialto: Float = 0.85

    // lp> cara-alto
    /// Cuánto sobresale la cara hacia C en el punto (x, y), con x e y de −1
    /// a 1 sobre el óvalo. Una cúpula más bultos gaussianos: nariz, punta,
    /// cejas, cuencas de los ojos (negativas), labios, mentón y pómulos. Los
    /// mismos rasgos que pinta la textura `.piel`.
    nonisolated static func alto(x: Float, y: Float) -> Float {
        func g(_ cx: Float, _ cy: Float, _ sx: Float, _ sy: Float) -> Float {
            exp(-(((x - cx) / sx) * ((x - cx) / sx) + ((y - cy) / sy) * ((y - cy) / sy)))
        }
        let ax = abs(x)
        func gs(_ cx: Float, _ cy: Float, _ sx: Float, _ sy: Float) -> Float {   // simétrica
            exp(-(((ax - cx) / sx) * ((ax - cx) / sx) + ((y - cy) / sy) * ((y - cy) / sy)))
        }
        let cupula = 0.42 * max(0, 1 - x * x - 0.85 * y * y).squareRoot()
        return cupula + 0.17 * g(0, 0, 0.09, 0.32) + 0.1 * g(0, -0.27, 0.12, 0.08)
            + 0.07 * gs(0.32, 0.33, 0.22, 0.07) - 0.11 * gs(0.32, 0.16, 0.15, 0.09)
            + 0.06 * g(0, -0.56, 0.22, 0.06) + 0.05 * g(0, -0.82, 0.25, 0.1)
            + 0.04 * gs(0.45, -0.22, 0.15, 0.15)
    }
    // lp< cara-alto

    /// El punto de la cara para (a, b) en [0, 1]².
    ///
    /// `nonisolated` (igual que `alto` y las medidas): el proyecto aísla
    /// todo en el main actor por defecto, y esta función se pasa como
    /// closure a `Construir.relieve`, que no lo está. Es matemática pura,
    /// sin estado: se puede llamar desde cualquier hilo.
    nonisolated static func punto(a: Float, b: Float) -> SIMD3<Float> {
        punto(x: 2 * a - 1, y: 2 * b - 1)
    }

    /// El punto de la cara para (x, y) de −1 a 1 (el disco unidad es el
    /// óvalo): lo que recibe `Construir.relievePolar`. `nonisolated` por lo
    /// mismo que `punto(a:b:)`.
    nonisolated static func punto(x: Float, y: Float) -> SIMD3<Float> {
        [semiancho * x, semialto * y, baseZ + alto(x: x, y: y)]
    }

    static var distanciaCentro: Float { -baseZ - alto(x: 0, y: 0) }

    /// La última fila de la foto ve la pared: la cara no llega tan abajo.
    static let chequeos = ChequeosEsperados(distanciaCentro: distanciaCentro, idCentro: idCara,
                                            queHayEnElCentro: "nariz", idPiso: idPared, hayFondo: false)

    static func crear(device: MTLDevice) throws -> Escena {
        let texturas = TexturasProcedurales(device: device)
        // Polar (R25.2): el borde es el óvalo, no una escalera de celdas.
        // 64 anillos de ~1 cm (en x) y 256 sectores: en el borde, lados de
        // ~1.8 cm, unos 6 píxeles de la foto. El centro es un vértice.
        let malla = try Construir.relievePolar(anillos: 64, sectores: 256, device: device) { x, y in
            punto(x: x, y: y)
        }
        let cara = Superficie(malla: malla, modelo: matrix_identity_float4x4,
                              material: Material(textura: texturas.textura(.piel)))
        let pared = Superficie(malla: try Construir.plano([5, 5], device: device),
                               modelo: Construir.cara(u: [1, 0, 0], normal: [0, 0, 1], v: [0, -1, 0],
                                                      centro: [0, 0, paredZ]),
                               material: Material(textura: texturas.textura(.estuco), uvEscala: [2.5, 2.5]))
        let camaraC = Camara(posicion: [0, 0, 0], objetivo: [0, 0, -1], fovGrados: 45)
        return Escena(objetos: [ObjetoEscena(nombre: "cara", id: idCara, superficies: [cara]),
                                ObjetoEscena(nombre: "pared", id: idPared, superficies: [pared])],
                      camaraC: camaraC, luz: [-1.5, 2, 0], guias: guias())
    }

    /// Dos perfiles: el vertical por el centro (frente, nariz, labios,
    /// mentón) y el horizontal a la altura de la nariz. Sin rectas
    /// paralelas: no hay familias.
    static func guias() -> GuiasEscena {
        var a = GuiasEscena.polilinea(48) { t in punto(a: 0.5, b: 0.03 + 0.94 * t) }
        a += GuiasEscena.polilinea(48) { t in punto(a: 0.06 + 0.88 * t, b: 0.42) }
        return GuiasEscena(aristas: a, familias: [])
    }
}
