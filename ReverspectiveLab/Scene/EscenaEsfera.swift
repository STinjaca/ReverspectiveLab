//  EscenaEsfera.swift — ReverspectiveLab
//  Una esfera sobre un piso, delante de una pared.
//
//  Una homografía lleva cuádricas a cuádricas: la esfera, invertida, sale
//  como otra cuádrica (una cáscara cóncava con s = 1). La mitad de atrás no
//  la ve C, así que la malla la descarta por fragmento (ver `fs_malla`), y
//  lo mismo el pedazo de piso que tapa la esfera.
//
//  Mundo: Y arriba, 1 unidad = 1 m. C en el origen mirando hacia −Z.
//
//  Medidas: esfera de radio 0.9 con centro en (0, −0.5, −4), apoyada en el
//  piso (y = −1.4). Piso de 6 × 4.2 m (z de −1 a −5.2) y pared en z = −5.2,
//  de 6 m de ancho y de y = −1.4 a 3. Con 45° de apertura, a 5.2 m la foto
//  cubre ±2.15 m: la pared llena todo lo que no es piso ni esfera, sin cielo.
//
//  Por qué la pared tan cerca (R20.3). La pared ocupa casi toda la foto, así
//  que D (la mediana de z) es casi su distancia. Con la pared en z = −7 daba
//  D = 7 y z_min/D = 0.44: el frente de la esfera quedaba más cerca que D/2
//  y con s = 1 se iba al infinito. En −5.2, medido: z_min = 3.10,
//  D = 5.20, z_min/D = 0.60.
//
//  Valor esperado en el centro: el eje de C (x = y = 0) pasa a 0.5 m del
//  centro de la esfera y la corta en z = −4 + √(0.9² − 0.5²) = −3.252. Esa
//  es la distancia (ver `distanciaCentro`). La esfera es de triángulos: con
//  48 segmentos el error es de ~2 mm, dentro del ±0.01 de la autoprueba.

import MetalKit
import simd

enum EscenaEsfera {
    static let idEsfera: UInt16 = 1
    static let idPiso: UInt16 = 2
    static let idPared: UInt16 = 3

    static let centro: SIMD3<Float> = [0, -0.5, -4]
    static let radio: Float = 0.9
    static let pisoY: Float = -1.4
    static let paredZ: Float = -5.2

    static var distanciaCentro: Float {
        -centro.z - (radio * radio - centro.y * centro.y).squareRoot()
    }

    static let chequeos = ChequeosEsperados(distanciaCentro: distanciaCentro, idCentro: idEsfera,
                                            queHayEnElCentro: "esfera", idPiso: idPiso, hayFondo: false)

    static func crear(device: MTLDevice) throws -> Escena {
        let texturas = TexturasProcedurales(device: device)
        let esfera = Superficie(malla: try Construir.esfera(radio: radio, device: device),
                                modelo: traslacion(centro),
                                material: Material(textura: texturas.textura(.globo), uvEscala: [6, 3]))
        let largoPiso = -paredZ - 1
        let piso = Superficie(malla: try Construir.plano([6, largoPiso], device: device),
                              modelo: Construir.cara(u: [1, 0, 0], normal: [0, 1, 0], v: [0, 0, 1],
                                                     centro: [0, pisoY, -1 - largoPiso / 2]),
                              material: Material(textura: texturas.textura(.ajedrez), uvEscala: [6, largoPiso]))
        let alto: Float = 4.4
        let pared = Superficie(malla: try Construir.plano([6, alto], device: device),
                               modelo: Construir.cara(u: [1, 0, 0], normal: [0, 0, 1], v: [0, -1, 0],
                                                      centro: [0, pisoY + alto / 2, paredZ]),
                               material: Material(textura: texturas.textura(.estuco), uvEscala: [3, alto / 2]))
        let camaraC = Camara(posicion: [0, 0, 0], objetivo: [0, 0, -1], fovGrados: 45)
        return Escena(objetos: [ObjetoEscena(nombre: "esfera", id: idEsfera, superficies: [esfera]),
                                ObjetoEscena(nombre: "piso", id: idPiso, superficies: [piso]),
                                ObjetoEscena(nombre: "pared", id: idPared, superficies: [pared])],
                      camaraC: camaraC, luz: [-2, 2.5, -1.5], guias: guias())
    }

    /// El ecuador y el meridiano de la esfera (la mitad que mira a C), la
    /// junta entre piso y pared y tres líneas del piso hacia el fondo.
    static func guias() -> GuiasEscena {
        var a = GuiasEscena.polilinea(32) { t in
            let ang = Float.pi * (t - 0.5)
            return centro + radio * SIMD3(sin(ang), 0, cos(ang))
        }
        a += GuiasEscena.polilinea(32) { t in
            let ang = Float.pi * (t - 0.5)
            return centro + radio * SIMD3(0, sin(ang), cos(ang))
        }
        a.append(([-3, pisoY, paredZ], [3, pisoY, paredZ]))
        for x: Float in [-2, 2] {
            a.append(([x, pisoY, -2.5], [x, pisoY, paredZ]))
        }
        return GuiasEscena(aristas: a, familias: GuiasEscena.familiasEjes)
    }
}
