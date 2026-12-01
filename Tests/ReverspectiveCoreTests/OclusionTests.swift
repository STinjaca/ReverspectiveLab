//  OclusionTests.swift — pruebas de la profundidad de la oclusión original (R30).

import Testing
@testable import ReverspectiveCore

/// Los extremos del rango caen en los márgenes, no en 0 ni en 1.
@Test func extremosEnLosMargenes() {
    #expect(abs(profundidadNormalizada(d: 2, dMin: 2, dMax: 7) - 0.001) < 1e-6)
    #expect(abs(profundidadNormalizada(d: 7, dMin: 2, dMax: 7) - 0.999) < 1e-6)
}

/// Monótona creciente: más lejos de C, más profundo. Y siempre en (0, 1),
/// también fuera del rango.
@Test func monotonaYDentroDeCeroUno() {
    var anterior: Float = 0
    for k in 0...100 {
        let d = 1 + Float(k) * 0.08          // de 1 a 9, más allá de [2, 7]
        let p = profundidadNormalizada(d: d, dMin: 2, dMax: 7)
        #expect(p > 0 && p < 1)
        #expect(p >= anterior)
        anterior = p
    }
    #expect(profundidadNormalizada(d: 3, dMin: 2, dMax: 7) < profundidadNormalizada(d: 3.01, dMin: 2, dMax: 7))
}

/// Un rango vacío (una escena de un solo plano frontal) no divide por cero.
@Test func rangoVacioNoRompe() {
    let p = profundidadNormalizada(d: 4, dMin: 4, dMax: 4)
    #expect(p.isFinite && p > 0 && p < 1)
}

/// El porcentaje de huecos cuenta magenta sobre lo que no es fondo.
@Test func porcentajeDeHuecos() {
    let fondo = SIMD4<UInt8>(56, 56, 61, 255)
    let gris = SIMD4<UInt8>(120, 120, 120, 255)
    let casi = SIMD4<UInt8>(254, 0, 255, 255)      // no es magenta exacto: cuenta como pieza
    let pixeles = [fondo, fondo, Huecos.magenta, gris, gris, casi]
    #expect(Huecos.porcentaje(pixeles, fondo: fondo) == 25)
    #expect(Huecos.porcentaje([fondo, fondo], fondo: fondo) == nil)
}
