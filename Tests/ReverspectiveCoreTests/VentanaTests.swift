//  VentanaTests.swift — pruebas de la cámara por ventana y del visor
//  trasladado (R29: seguir la cabeza moviéndose paralelo a la pieza).

import Testing
import simd
@testable import ReverspectiveCore

private func ndc(_ c: Camara, _ x: SIMD3<Float>, aspect: Float = 1.5) -> SIMD3<Float> {
    let clip = c.matrizProyeccion(aspect: aspect) * c.matrizVista() * SIMD4<Float>(x, 1)
    return SIMD3<Float>(clip.x, clip.y, clip.z) / clip.w
}

/// Con el ojo centrado, la ventana da exactamente la imagen de la cámara
/// normal: activar el seguimiento no hace saltar la vista.
@Test func ventanaCentradaEsLaCamaraNormal() {
    let normal = Camara(posicion: [0, 0.3, 0], objetivo: [0, -0.8, -4.2])
    var porVentana = normal
    let d = simd_distance(normal.posicion, normal.objetivo)
    porVentana.mirarPor(Ventana.frente(a: normal, centro: normal.objetivo, profundidad: d),
                        profundidad: d, x: 0, y: 0)
    for x: SIMD3<Float> in [[0.5, -1, -3], [-1, 0.2, -6], [0, -0.8, -4.2]] {
        #expect(simd_length(ndc(normal, x) - ndc(porVentana, x)) < 1e-4)
    }
}

/// Las esquinas de la ventana caen en las esquinas de la imagen desde
/// cualquier lugar: la ventana es la pantalla y no se mueve.
@Test func lasEsquinasDeLaVentanaNoSeMueven() {
    let base = Camara(posicion: [0, 0, 0], objetivo: [0, 0, -4])
    let v = Ventana.frente(a: base, centro: [0, 0, -4], profundidad: 4)
    let aspect: Float = 1.5
    for (x, y): (Float, Float) in [(0, 0), (1.3, 0), (-0.7, 0.4)] {
        var c = base
        c.mirarPor(v, profundidad: 4, x: x, y: y)
        let esquina = v.centro + v.derecha * v.semiAlto * aspect + v.arriba * v.semiAlto
        let p = ndc(c, esquina, aspect: aspect)
        #expect(abs(p.x - 1) < 1e-4 && abs(p.y - 1) < 1e-4)
    }
}

/// Moverse con la ventana no gira la vista: la dirección de mirada es la
/// misma (paralela al eje de C) en cualquier θ.
@Test func trasladarNoRota() {
    let c = Camara(posicion: [0, 0, 0], objetivo: [0, 0, -4.1])
    let p = SIMD3<Float>(0, 0, -4.1)
    for theta: Float in [-20, 0, 15] {
        let v = MedidorIlusion.visorTrasladado(camaraC: c, p: p, theta: theta)
        let mirada = simd_normalize(v.objetivo - v.posicion)
        #expect(simd_length(mirada - [0, 0, -1]) < 1e-5)
        #expect(abs(v.posicion.z) < 1e-5)                           // misma profundidad que C
        #expect(abs(MedidorIlusion.anguloAlrededor(v.posicion, de: c.posicion, p: p) - theta) < 1e-3)
    }
}

/// En el pasillo, trasladarse también hace que la escena "siga" al visor
/// (θ' con el signo contrario) y el error crece con θ, como en la órbita.
@Test func trasladadoTambienSigue() {
    let h = Homografia(camara: camaraPasillo, distancia: 4.1, s: 1)
    let curva = MedidorIlusion.barrido(homografia: h, muestras: muestrasPasillo, camaraC: camaraPasillo,
                                       p: pPasillo, rango: 20, paso: 10, trayectoria: .traslacion)
    let en10 = curva.first { abs($0.theta - 10) < 0.01 }!
    let en20 = curva.first { abs($0.theta - 20) < 0.01 }!
    #expect(en10.thetaAparente < 0)
    #expect(en20.errorGrados > en10.errorGrados)
}
