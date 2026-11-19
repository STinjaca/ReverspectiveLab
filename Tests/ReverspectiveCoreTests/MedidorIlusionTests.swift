//  MedidorIlusionTests.swift — pruebas del medidor de ilusión (R21).

import Testing
import simd
@testable import ReverspectiveCore

/// Puntos de las cuatro caras interiores y el fondo de un pasillo como el de
/// la app (sección 2.4 × 2.4, de z = −2.9 a −5), vistos desde C en el
/// origen. Una rejilla de 6×6 por cara.
let muestrasPasillo: [SIMD3<Float>] = {
    var p: [SIMD3<Float>] = []
    let z0: Float = -2.9, z1: Float = -5, h: Float = 1.2
    for i in 0...5 {
        for j in 0...5 {
            let a = Float(i) / 5, b = Float(j) / 5
            let z = z0 + (z1 - z0) * a, t = -h + 2 * h * b
            p += [[-h, t, z], [h, t, z], [t, -h, z], [t, h, z], [t, -h + 2 * h * a, z1]]
        }
    }
    return p
}()
let pPasillo = SIMD3<Float>(0, 0, -4.1)

/// Mide en θ grados con la homografía global de pivote D = 4.1.
func medirPasillo(s: Float, theta: Float) -> MedicionIlusion {
    let h = Homografia(camara: camaraPasillo, distancia: 4.1, s: s)
    let visor = MedidorIlusion.visorOrbitado(camaraC: camaraPasillo, p: pPasillo, theta: theta)
    return MedidorIlusion.medir(homografia: h, muestras: muestrasPasillo, camaraC: camaraPasillo,
                                p: pPasillo, visor: visor)
}

/// s = −1 es la escena tal cual: el observador aparente es el visor, sin
/// error.
@Test func conLaEscenaRealNoHayIlusionQueRomper() {
    let m = medirPasillo(s: -1, theta: 10)
    #expect(m.errorPixeles < 0.01)
    #expect(abs(m.thetaAparente - 10) < 0.05)
}

/// Desde C la pieza es idéntica a la escena: error 0 y θ' = 0.
@Test func desdeCNoHayError() {
    let m = medirPasillo(s: 1, theta: 0)
    #expect(m.errorPixeles < 0.01)
    #expect(abs(m.thetaAparente) < 0.05)
}

// lp> prueba-te-sigue
/// La reverspectiva: al moverse a un lado, el observador aparente se va al
/// otro (θ' con signo contrario: la escena "sigue" al visor), y el error
/// crece con |θ|.
@Test func laEscenaSigueAlVisorYElErrorCrece() {
    let m5 = medirPasillo(s: 1, theta: 5), m10 = medirPasillo(s: 1, theta: 10)
    #expect(m5.thetaAparente < 0)
    #expect(m10.thetaAparente < m5.thetaAparente)
    #expect(m5.errorPixeles > 0.5)
    #expect(m10.errorPixeles > m5.errorPixeles)
}
// lp< prueba-te-sigue

/// Con menos inversión (s más chico) la pieza es más plana y la imagen se
/// explica mejor: menos error en el mismo θ.
@Test func conMenosInversionHayMenosError() {
    #expect(medirPasillo(s: 0.5, theta: 10).errorPixeles < medirPasillo(s: 1, theta: 10).errorPixeles)
}

/// θ_max encuentra el primer θ que pasa el umbral, a cada lado, y es
/// simétrico en una escena simétrica.
@Test func thetaMaxEsElPrimeroQuePasaElUmbral() throws {
    let h = Homografia(camara: camaraPasillo, distancia: 4.1, s: 1)
    let b = MedidorIlusion.barrido(homografia: h, muestras: muestrasPasillo, camaraC: camaraPasillo,
                                   p: pPasillo, rango: 20, paso: 1)
    let (neg, pos) = MedidorIlusion.thetaMax(b, umbral: 1)
    let positivo = try #require(pos), negativo = try #require(neg)
    #expect(abs(positivo - negativo) <= 1)
    // El θ guardado es el medido (puede salir 4.9999): se busca el más cercano.
    let antes = try #require(b.min { abs($0.theta - (positivo - 1)) < abs($1.theta - (positivo - 1)) })
    #expect(antes.errorGrados <= 1)
}

/// Con una función por punto que es la misma homografía para todos, el
/// medidor da lo mismo que con la homografía: el camino de R26 no cambia
/// la medida de la estrategia global.
@Test func medirPorPuntoEsIgualAMedirConH() {
    let h = Homografia(camara: camaraPasillo, distancia: 4.1, s: 1)
    let visor = MedidorIlusion.visorOrbitado(camaraC: camaraPasillo, p: pPasillo, theta: 8)
    let a = MedidorIlusion.medir(homografia: h, muestras: muestrasPasillo, camaraC: camaraPasillo,
                                 p: pPasillo, visor: visor)
    let b = MedidorIlusion.medir(transformar: { h.aplicar($0) }, muestras: muestrasPasillo,
                                 camaraC: camaraPasillo, p: pPasillo, visor: visor)
    #expect(abs(a.errorPixeles - b.errorPixeles) < 1e-3)
    #expect(abs(a.thetaAparente - b.thetaAparente) < 1e-3)
}
