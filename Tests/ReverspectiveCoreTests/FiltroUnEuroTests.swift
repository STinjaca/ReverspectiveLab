//  FiltroUnEuroTests.swift — pruebas del filtro One-Euro (R28).

import Testing
@testable import ReverspectiveCore

/// 30 muestras por segundo, como el seguidor de la cabeza.
private let dt = 1.0 / 30

/// Ruido reproducible en [−amplitud, amplitud] (generador congruencial):
/// la prueba da lo mismo en cada corrida.
private struct Ruido {
    var semilla: UInt64 = 12345
    mutating func siguiente(amplitud: Double) -> Double {
        semilla = semilla &* 6364136223846793005 &+ 1442695040888963407
        let u = Double(semilla >> 11) / Double(1 << 53)   // [0, 1)
        return (2 * u - 1) * amplitud
    }
}

private func desviacion(_ xs: [Double]) -> Double {
    let media = xs.reduce(0, +) / Double(xs.count)
    return (xs.map { ($0 - media) * ($0 - media) }.reduce(0, +) / Double(xs.count)).squareRoot()
}

/// Con una entrada constante, la salida termina en ese valor. La primera
/// muestra pasa tal cual.
@Test func filtroConvergeAUnaConstante() {
    var f = FiltroUnEuro()
    #expect(f.filtrar(0, en: 0) == 0)
    var y = 0.0
    for i in 1...120 { y = f.filtrar(5, en: Double(i) * dt) }   // 4 s
    #expect(abs(y - 5) < 1e-3)
}

/// Una constante con ruido: la salida tiembla mucho menos que la entrada y
/// queda centrada en el valor.
@Test func filtroReduceElTemblor() {
    var f = FiltroUnEuro()
    var ruido = Ruido()
    var entrada: [Double] = [], salida: [Double] = []
    for i in 0..<300 {
        let x = 5 + ruido.siguiente(amplitud: 0.3)
        let y = f.filtrar(x, en: Double(i) * dt)
        if i >= 60 { entrada.append(x); salida.append(y) }   // tras 2 s
    }
    #expect(desviacion(salida) < 0.5 * desviacion(entrada))
    let media = salida.reduce(0, +) / Double(salida.count)
    #expect(abs(media - 5) < 0.1)
}

/// Una rampa de 10°/s (mover la cabeza a ritmo normal): el filtro la sigue
/// con un retraso acotado, y menor que el de un pasa-bajos fijo con el
/// mismo corte en reposo (beta = 0). Esa es la gracia del One-Euro.
@Test func filtroSigueUnaRampaConPocoRetraso() {
    func retraso(beta: Double) -> Double {
        var f = FiltroUnEuro(beta: beta)
        var ultimo = 0.0
        for i in 0..<90 {                    // 3 s
            let t = Double(i) * dt
            ultimo = 10 * t - f.filtrar(10 * t, en: t)
        }
        return ultimo
    }
    let unEuro = retraso(beta: 0.1)
    let fijo = retraso(beta: 0)
    #expect(unEuro > 0)                    // va detrás, no adelante
    #expect(unEuro < 1.5)                  // menos de 1.5° detrás (0.15 s)
    #expect(unEuro < 0.6 * fijo)
}

/// Reiniciar olvida la historia: la siguiente muestra pasa tal cual.
@Test func filtroReiniciadoNoPromedia() {
    var f = FiltroUnEuro()
    _ = f.filtrar(0, en: 0)
    _ = f.filtrar(0, en: dt)
    f.reiniciar()
    #expect(f.filtrar(20, en: 2 * dt) == 20)
}
