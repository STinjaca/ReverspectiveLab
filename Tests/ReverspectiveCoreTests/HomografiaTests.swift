//  HomografiaTests.swift — pruebas de la homografía G0 → G1 (R16).

import Testing
import simd
@testable import ReverspectiveCore

/// Una C que no está en el origen ni mira por un eje, para que las pruebas
/// no pasen por casualidad de los ceros.
let camaraOblicua = Camara(posicion: [0.5, 1.2, 6], objetivo: [-0.3, 0.2, 0], fovGrados: 45)

/// Puntos de G0 de ejemplo, todos delante de C y más lejos que D/2 (para
/// que q > 0 incluso con s = 1).
let puntosG0: [SIMD3<Float>] = [
    [0, 0, 0], [1, -0.5, 0.5], [-1.2, 0.3, -1], [0.4, 1, -2], [-0.6, -0.8, 1.2], [0.9, 0.1, -0.4],
]

/// Una homografía frontal con pivote D = 5.5 en `camaraOblicua`.
func hEjemplo(s: Float, giro: Float = 0, inclinacion: Float = 0) -> Homografia {
    Homografia(camara: camaraOblicua, distancia: 5.5, s: s, giro: giro, inclinacion: inclinacion)
}

/// Cerca en relación con la magnitud: |a − b| ≤ tol·(1 + |b|).
func cerca(_ a: SIMD3<Float>, _ b: SIMD3<Float>, tol: Float = 1e-4) -> Bool {
    simd_length(a - b) <= tol * (1 + simd_length(b))
}

/// El invariante de la ilusión: cada punto se queda en su rayo, del mismo
/// lado de C. Por eso desde C la imagen no cambia.
@Test(arguments: [Float(-0.5), 0.3, 1])
func cadaPuntoSigueEnSuRayo(s: Float) {
    let h = hEjemplo(s: s)
    for x in puntosG0 {
        let a = simd_normalize(x - h.centro), b = simd_normalize(h.aplicar(x) - h.centro)
        #expect(simd_length(simd_cross(a, b)) < 1e-5)
        #expect(simd_dot(a, b) > 0)
    }
}

/// s = −1: ℓ = 0 y m = 1, la matriz es la identidad. Es G0.
@Test func sMenosUnoEsLaIdentidad() {
    let h = hEjemplo(s: -1)
    for x in puntosG0 { #expect(cerca(h.aplicar(x), x)) }
}

/// s = 1: invertir dos veces devuelve el punto. Voltear el relieve es una
/// simetría, como un espejo en profundidad.
@Test func sUnoEsUnaInvolucion() {
    let h = hEjemplo(s: 1)
    for x in puntosG0 { #expect(cerca(h.aplicar(h.aplicar(x)), x)) }
}

// lp> prueba-homografia-igual-r14
/// Con el pivote frontal, la homografía es exactamente la inversión global
/// en 1/z de R14: `1/z' = (1+s)/D − s/z`.
@Test(arguments: [Float(0.25), 0.5, 1])
func coincideConInvertirProfundidad(s: Float) {
    let D: Float = 5.5
    let h = hEjemplo(s: s)
    let adelante = simd_normalize(camaraOblicua.objetivo - camaraOblicua.posicion)
    let parametros = ParametrosInversion(estrategia: .global, s: s, espacio: .inversoProfundidad)
    let pivotes = Pivotes(global: D, porObjeto: [1: D])
    for x in puntosG0 {
        let z = simd_dot(x - h.centro, adelante)
        let r14 = invertirProfundidad(z: z, id: 1, parametros: parametros, pivotes: pivotes)
        let zH = simd_dot(h.aplicar(x) - h.centro, adelante)
        #expect(!r14.recortado)
        #expect(abs(zH - r14.z) < 1e-4 * r14.z)
    }
}
// lp< prueba-homografia-igual-r14

/// Cuatro puntos de un plano inclinado siguen siendo coplanares, también
/// con el plano pivote girado e inclinado.
@Test(arguments: [(Float(0), Float(0)), (0.35, -0.2)])
func losPlanosSiguenPlanos(giro: Float, inclinacion: Float) {
    let h = hEjemplo(s: 1, giro: giro, inclinacion: inclinacion)
    let u = SIMD3<Float>(1, 0.2, 0.3), v = SIMD3<Float>(-0.1, 1, 0.4), o = SIMD3<Float>(0.2, -0.1, -0.5)
    let p = [o, o + u, o + v, o + 0.7 * u + 1.3 * v].map(h.aplicar)
    let a = p[1] - p[0], b = p[2] - p[0], c = p[3] - p[0]
    let triple = abs(simd_dot(a, simd_cross(b, c))) / (simd_length(a) * simd_length(b) * simd_length(c))
    #expect(triple < 1e-4)
}

/// Los puntos del plano pivote no se mueven, para cualquier s.
@Test(arguments: [Float(-0.3), 0, 0.6, 1])
func elPivoteQuedaFijo(s: Float) {
    let h = hEjemplo(s: s, giro: 0.2, inclinacion: 0.1)
    let pv = h.pivote
    let eje1 = simd_normalize(simd_cross(pv.normal, [0, 1, 0]))
    let eje2 = simd_cross(pv.normal, eje1)
    for (a, b) in [(Float(0), Float(0)), (0.8, -0.4), (-1.1, 0.6)] {
        let x = pv.punto + a * eje1 + b * eje2
        #expect(cerca(h.aplicar(x), x))
    }
}

/// s = 0: todo cae en el plano pivote. Es el cuadro plano a mitad de camino.
@Test func sCeroAplastaEnElPivote() {
    let h = hEjemplo(s: 0)
    for x in puntosG0 {
        let y = h.aplicar(x) - h.centro
        #expect(abs(simd_dot(h.n, y) - 1) < 1e-5)
    }
}

/// Un punto que se aleja por una recta tiende a su punto de fuga físico, y
/// ese punto está en el plano del infinito.
@Test func lasParalelasSeCruzanEnLaFugaFisica() throws {
    let h = hEjemplo(s: 1)
    let d = simd_normalize(SIMD3<Float>(0.3, -0.1, -1))
    let fuga = try #require(h.fugaFisica(direccion: d))
    for base in [SIMD3<Float>(0, 0, 0), [1, -0.5, 0.3]] {
        #expect(cerca(h.aplicar(base + d * 1e5), fuga, tol: 1e-3))
    }
    let k = try #require(h.kPlanoDelInfinito)
    #expect(abs(simd_dot(h.n, fuga - h.centro) - k) < 1e-4)
}

/// Una dirección paralela al plano pivote no tiene fuga física: sigue en el
/// infinito (las verticales de Hughes quedan verticales).
@Test func lasParalelasAlPivoteSiguenParalelas() {
    let h = hEjemplo(s: 1)
    let enElPlano = simd_normalize(simd_cross(h.pivote.normal, [1, 0, 0]))
    #expect(h.fugaFisica(direccion: enElPlano) == nil)
}

/// La matriz del shader da lo mismo que `aplicar`, y su cuarta coordenada
/// es q.
@Test func laMatrizCoincideConAplicar() {
    let h = hEjemplo(s: 0.7, giro: -0.15)
    for x in puntosG0 {
        let r = h.matriz * SIMD4<Float>(x, 1)
        #expect(cerca(SIMD3(r.x, r.y, r.z) / r.w, h.aplicar(x)))
        #expect(abs(r.w - h.q(x)) < 1e-5)
    }
}

// MARK: - Una homografía por objeto (R26)

// lp> prueba-homografia-por-objeto
/// La homografía de cada objeto coincide con `invertirProfundidad` (la
/// inversión en 1/z de R14) en las tres estrategias: la pieza de la foto y
/// la malla son la misma inversión.
@Test(arguments: Estrategia.allCases)
func laDeCadaObjetoCoincideConR14(estrategia: Estrategia) {
    let pivotes = Pivotes(global: 4, porObjeto: [1: 3.5, 2: 4.6])
    let parametros = ParametrosInversion(estrategia: estrategia, s: 0.8, sOrdenHibrida: 0.3,
                                         espacio: .inversoProfundidad)
    let adelante = simd_normalize(camaraOblicua.objetivo - camaraOblicua.posicion)
    for id: UInt16 in [1, 2] {
        let h = Homografia.deObjeto(id, camara: camaraOblicua, pivotesZ: pivotes,
                                    sOrden: parametros.sOrden, sRelieve: parametros.s)
        for x in puntosG0 {
            let z = simd_dot(x - h.centro, adelante)
            let r14 = invertirProfundidad(z: z, id: id, parametros: parametros, pivotes: pivotes)
            guard !r14.recortado else { continue }
            let zH = simd_dot(h.aplicar(x) - h.centro, adelante)
            #expect(abs(zH - r14.z) < 1e-4 * r14.z)
        }
    }
}
// lp< prueba-homografia-por-objeto

/// Con la estrategia global, la de cualquier objeto es la homografía frontal
/// de siempre (no depende del pivote del objeto).
@Test func laGlobalEsLaMismaParaTodos() {
    let pivotes = Pivotes(global: 5.5, porObjeto: [1: 3.5, 2: 7])
    let frontal = hEjemplo(s: 0.7)
    for id: UInt16 in [1, 2] {
        let h = Homografia.deObjeto(id, camara: camaraOblicua, pivotesZ: pivotes, sOrden: 0.7, sRelieve: 0.7)
        #expect(simd_length(h.l - frontal.l) < 1e-5)
        #expect(abs(h.m - frontal.m) < 1e-6)
        for x in puntosG0 { #expect(cerca(h.aplicar(x), frontal.aplicar(x))) }
    }
}

/// Por objeto: el pivote de cada objeto (su mediana de z) es su plano fijo.
@Test func porObjetoCadaUnoGiraEnSuPivote() {
    let pivotes = Pivotes(global: 5.5, porObjeto: [1: 4.2])
    let h = Homografia.deObjeto(1, camara: camaraOblicua, pivotesZ: pivotes, sOrden: -1, sRelieve: 1)
    let adelante = simd_normalize(camaraOblicua.objetivo - camaraOblicua.posicion)
    let enPivote = camaraOblicua.posicion + adelante * 4.2 + SIMD3<Float>(0.3, -0.2, 0) * 0.01
    let y = h.aplicar(enPivote) - h.centro
    #expect(abs(simd_dot(y, adelante) - simd_dot(enPivote - h.centro, adelante)) < 1e-3)
}
