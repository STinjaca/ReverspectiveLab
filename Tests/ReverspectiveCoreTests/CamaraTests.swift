//  CamaraTests.swift — pruebas de las matrices de la cámara.

import Testing
import simd
@testable import ReverspectiveCore

/// Un punto en el objetivo de la cámara cae en el centro de la imagen
/// (NDC (0, 0)). Es la propiedad mínima de `matrizVista` + `matrizProyeccion`.
@Test func objetivoCaeEnElCentro() {
    let c = Camara(posicion: [0, 0, 5], objetivo: [0, 0, 0])
    let clip = c.matrizProyeccion(aspect: 1) * c.matrizVista() * SIMD4<Float>(0, 0, 0, 1)
    let ndc = SIMD2<Float>(clip.x, clip.y) / clip.w
    #expect(abs(ndc.x) < 1e-6)
    #expect(abs(ndc.y) < 1e-6)
}

/// Desplazar no cambia la profundidad: la distancia al objetivo y la
/// dirección de vista quedan iguales, y el movimiento es perpendicular a la
/// vista. Se orbita antes para que los ejes no coincidan con X/Y del mundo.
@Test func desplazarNoCambiaProfundidad() {
    var c = Camara(posicion: [0, 0, 5], objetivo: [0, 0, 0])
    c.orbitar(yaw: 0.7, pitch: 0.4)
    let antes = c

    c.desplazar(derecha: 0.8, arriba: -0.3)

    let vistaAntes = antes.objetivo - antes.posicion
    let vistaDespues = c.objetivo - c.posicion
    #expect(simd_length(vistaDespues - vistaAntes) < 1e-5)
    let movido = c.posicion - antes.posicion
    #expect(simd_length(movido) > 0.5)
    #expect(abs(simd_dot(movido, simd_normalize(vistaAntes))) < 1e-5)
}
