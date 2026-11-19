//  PoseCabezaTests.swift — pruebas de la pose de la cabeza (R28).

import Testing
import simd
@testable import ReverspectiveCore

/// Una cara de `ancho` (normalizado) con su centro en `centro`.
private func cara(centro: SIMD2<Double>, ancho: Double = 0.2) -> RectanguloCara {
    RectanguloCara(x: centro.x - ancho / 2, y: centro.y - ancho / 2, ancho: ancho, alto: ancho)
}

/// La cara en el centro de la imagen: la cabeza está justo enfrente, θ = φ = 0.
@Test func caraCentradaDaAngulosCero() throws {
    let pose = try #require(PoseCabeza.estimar(cara: cara(centro: [0.5, 0.5])))
    #expect(abs(pose.theta) < 1e-9)
    #expect(abs(pose.phi) < 1e-9)
    #expect(pose.posicion.z > 0)
}

/// La persona se mueve a SU derecha. En la imagen cruda (sin espejo) la cara
/// va a la izquierda; en la espejada, a la derecha. En los dos casos θ tiene
/// que salir positivo, como θ del visor hacia +X (`MedidorIlusion.anguloAlrededor`).
@Test func moverseALaDerechaDaThetaPositivo() throws {
    let cruda = try #require(PoseCabeza.estimar(cara: cara(centro: [0.3, 0.5]),
                                                optica: OpticaWebcam(espejada: false)))
    #expect(cruda.theta > 0)
    #expect(cruda.posicion.x > 0)

    let espejo = try #require(PoseCabeza.estimar(cara: cara(centro: [0.7, 0.5]),
                                                 optica: OpticaWebcam(espejada: true)))
    #expect(abs(espejo.theta - cruda.theta) < 1e-9)

    // Y el signo coincide con el del visor de la app: un punto con x > 0
    // frente a P (C en +Z) da θ > 0.
    let thetaApp = MedidorIlusion.anguloAlrededor([1, 0, 5], de: [0, 0, 5], p: .zero)
    #expect(thetaApp > 0)
}

/// Con la cara arriba en la imagen (y de Vision hacia arriba), φ > 0.
@Test func caraArribaDaPhiPositivo() throws {
    let pose = try #require(PoseCabeza.estimar(cara: cara(centro: [0.5, 0.7])))
    #expect(pose.phi > 0)
    #expect(abs(pose.theta) < 1e-9)
}

/// Cara más chica → más lejos. Y con el modelo pinhole la distancia es
/// inversamente proporcional al ancho: la mitad de ancho, el doble de lejos.
@Test func caraMasChicaEstaMasLejos() throws {
    let cerca = try #require(PoseCabeza.estimar(cara: cara(centro: [0.5, 0.5], ancho: 0.3)))
    let lejos = try #require(PoseCabeza.estimar(cara: cara(centro: [0.5, 0.5], ancho: 0.15)))
    #expect(lejos.distancia > cerca.distancia)
    #expect(abs(lejos.distancia / cerca.distancia - 2) < 1e-9)
}

/// Los números del modelo: con 65° de apertura y una cara de 14 cm que
/// ocupa el 20 % del ancho, la cabeza está a 0.14·0.785/0.2 ≈ 0.55 m. Y el
/// ángulo de una cara en el borde de la imagen es la media apertura.
@Test func distanciaYAnguloDelModelo() throws {
    let optica = OpticaWebcam(aperturaHorizontalGrados: 65)
    let pose = try #require(PoseCabeza.estimar(cara: cara(centro: [0.5, 0.5], ancho: 0.2), optica: optica))
    #expect(abs(pose.distancia - 0.14 * optica.focal / 0.2) < 1e-9)
    #expect(abs(pose.distancia - 0.549) < 0.01)

    let borde = try #require(PoseCabeza.estimar(cara: cara(centro: [0, 0.5], ancho: 0.1), optica: optica))
    #expect(abs(borde.theta - 32.5) < 1e-6)
}

/// Los ángulos no dependen del ancho de cara supuesto (z se cancela).
@Test func angulosNoDependenDelAnchoSupuesto() throws {
    let c = cara(centro: [0.35, 0.6])
    let a = try #require(PoseCabeza.estimar(cara: c, anchoCara: 0.12))
    let b = try #require(PoseCabeza.estimar(cara: c, anchoCara: 0.16))
    #expect(abs(a.theta - b.theta) < 1e-9)
    #expect(abs(a.phi - b.phi) < 1e-9)
}

/// Un rectángulo sin ancho no es una cara.
@Test func caraSinAnchoNoDaPose() {
    #expect(PoseCabeza.estimar(cara: RectanguloCara(x: 0.5, y: 0.5, ancho: 0, alto: 0)) == nil)
}

/// Centrar toma la pose actual como cero; moverse después se mide desde ahí.
@Test func centrarHaceCeroLaPoseActual() throws {
    let aqui = try #require(PoseCabeza.estimar(cara: cara(centro: [0.4, 0.62])))
    var calibracion = CalibracionCabeza()
    #expect(calibracion.relativos(aqui) != .zero)

    calibracion.centrar(en: aqui)
    let relativos = calibracion.relativos(aqui)
    #expect(abs(relativos.x) < 1e-12 && abs(relativos.y) < 1e-12)

    // A la derecha de donde se centró: θ relativo positivo.
    let derecha = try #require(PoseCabeza.estimar(cara: cara(centro: [0.3, 0.62])))
    #expect(calibracion.relativos(derecha).x > 0)
}
