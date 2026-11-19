//  FiltroUnEuro.swift — ReverspectiveLab
//  El filtro One-Euro (Casiez, Roussel y Vogel, CHI 2012) para suavizar la
//  posición de la cabeza sin que el visor se quede atrás (R28).
//
//  El dilema de cualquier suavizado: si filtra mucho, la señal quieta no
//  tiembla pero la que se mueve llega tarde; si filtra poco, sigue rápido
//  pero tiembla. El One-Euro cambia la frecuencia de corte con la
//  velocidad: quieto, corte bajo (mucho suavizado, sin temblor); rápido,
//  corte alto (poco retraso, y el temblor no se nota porque todo se mueve).

import Foundation

// lp> filtro-un-euro
/// Un filtro One-Euro para una sola señal (un eje). Para varios ejes se usa
/// uno por eje: cada uno con su propia velocidad.
nonisolated struct FiltroUnEuro {
    /// Corte con la señal quieta, en Hz. Más bajo → menos temblor en reposo
    /// (y más retraso en los movimientos lentos).
    var corteMinimo: Double
    /// Cuánto sube el corte por cada unidad/s de velocidad. Más alto → menos
    /// retraso en los movimientos rápidos. Depende de las unidades de la
    /// señal: los valores por defecto son para ángulos en grados.
    var beta: Double
    /// Corte del filtro de la velocidad, en Hz. La velocidad se deriva de
    /// una señal ruidosa: sin suavizarla, el ruido subiría el corte.
    var corteDerivada: Double

    /// Estado: la última salida, la última velocidad filtrada y su instante.
    private var anterior: Double?
    private var derivadaAnterior: Double = 0
    private var tiempoAnterior: Double?

    /// Los valores por defecto son para θ y φ en grados a unos 30 Hz.
    init(corteMinimo: Double = 0.8, beta: Double = 0.1, corteDerivada: Double = 1) {
        self.corteMinimo = corteMinimo
        self.beta = beta
        self.corteDerivada = corteDerivada
    }

    /// Filtra una muestra nueva.
    ///
    /// - Parameters:
    ///   - x: el valor medido.
    ///   - t: el instante de la medición, en segundos (cualquier origen, pero
    ///     creciente). Con los instantes reales el filtro aguanta cuadros
    ///     perdidos o una cadencia irregular.
    /// - Returns: el valor suavizado. La primera muestra pasa tal cual.
    mutating func filtrar(_ x: Double, en t: Double) -> Double {
        guard let previo = anterior, let tPrevio = tiempoAnterior else {
            // Primera muestra: no hay con qué promediar.
            anterior = x
            tiempoAnterior = t
            return x
        }
        // Un instante que no avanza no aporta velocidad: se devuelve lo último.
        guard t > tPrevio else { return previo }
        let dt = t - tPrevio

        // 1. La velocidad, suavizada con un corte fijo.
        let derivada = (x - previo) / dt
        let derivadaSuave = Self.mezclar(derivada, derivadaAnterior,
                                         alfa: Self.alfa(corte: corteDerivada, dt: dt))

        // 2. El corte crece con la velocidad, y con él se suaviza la señal.
        let corte = corteMinimo + beta * abs(derivadaSuave)
        let salida = Self.mezclar(x, previo, alfa: Self.alfa(corte: corte, dt: dt))

        anterior = salida
        derivadaAnterior = derivadaSuave
        tiempoAnterior = t
        return salida
    }

    /// Olvida el estado: la próxima muestra pasa tal cual. Se usa cuando la
    /// cara se pierde y vuelve, para no promediar con una posición vieja.
    mutating func reiniciar() {
        anterior = nil
        derivadaAnterior = 0
        tiempoAnterior = nil
    }

    /// El peso de la muestra nueva en un filtro pasa-bajos de primer orden
    /// con frecuencia de corte `corte` (Hz) y paso `dt` (s):
    /// τ = 1/(2π·corte), α = 1/(1 + τ/dt). Con dt fijo, más corte → α más
    /// cerca de 1 → sigue más a la señal.
    static func alfa(corte: Double, dt: Double) -> Double {
        let tau = 1 / (2 * .pi * corte)
        return 1 / (1 + tau / dt)
    }

    /// Promedio exponencial: α·nuevo + (1 − α)·anterior.
    private static func mezclar(_ nuevo: Double, _ anterior: Double, alfa: Double) -> Double {
        alfa * nuevo + (1 - alfa) * anterior
    }
}
// lp< filtro-un-euro
