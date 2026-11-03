//  InversionProfundidadTests.swift — pruebas del espacio de inversión 1/z.

import Testing
import simd
@testable import ReverspectiveCore

/// Parámetros en el espacio 1/z.
func parametrosZ(_ estrategia: Estrategia, s: Float, sOrden: Float = 0.5) -> ParametrosInversion {
    ParametrosInversion(estrategia: estrategia, s: s, sOrdenHibrida: sOrden, espacio: .inversoProfundidad)
}

/// Pivotes de z de ejemplo: D = 4, el objeto 1 en 3.5 y el 2 en 4 (igual al
/// global, para la híbrida).
let pivotesZEjemplo = Pivotes(global: 4, porObjeto: [1: 3.5, 2: 4])

// lp> prueba-coplanar
/// Cuatro píxeles que ven un plano inclinado, invertidos con global y
/// s = 1 en el espacio dado. Devuelve el triple producto normalizado de
/// los cuatro puntos invertidos: 0 si son coplanares.
///
/// El plano pasa cerca del origen y su normal no es paralela al eje de C
/// (si lo fuera, z sería constante en el plano y cualquier inversión lo
/// dejaría plano: la prueba no distinguiría nada).
func trianguloInvertido(espacio: EspacioInversion) -> Float {
    let n = 64
    let normal = simd_normalize(SIMD3<Float>(0.4, 0.3, 1))
    let puntoDelPlano = SIMD3<Float>(0.3, -0.2, 0)
    let adelante = simd_normalize(camaraC.objetivo - camaraC.posicion)
    let pivotes = PivotesPorEspacio(distancia: Pivotes(global: 5, porObjeto: [1: 5]),
                                    profundidad: Pivotes(global: 5, porObjeto: [1: 5]))
    let parametros = ParametrosInversion(estrategia: .global, s: 1, espacio: espacio)

    let pixeles = [(10, 12), (50, 8), (14, 55), (52, 50)]
    let invertidos = pixeles.map { (i, j) -> SIMD3<Float> in
        let r = camaraC.rayo(i: i, j: j, n: n)
        // Intersección del rayo con el plano: d tal que C + r·d está en él.
        let d = simd_dot(normal, puntoDelPlano - camaraC.posicion) / simd_dot(normal, r)
        let nueva = invertir(d: d, coseno: simd_dot(r, adelante), id: 1,
                             parametros: parametros, pivotes: pivotes)
        return camaraC.posicion + r * nueva.d
    }
    let a = invertidos[1] - invertidos[0]
    let b = invertidos[2] - invertidos[0]
    let c = invertidos[3] - invertidos[0]
    // Volumen del paralelepípedo, dividido por el producto de los lados:
    // no depende de la escala, es "qué tanto se sale del plano".
    return abs(simd_dot(a, simd_cross(b, c))) / (simd_length(a) * simd_length(b) * simd_length(c))
}

/// En 1/z un plano invertido sigue siendo plano.
@Test func coplanarEnInversoProfundidad() {
    #expect(trianguloInvertido(espacio: .inversoProfundidad) < 1e-4)
}

/// En distancia el mismo plano se dobla: los cuatro puntos **no** son
/// coplanares. Medido: 0.20 en distancia contra 1.7e-7 en 1/z; el umbral
/// 1e-2 queda lejos de los dos.
@Test func distanciaDoblaElPlano() {
    #expect(trianguloInvertido(espacio: .distancia) > 1e-2)
}
// lp< prueba-coplanar

// lp> prueba-infinito
/// Con global y s = 1, `1/z' = 2/D − 1/z`. Un punto infinitamente lejano
/// (w → 0) termina en z' = D/2: la punta de la pirámide.
@Test func infinitoTerminaEnLaMitadDeD() {
    let r = invertirProfundidad(z: 1e6, id: 1, parametros: parametrosZ(.global, s: 1),
                                pivotes: pivotesZEjemplo)
    #expect(abs(r.z - pivotesZEjemplo.global / 2) < 1e-4)
    #expect(!r.recortado)
}
// lp< prueba-infinito

/// Con s = 0 todo queda en el pivote: z' = D en la global y z' = mediana
/// de z del objeto en la por objeto, sea cual sea z.
@Test(arguments: [Float(1.5), 3, 4.5, 9])
func sCeroAplanaEnZ(z: Float) {
    let global = invertirProfundidad(z: z, id: 1, parametros: parametrosZ(.global, s: 0),
                                     pivotes: pivotesZEjemplo)
    #expect(abs(global.z - 4) < 1e-5)
    let porObjeto = invertirProfundidad(z: z, id: 1, parametros: parametrosZ(.porObjeto, s: 0),
                                        pivotes: pivotesZEjemplo)
    #expect(abs(porObjeto.z - 3.5) < 1e-5)
}

/// Un punto en su pivote no se mueve, en las tres estrategias. En la
/// híbrida el objeto 2 tiene su pivote igual al global, que es el único
/// punto que ninguna parte de la fórmula mueve.
@Test(arguments: [(Estrategia.global, UInt16(1), Float(4)),
                  (.porObjeto, 1, 3.5),
                  (.hibrida, 2, 4)])
func enElPivoteNoSeMueveEnZ(estrategia: Estrategia, id: UInt16, pivote: Float) {
    let r = invertirProfundidad(z: pivote, id: id, parametros: parametrosZ(estrategia, s: 0.7),
                                pivotes: pivotesZEjemplo)
    #expect(abs(r.z - pivote) < 1e-5)
    #expect(!r.recortado)
}

/// La fórmula general en w reproduce las versiones global y por objeto en
/// 1/z: `w' = W + (W − w)·s` y `w' = w_b + (w_b − w)·s`.
@Test(arguments: [Float(2.5), 3, 4, 6, 20])
func formulaGeneralEnZ(z: Float) {
    let W = 1 / pivotesZEjemplo.global, wb = 1 / pivotesZEjemplo.porObjeto[1]!, w = 1 / z
    for s: Float in [0, 0.3, 1] {
        let global = invertirProfundidad(z: z, id: 1, parametros: parametrosZ(.global, s: s),
                                         pivotes: pivotesZEjemplo)
        #expect(abs(1 / global.z - (W + (W - w) * s)) < 1e-5)
        let porObjeto = invertirProfundidad(z: z, id: 1, parametros: parametrosZ(.porObjeto, s: s),
                                            pivotes: pivotesZEjemplo)
        #expect(abs(1 / porObjeto.z - (wb + (wb - w) * s)) < 1e-5)
    }
}

// lp> prueba-recorte-z
/// Lo cercano es lo peligroso: con s = 1, un punto con z < D/2 daría
/// w' < 0 (detrás de C). Se recorta y queda en w' ≥ wMin, es decir, no
/// más lejos que `zMaxima`.
@Test(arguments: [Float(1.9), 1, 0.5])
func recorteDeLoCercano(z: Float) {
    let r = invertirProfundidad(z: z, id: 1, parametros: parametrosZ(.global, s: 1),
                                pivotes: pivotesZEjemplo)
    #expect(r.recortado)
    #expect(1 / r.z >= 1 / zMaxima - 1e-7)
    #expect(r.z > 0)
}
// lp< prueba-recorte-z

/// Lo lejano es seguro: hasta z = 1e6, con s = 1, nada se recorta.
@Test(arguments: [Float(3), 10, 1e3, 1e6])
func loLejanoNoSeRecorta(z: Float) {
    let r = invertirProfundidad(z: z, id: 1, parametros: parametrosZ(.global, s: 1),
                                pivotes: pivotesZEjemplo)
    #expect(!r.recortado)
}

/// Desde C la pieza se ve igual en el espacio 1/z: el vértice invertido
/// sigue sobre el rayo de su píxel, y `invertir` devuelve una distancia
/// radial coherente con la z invertida.
@Test func unoSobreZSigueEnSuRayo() {
    let adelante = simd_normalize(camaraC.objetivo - camaraC.posicion)
    let r = camaraC.rayo(i: 3, j: 60, n: 64)
    let coseno = simd_dot(r, adelante)
    let pivotes = PivotesPorEspacio(distancia: Pivotes(global: 5, porObjeto: [:]),
                                    profundidad: pivotesZEjemplo)
    let resultado = invertir(d: 4.4, coseno: coseno, id: 1,
                             parametros: parametrosZ(.global, s: 1), pivotes: pivotes)
    let esperadoZ = invertirProfundidad(z: 4.4 * coseno, id: 1, parametros: parametrosZ(.global, s: 1),
                                        pivotes: pivotesZEjemplo).z
    #expect(abs(resultado.d * coseno - esperadoZ) < 1e-5)
}
