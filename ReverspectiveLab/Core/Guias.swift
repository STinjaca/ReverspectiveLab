//  Guias.swift — ReverspectiveLab
//  El modo debug (R18): segmentos que muestran cómo trabaja la homografía.
//  Aristas de G0 y de G1, líneas de visión desde C, correspondencias,
//  puntos de fuga físicos y los planos especiales.
//
//  Aquí solo se calcula **qué** dibujar, como segmentos de colores en el
//  mundo (matemática pura, probada con `swift test`). Dibujarlos es trabajo
//  de `Rendering/Lineas.swift`.

import simd

// lp> guias-escena
/// Lo que una escena declara para el modo debug.
struct GuiasEscena {
    /// Segmentos de G0 que vale la pena ver: bordes de caras, juntas del
    /// piso, perfiles de una superficie curva. Solo los que ve C.
    var aristas: [(SIMD3<Float>, SIMD3<Float>)] = []
    /// Familias de rectas paralelas: cada una tiene un punto de fuga.
    var familias: [FamiliaParalelas] = []
}

extension GuiasEscena {
    /// Una curva `f(t)`, t de 0 a 1, partida en `n` segmentos: para los
    /// perfiles de superficies curvas (la esfera, la cara).
    static func polilinea(_ n: Int, _ f: (Float) -> SIMD3<Float>) -> [(SIMD3<Float>, SIMD3<Float>)] {
        (0..<n).map { (f(Float($0) / Float(n)), f(Float($0 + 1) / Float(n))) }
    }

    /// Los segmentos entre puntos consecutivos de `puntos`, cerrando el
    /// contorno si `cerrado`.
    static func contorno(_ puntos: [SIMD3<Float>], cerrado: Bool = true) -> [(SIMD3<Float>, SIMD3<Float>)] {
        let n = cerrado ? puntos.count : puntos.count - 1
        return (0..<n).map { (puntos[$0], puntos[($0 + 1) % puntos.count]) }
    }

    /// Las tres familias de los ejes del mundo, con nombres genéricos.
    static let familiasEjes = [
        FamiliaParalelas(nombre: "hacia el fondo (z)", direccion: [0, 0, -1]),
        FamiliaParalelas(nombre: "transversales (x)", direccion: [1, 0, 0]),
        FamiliaParalelas(nombre: "verticales (y)", direccion: [0, 1, 0]),
    ]
}

/// Una dirección y su nombre ("a lo largo del pasillo").
struct FamiliaParalelas {
    let nombre: String
    let direccion: SIMD3<Float>
}
// lp< guias-escena

// lp> capa-debug
/// Un trazo del modo debug: una sola cosa que se dibuja, con su color. Las
/// capas que ve el usuario (`CapaDebug`) agrupan trazos.
enum TrazoDebug: CaseIterable {
    case fantasmaG0, aristasG1, fugas, pivote, planosInfinito, lineasDeVision, correspondencias

    /// RGBA. Los mismos tonos que el laboratorio web, para que se lean igual.
    var color: SIMD4<Float> {
        switch self {
        case .fantasmaG0:       [0.14, 0.71, 0.65, 0.9]
        case .aristasG1:        [0.94, 0.54, 0.14, 1.0]
        case .fugas:            [0.88, 0.28, 0.60, 0.9]
        case .pivote:           [0.55, 0.42, 0.94, 0.6]
        case .planosInfinito:   [0.88, 0.28, 0.60, 0.45]
        case .lineasDeVision:   [0.50, 0.56, 0.64, 0.45]
        case .correspondencias: [0.90, 0.92, 0.95, 0.7]
        }
    }
}

/// Una capa del modo debug, como la ve el usuario. Es una tabla: cada caso
/// trae su nombre, sus trazos y el color de su muestra en el panel. En v0.4
/// había una capa por trazo (siete); en v0.5 se agruparon en cuatro, que es
/// lo que se usa de verdad (R24).
enum CapaDebug: String, CaseIterable, Hashable {
    case g0 = "G0 (la escena)"
    case g1 = "G1 y sus fugas"
    case planos = "Planos: pivote e infinito"
    case rayos = "Rayos de C"

    var trazos: [TrazoDebug] {
        switch self {
        case .g0:     [.fantasmaG0]
        case .g1:     [.aristasG1, .fugas]
        case .planos: [.pivote, .planosInfinito]
        case .rayos:  [.lineasDeVision, .correspondencias]
        }
    }

    /// El color de la muestra del panel: el de su primer trazo.
    var color: SIMD4<Float> { trazos[0].color }

    /// Las capas encendidas al arrancar: lo que más enseña sin saturar.
    static let porDefecto: Set<CapaDebug> = [.g0, .g1]
}
// lp< capa-debug

/// Un segmento de color en el mundo, listo para dibujar.
struct SegmentoGuia {
    let a: SIMD3<Float>
    let b: SIMD3<Float>
    let color: SIMD4<Float>
}

// lp> recortar-segmento
/// La parte del segmento a–b de G0 con `q ≥ qMinimo`.
///
/// q es afín a lo largo del segmento (`q(t) = q(a) + t·(q(b) − q(a))`), así
/// que el corte es un solo t. Hace falta porque un segmento que cruza
/// q = 0 pasa por el infinito en G1: transformar solo sus extremos daría el
/// pedazo equivocado (el que no existe). Con `qMinimo` > 0 además se evita
/// que la parte casi en el infinito llene la pantalla.
///
/// - Returns: el pedazo que queda, o `nil` si no queda nada.
func recortarSegmento(_ a: SIMD3<Float>, _ b: SIMD3<Float>, homografia h: Homografia,
                      qMinimo: Float) -> (SIMD3<Float>, SIMD3<Float>)? {
    let qa = h.q(a), qb = h.q(b)
    if qa >= qMinimo && qb >= qMinimo { return (a, b) }
    if qa < qMinimo && qb < qMinimo { return nil }
    let t = (qMinimo - qa) / (qb - qa)
    let corte = a + (b - a) * t
    return qa < qMinimo ? (corte, b) : (a, corte)
}
// lp< recortar-segmento

/// Arma los segmentos de las capas pedidas.
struct Guias {
    let guias: GuiasEscena
    /// La homografía global: la de los planos (pivote, infinito y fuga).
    let homografia: Homografia
    /// La homografía del objeto al que pertenece un punto de G0 (R26). Sin
    /// ella, todo usa `homografia` (la estrategia global).
    var homografiaDe: ((SIMD3<Float>) -> Homografia)? = nil
    /// Tamaño de los planos dibujados, en metros (lado del cuadrado).
    var ladoPlanos: Float = 4
    /// Recorte en q para lo que pasa cerca del infinito (ver `recortarSegmento`).
    var qMinimo: Float = 0.15

    private var c: SIMD3<Float> { homografia.centro }

    /// La homografía con que se transforma el punto `p` de G0.
    private func h(_ p: SIMD3<Float>) -> Homografia { homografiaDe?(p) ?? homografia }

    /// Todos los segmentos de las capas encendidas.
    func segmentos(capas: Set<CapaDebug>) -> [SegmentoGuia] {
        CapaDebug.allCases.filter(capas.contains).flatMap(segmentos(de:))
    }

    /// Los segmentos de una capa: los de todos sus trazos.
    func segmentos(de capa: CapaDebug) -> [SegmentoGuia] {
        capa.trazos.flatMap(segmentos(de:))
    }

    // lp> segmentos-de-capa
    /// Los segmentos de un trazo. Un caso por trazo.
    func segmentos(de trazo: TrazoDebug) -> [SegmentoGuia] {
        let color = trazo.color
        func seg(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SegmentoGuia { SegmentoGuia(a: a, b: b, color: color) }

        switch trazo {
        case .fantasmaG0:
            return guias.aristas.map { seg($0.0, $0.1) }

        case .aristasG1:
            return aristasG1().map { seg($0.0, $0.1) }

        case .fugas:
            // Una cruz en cada fuga física y, desde cada arista de G1
            // paralela a esa familia, su prolongación hasta la fuga: ahí se
            // ve que las paralelas de G0 se cruzan de verdad en G1.
            // Con una homografía por objeto (R26), la misma familia tiene una
            // fuga física por objeto: cada arista usa la de su objeto.
            var r: [SegmentoGuia] = []
            var fugas: [SIMD3<Float>] = []
            for familia in guias.familias {
                for (a, b) in guias.aristas where esParalela(a, b, a: familia.direccion) {
                    let ha = h((a + b) / 2)
                    guard let fuga = ha.fugaFisica(direccion: familia.direccion),
                          let (a0, b0) = recortarSegmento(a, b, homografia: ha, qMinimo: qMinimo) else { continue }
                    if !fugas.contains(where: { simd_distance($0, fuga) < 1e-3 }) { fugas.append(fuga) }
                    let a1 = ha.aplicar(a0), b1 = ha.aplicar(b0)
                    let masCerca = simd_distance(a1, fuga) < simd_distance(b1, fuga) ? a1 : b1
                    r.append(seg(masCerca, fuga))
                }
            }
            return fugas.flatMap { cruz(en: $0, color: color) } + r

        case .pivote:
            return rejilla(k: 1, color: color)

        case .planosInfinito:
            // El plano donde cae el infinito (n·Y = 1/(1+s)) y el que se va
            // al infinito (n·Y = s/(1+s)). Con s = 1 son el mismo plano.
            let ks = [homografia.kPlanoDelInfinito, homografia.kPlanoDeFuga].compactMap { $0 }
            return ks.flatMap { rejilla(k: $0, color: color, lineas: 3) }

        case .lineasDeVision:
            // De C hasta un poco más allá del más lejano de p₀ y p₁: el rayo
            // contiene a los dos.
            return puntosMuestra().map { p0 in
                let p1 = h(p0).aplicar(p0)
                let largo = max(simd_distance(p0, c), simd_distance(p1, c)) * 1.05
                return seg(c, c + simd_normalize(p0 - c) * largo)
            }

        case .correspondencias:
            return puntosMuestra().flatMap { p0 in
                let p1 = h(p0).aplicar(p0)
                return [seg(p0, p1)] + cruz(en: p1, color: color, tam: 0.03)
            }
        }
    }
    // lp< segmentos-de-capa

    /// Las aristas de G1: cada arista de G0 recortada en q y transformada con
    /// la homografía de su objeto (la de su punto medio).
    /// Por ser H proyectiva, la imagen de un segmento es el segmento entre
    /// las imágenes de sus extremos (si no cruza el infinito).
    func aristasG1() -> [(SIMD3<Float>, SIMD3<Float>)] {
        guias.aristas.compactMap { a, b in
            let ha = h((a + b) / 2)
            return recortarSegmento(a, b, homografia: ha, qMinimo: qMinimo)
                .map { (ha.aplicar($0.0), ha.aplicar($0.1)) }
        }
    }

    /// Extremos de las aristas (sin repetir), para las líneas de visión y
    /// las correspondencias. Solo los que tienen imagen.
    private func puntosMuestra() -> [SIMD3<Float>] {
        var vistos: [SIMD3<Float>] = []
        for (a, b) in guias.aristas {
            for p in [a, b] where h(p).q(p) >= qMinimo
                && !vistos.contains(where: { simd_distance($0, p) < 1e-3 }) {
                vistos.append(p)
            }
        }
        return vistos
    }

    /// ¿El segmento a–b es paralelo a la dirección `d`?
    private func esParalela(_ a: SIMD3<Float>, _ b: SIMD3<Float>, a d: SIMD3<Float>) -> Bool {
        let u = b - a
        guard simd_length(u) > 1e-6 else { return false }
        return simd_length(simd_cross(simd_normalize(u), simd_normalize(d))) < 1e-3
    }

    /// Tres segmentos cruzados en `p`. El tamaño crece con la distancia a C,
    /// para que se vean parecidas cerca y lejos.
    private func cruz(en p: SIMD3<Float>, color: SIMD4<Float>, tam: Float = 0.05) -> [SegmentoGuia] {
        let t = tam * max(simd_distance(p, c), 1) / 3
        return [SIMD3<Float>(1, 0, 0), [0, 1, 0], [0, 0, 1]].map {
            SegmentoGuia(a: p - $0 * t, b: p + $0 * t, color: color)
        }
    }

    /// Una rejilla cuadrada sobre el plano `n·Y = k`, centrada donde el eje
    /// de C (la dirección hacia el punto del pivote) lo cruza.
    func rejilla(k: Float, color: SIMD4<Float>, lineas: Int = 7) -> [SegmentoGuia] {
        let n = homografia.n
        let eje = simd_normalize(homografia.pivote.punto - c)
        let nd = simd_dot(n, eje)
        guard abs(nd) > 1e-6, k / nd > 0 else { return [] }
        let centro = c + eje * (k / nd)
        let normal = simd_normalize(n)
        var u = simd_cross([0, 1, 0], normal)
        if simd_length(u) < 1e-4 { u = [1, 0, 0] }
        u = simd_normalize(u)
        let v = simd_cross(normal, u)
        let h = ladoPlanos / 2
        var r: [SegmentoGuia] = []
        for i in 0..<lineas {
            let t = -h + ladoPlanos * Float(i) / Float(lineas - 1)
            r.append(SegmentoGuia(a: centro + u * t - v * h, b: centro + u * t + v * h, color: color))
            r.append(SegmentoGuia(a: centro + v * t - u * h, b: centro + v * t + u * h, color: color))
        }
        return r
    }
}
