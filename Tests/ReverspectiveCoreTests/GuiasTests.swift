//  GuiasTests.swift — pruebas del modo debug (R18).

import Testing
import simd
@testable import ReverspectiveCore

/// Un pasillo de juguete visto desde C en el origen mirando a −Z: cuatro
/// aristas a lo largo (de z = −2 a −6) y la familia de esa dirección.
let camaraPasillo = Camara(posicion: [0, 0, 0], objetivo: [0, 0, -1], fovGrados: 45)
let guiasPasillo = GuiasEscena(
    aristas: [([-1, -1, -2], [-1, -1, -6]), ([1, -1, -2], [1, -1, -6]),
              ([-1, 1, -2], [-1, 1, -6]), ([1, 1, -2], [1, 1, -6])],
    familias: [FamiliaParalelas(nombre: "a lo largo", direccion: [0, 0, -1])])

/// Con D = 4.4 y s = 1 el plano de fuga está en z = −2.2: la boca (z = −2)
/// queda más cerca, con q < 0, como en el pasillo de la app.
let hPasillo = Homografia(camara: camaraPasillo, distancia: 4.4, s: 1)

/// El recorte deja exactamente q = qMinimo en el corte y no toca lo que ya
/// estaba bien.
@Test func recortarDejaQMinimoEnElCorte() throws {
    let (a, b) = try #require(recortarSegmento([-1, -1, -2], [-1, -1, -6], homografia: hPasillo, qMinimo: 0.15))
    #expect(hPasillo.q([-1, -1, -2]) < 0)
    #expect(abs(hPasillo.q(a) - 0.15) < 1e-5)
    #expect(b == SIMD3<Float>(-1, -1, -6))
    #expect(recortarSegmento([0, 0, -1], [0, 0, -1.5], homografia: hPasillo, qMinimo: 0.15) == nil)
}

/// Las cuatro aristas del pasillo, en G1, apuntan todas a la fuga física:
/// la recta de cada arista de G1 pasa por ella.
@Test func lasAristasDeG1ApuntanALaFuga() throws {
    let guias = Guias(guias: guiasPasillo, homografia: hPasillo)
    let fuga = try #require(hPasillo.fugaFisica(direccion: [0, 0, -1]))
    for (a, b) in guias.aristasG1() {
        let u = simd_normalize(b - a), w = simd_normalize(fuga - a)
        #expect(simd_length(simd_cross(u, w)) < 1e-4)
    }
}

/// La rejilla del pivote está sobre el plano pivote (n·Y = 1).
@Test func laRejillaEstaEnSuPlano() {
    let h = Homografia(camara: camaraPasillo, distancia: 4.4, s: 0.6, giro: 0.3, inclinacion: -0.2)
    let rejilla = Guias(guias: guiasPasillo, homografia: h).rejilla(k: 1, color: .one)
    #expect(!rejilla.isEmpty)
    for s in rejilla {
        #expect(abs(simd_dot(h.n, s.a - h.centro) - 1) < 1e-4)
        #expect(abs(simd_dot(h.n, s.b - h.centro) - 1) < 1e-4)
    }
}

/// Todo trazo produce algo en el pasillo, con su color.
@Test(arguments: TrazoDebug.allCases)
func cadaTrazoDibujaAlgo(trazo: TrazoDebug) {
    let segmentos = Guias(guias: guiasPasillo, homografia: hPasillo).segmentos(de: trazo)
    #expect(!segmentos.isEmpty)
    #expect(segmentos.allSatisfy { $0.color == trazo.color })
}

/// Cada capa dibuja exactamente los segmentos de sus trazos, y entre las
/// cuatro capas están todos los trazos (ninguno quedó sin capa).
@Test func lasCapasAgrupanTodosLosTrazos() {
    let guias = Guias(guias: guiasPasillo, homografia: hPasillo)
    for capa in CapaDebug.allCases {
        #expect(guias.segmentos(de: capa).count == capa.trazos.map { guias.segmentos(de: $0).count }.reduce(0, +))
    }
    let cubiertos = Set(CapaDebug.allCases.flatMap(\.trazos).map { "\($0)" })
    #expect(cubiertos.count == TrazoDebug.allCases.count)
}
