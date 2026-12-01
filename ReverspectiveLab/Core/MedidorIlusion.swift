//  MedidorIlusion.swift — ReverspectiveLab
//  Una medida objetiva de la ilusión (R21).
//
//  La idea. Un visor en V mira la pieza G1. Lo que ve es la imagen de G0
//  tomada con la "cámara" P' = P_V·H. Si existe un observador **rígido**
//  (con el ojo de verdad: la misma apertura, sin sesgo) que desde algún
//  lugar C' ve esa misma imagen de G0, entonces la imagen es coherente con
//  la escena pintada: el cerebro puede creer que está en C' mirando G0. Se
//  busca ese observador minimizando la diferencia entre las dos imágenes
//  (un problema PnP: pose a partir de puntos 3D y sus píxeles).
//
//  Lo que se mide:
//  - θ' (giro aparente): dónde cree estar el observador, como ángulo
//    alrededor de P. Con signo contrario a θ, la escena "sigue" al visor.
//  - el error: lo que queda sin explicar, en píxeles de una imagen de N×N y
//    en grados de ángulo visual. Es 0 en C, y crece al alejarse.
//  - θ_max: el primer θ en que el error pasa un umbral. Es la predicción
//    geométrica que la pregunta de investigación compara con lo que reporta
//    la gente; el umbral hay que calibrarlo con personas.

import simd

/// El resultado de medir la ilusión desde un punto de vista.
struct MedicionIlusion {
    /// θ del visor, en grados (con signo: positivo hacia +X alrededor de P).
    let theta: Float
    /// θ' del observador rígido que mejor explica la imagen, en grados.
    let thetaAparente: Float
    /// Error RMS de reproyección, en píxeles de una imagen de `ladoImagen`.
    let errorPixeles: Float
    /// El mismo error en grados de ángulo visual (píxeles × apertura / lado).
    let errorGrados: Float
    /// Dónde está ese observador (C').
    let observadorAparente: SIMD3<Float>
}

enum MedidorIlusion {
    /// Lado de la imagen con que se miden los píxeles: el de las fotos.
    static let ladoImagen: Double = 1024

    // lp> visor-orbitado
    /// Un visor en la órbita de C alrededor de P, girado `theta` grados en
    /// horizontal y `phi` en vertical, mirando a P. Es lo mismo que hace el
    /// visor de la app con `Camara.orbitar`.
    static func visorOrbitado(camaraC: Camara, p: SIMD3<Float>, theta: Float, phi: Float = 0) -> Camara {
        var visor = Camara(posicion: camaraC.posicion, objetivo: p, fovGrados: camaraC.fovGrados)
        visor.orbitar(yaw: theta * .pi / 180, pitch: phi * .pi / 180)
        return visor
    }
    // lp< visor-orbitado

    // lp> visor-trasladado
    /// Un visor que se movió paralelo a la pieza (R29): en la ventana
    /// perpendicular al eje de C que pasa por P, corrido lo que hace falta
    /// para ver P con ángulo `theta` (y `phi`) y a la misma profundidad que
    /// C, mirando a través de la ventana. Es lo que hace el visor de la app
    /// al seguir la cabeza.
    ///
    /// θ = atan(x / D): con D = |C − P|, el ojo está a x = D·tan θ.
    static func visorTrasladado(camaraC: Camara, p: SIMD3<Float>, theta: Float, phi: Float = 0) -> Camara {
        let profundidad = simd_distance(camaraC.posicion, p)
        var visor = Camara(posicion: camaraC.posicion, objetivo: p, fovGrados: camaraC.fovGrados)
        visor.mirarPor(Ventana.frente(a: visor, centro: p, profundidad: profundidad), profundidad: profundidad,
                       x: profundidad * tan(theta * .pi / 180), y: profundidad * tan(phi * .pi / 180))
        return visor
    }
    // lp< visor-trasladado

    // lp> trayectoria
    /// Cómo se mueve el visor de un θ a otro: el barrido del medidor tiene
    /// que recorrer el mismo camino que la persona.
    enum Trayectoria: String, CaseIterable {
        /// Girando alrededor de P y mirándolo (el trackpad).
        case orbita
        /// Caminando paralelo a la pieza, sin girar (la cabeza, R29).
        case traslacion

        /// El visor en `theta` (y `phi`) grados por este camino.
        func visor(camaraC: Camara, p: SIMD3<Float>, theta: Float, phi: Float = 0) -> Camara {
            switch self {
            case .orbita:     MedidorIlusion.visorOrbitado(camaraC: camaraC, p: p, theta: theta, phi: phi)
            case .traslacion: MedidorIlusion.visorTrasladado(camaraC: camaraC, p: p, theta: theta, phi: phi)
            }
        }
    }
    // lp< trayectoria

    // lp> medir
    /// Mide la ilusión para un visor dado.
    ///
    /// - Parameters:
    ///   - homografia: G0 → G1.
    ///   - muestras: puntos de G0 que ve C (por ejemplo, un píxel de cada
    ///     tantos de la foto). Solo cuentan los que tienen imagen (q > 0).
    ///   - camaraC: la cámara de las fotos: θ se mide respecto a ella.
    ///   - p: el centro de la órbita (P).
    ///   - visor: dónde está y hacia dónde mira el visor.
    static func medir(homografia: Homografia, muestras: [SIMD3<Float>], camaraC: Camara,
                      p: SIMD3<Float>, visor: Camara) -> MedicionIlusion {
        medir(transformar: { homografia.q($0) > 1e-3 ? homografia.aplicar($0) : nil },
              muestras: muestras, camaraC: camaraC, p: p, visor: visor)
    }

    /// Lo mismo con cualquier G0 → G1, dada como función por punto (R26):
    /// con la estrategia por objeto cada muestra se transforma con la
    /// homografía de su objeto. Devuelve `nil` para un punto sin imagen.
    static func medir(transformar: (SIMD3<Float>) -> SIMD3<Float>?, muestras: [SIMD3<Float>],
                      camaraC: Camara, p: SIMD3<Float>, visor: Camara) -> MedicionIlusion {
        let f = (ladoImagen / 2) / tan(Double(visor.fovGrados) * .pi / 360)
        let theta = anguloAlrededor(visor.posicion, de: camaraC.posicion, p: p)

        // Lo que ve el visor: cada punto de G0 llevado a G1 y proyectado.
        let ojoVisor = Ojo(camara: visor, focal: f)
        var puntos: [SIMD3<Double>] = [], objetivo: [SIMD2<Double>] = []
        for x in muestras {
            guard let x1 = transformar(x), let px = ojoVisor.proyectar(SIMD3<Double>(x1)) else { continue }
            puntos.append(SIMD3<Double>(x))
            objetivo.append(px)
        }

        // Dos arranques: el reflejo del visor (−θ, lo esperado con s > 0) y el
        // visor mismo (+θ, lo esperado con s < 0). Gana el de menor error.
        var mejor: (ojo: Ojo, error: Double)?
        for signo: Float in [-1, 1] {
            let inicio = visorOrbitado(camaraC: camaraC, p: p, theta: signo * theta)
            let ajuste = ajustarPose(Ojo(camara: inicio, focal: f), puntos: puntos, objetivo: objetivo)
            if mejor == nil || ajuste.error < mejor!.error { mejor = ajuste }
        }
        let error = Float(mejor!.error)
        let cPrima = SIMD3<Float>(mejor!.ojo.centro)
        return MedicionIlusion(theta: theta,
                               thetaAparente: anguloAlrededor(cPrima, de: camaraC.posicion, p: p),
                               errorPixeles: error,
                               errorGrados: error * visor.fovGrados / Float(ladoImagen),
                               observadorAparente: cPrima)
    }
    // lp< medir

    /// Mide de θ = −rango…rango grados, cada `paso`, por la `trayectoria`
    /// (por defecto la órbita horizontal).
    static func barrido(homografia: Homografia, muestras: [SIMD3<Float>], camaraC: Camara,
                        p: SIMD3<Float>, rango: Float = 30, paso: Float = 1,
                        trayectoria: Trayectoria = .orbita) -> [MedicionIlusion] {
        barrido(transformar: { homografia.q($0) > 1e-3 ? homografia.aplicar($0) : nil },
                muestras: muestras, camaraC: camaraC, p: p, rango: rango, paso: paso, trayectoria: trayectoria)
    }

    /// El barrido con cualquier G0 → G1 por punto (ver `medir(transformar:…)`).
    static func barrido(transformar: (SIMD3<Float>) -> SIMD3<Float>?, muestras: [SIMD3<Float>],
                        camaraC: Camara, p: SIMD3<Float>, rango: Float = 30, paso: Float = 1,
                        trayectoria: Trayectoria = .orbita) -> [MedicionIlusion] {
        stride(from: -rango, through: rango, by: paso).map { theta in
            medir(transformar: transformar, muestras: muestras, camaraC: camaraC, p: p,
                  visor: trayectoria.visor(camaraC: camaraC, p: p, theta: theta))
        }
    }

    /// El primer |θ| hacia cada lado en que el error pasa `umbral` grados.
    /// `nil` si no lo pasa dentro del barrido.
    static func thetaMax(_ barrido: [MedicionIlusion], umbral: Float) -> (negativo: Float?, positivo: Float?) {
        let positivo = barrido.filter { $0.theta > 0 }.sorted { $0.theta < $1.theta }
            .first { $0.errorGrados > umbral }?.theta
        let negativo = barrido.filter { $0.theta < 0 }.sorted { $0.theta > $1.theta }
            .first { $0.errorGrados > umbral }.map { -$0.theta }
        return (negativo, positivo)
    }

    /// El ángulo con signo, alrededor del eje vertical que pasa por P, entre
    /// (C − P) y (x − P), en grados, en (−180, 180].
    static func anguloAlrededor(_ x: SIMD3<Float>, de c: SIMD3<Float>, p: SIMD3<Float>) -> Float {
        let a = c - p, b = x - p
        var d = atan2(b.x, b.z) - atan2(a.x, a.z)
        if d > .pi { d -= 2 * .pi }
        if d <= -.pi { d += 2 * .pi }
        return d * 180 / .pi
    }
}

// MARK: - El ojo y el ajuste de pose

/// Una cámara de visión por computador: centro, giro y focal en píxeles.
/// Filas del giro: derecha, abajo y adelante (convención de visión, con
/// determinante +1). Con "arriba" en vez de "abajo" el giro sería un
/// espejo, y el ajuste buscaría un observador reflejado.
struct Ojo {
    var centro: SIMD3<Double>
    var giro: simd_double3x3      // filas: derecha, abajo, adelante (se guarda transpuesta)
    let focal: Double

    init(centro: SIMD3<Double>, giro: simd_double3x3, focal: Double) {
        self.centro = centro
        self.giro = giro
        self.focal = focal
    }

    /// El ojo de una `Camara` que mira a su objetivo con Y arriba.
    init(camara: Camara, focal: Double) {
        let c = SIMD3<Double>(camara.posicion)
        let adelante = simd_normalize(SIMD3<Double>(camara.objetivo) - c)
        let derecha = simd_normalize(simd_cross(adelante, SIMD3<Double>(camara.arriba)))
        let abajo = simd_cross(adelante, derecha)
        // simd guarda por columnas: la transpuesta de "filas = ejes".
        self.init(centro: c, giro: simd_double3x3(rows: [derecha, abajo, adelante]), focal: focal)
    }

    /// El píxel de `x` (origen en el centro de la imagen), o `nil` si está
    /// detrás del ojo.
    func proyectar(_ x: SIMD3<Double>) -> SIMD2<Double>? {
        let y = giro * (x - centro)
        guard y.z > 1e-9 else { return nil }
        return SIMD2(focal * y.x / y.z, focal * y.y / y.z)
    }
}

/// Rodrigues: el giro de |w| radianes alrededor de w.
private func rotacion(_ w: SIMD3<Double>) -> simd_double3x3 {
    let t = simd_length(w)
    guard t > 1e-12 else { return matrix_identity_double3x3 }
    return simd_double3x3(simd_quatd(angle: t, axis: w / t))
}

/// Las diferencias (en píxeles, x e y) entre lo que ve `ojo` y `objetivo`.
/// Un punto detrás del ojo cuenta como un error enorme: es imposible.
private func residuos(_ ojo: Ojo, _ puntos: [SIMD3<Double>], _ objetivo: [SIMD2<Double>]) -> [Double] {
    var r: [Double] = []
    r.reserveCapacity(puntos.count * 2)
    for (x, o) in zip(puntos, objetivo) {
        if let p = ojo.proyectar(x) { r += [p.x - o.x, p.y - o.y] } else { r += [1e4, 1e4] }
    }
    return r
}

private func rms(_ r: [Double]) -> Double {
    (r.reduce(0) { $0 + $1 * $1 } / Double(max(1, r.count / 2))).squareRoot()
}

/// Mueve el ojo un paso `d`: giro pequeño `d[0..2]` (Rodrigues) y
/// desplazamiento `d[3..5]`.
private func mover(_ ojo: Ojo, _ d: [Double]) -> Ojo {
    var o = ojo
    // Un giro pequeño en el marco del ojo, después del que ya tiene.
    o.giro = rotacion(SIMD3(d[0], d[1], d[2])) * ojo.giro
    o.centro += SIMD3(d[3], d[4], d[5])
    return o
}

// lp> ajustar-pose
/// Gauss-Newton amortiguado (Levenberg-Marquardt) sobre los 6 grados de
/// libertad de la pose: tres de giro y tres de posición. La focal no se
/// toca: es el ojo de verdad.
///
/// En cada iteración: jacobiano numérico (6 columnas, diferencias hacia
/// adelante), ecuaciones normales `(JᵀJ + λ·diag)·δ = −Jᵀr`, y se acepta el
/// paso solo si baja el error. Si no baja, se amortigua más (λ × 10).
private func ajustarPose(_ inicio: Ojo, puntos: [SIMD3<Double>], objetivo: [SIMD2<Double>],
                         iteraciones: Int = 15) -> (ojo: Ojo, error: Double) {
    var ojo = inicio
    var r = residuos(ojo, puntos, objetivo)
    var error = rms(r)
    guard puntos.count >= 4 else { return (ojo, error) }
    var lambda = 1e-3
    let h: [Double] = [1e-6, 1e-6, 1e-6, 1e-5, 1e-5, 1e-5]

    for _ in 0..<iteraciones {
        var jac: [[Double]] = []
        for k in 0..<6 {
            var d = [Double](repeating: 0, count: 6)
            d[k] = h[k]
            let rk = residuos(mover(ojo, d), puntos, objetivo)
            jac.append(zip(rk, r).map { ($0 - $1) / h[k] })
        }
        var a = [[Double]](repeating: [Double](repeating: 0, count: 6), count: 6)
        var g = [Double](repeating: 0, count: 6)
        for i in 0..<6 {
            for j in 0..<6 { a[i][j] = zip(jac[i], jac[j]).reduce(0) { $0 + $1.0 * $1.1 } }
            g[i] = zip(jac[i], r).reduce(0) { $0 + $1.0 * $1.1 }
        }
        var mejoro = false
        for _ in 0..<6 where !mejoro {
            var am = a
            for i in 0..<6 { am[i][i] += lambda * (a[i][i] + 1e-9) }
            guard let d = resolver(am, g.map { -$0 }) else { lambda *= 10; continue }
            let nuevo = mover(ojo, d)
            let rn = residuos(nuevo, puntos, objetivo), en = rms(rn)
            if en < error {
                (ojo, r, error) = (nuevo, rn, en)
                lambda = max(1e-7, lambda / 10)
                mejoro = true
            } else {
                lambda *= 10
            }
        }
        if !mejoro { break }
    }
    return (ojo, error)
}
// lp< ajustar-pose

/// Resuelve A·x = b (6×6) por eliminación gaussiana con pivoteo parcial.
private func resolver(_ a: [[Double]], _ b: [Double]) -> [Double]? {
    let n = b.count
    var m = zip(a, b).map { $0 + [$1] }
    for c in 0..<n {
        guard let p = (c..<n).max(by: { abs(m[$0][c]) < abs(m[$1][c]) }), abs(m[p][c]) > 1e-14 else { return nil }
        m.swapAt(c, p)
        for i in (c + 1)..<n {
            let f = m[i][c] / m[c][c]
            for j in c...n { m[i][j] -= f * m[c][j] }
        }
    }
    var x = [Double](repeating: 0, count: n)
    for i in stride(from: n - 1, through: 0, by: -1) {
        var s = m[i][n]
        for j in (i + 1)..<n { s -= m[i][j] * x[j] }
        x[i] = s / m[i][i]
    }
    return x
}
