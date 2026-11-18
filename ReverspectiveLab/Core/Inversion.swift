//  Inversion.swift — ReverspectiveLab
//  El corazón de la reverspectiva: a cada píxel se le cambia la distancia
//  d por una d' que voltea el relieve. Lo cerca pasa a estar lejos y
//  viceversa, siempre sobre el mismo rayo, así que desde C se ve igual.
//
//  Hay dos espacios donde se puede voltear (`EspacioInversion`): sobre la
//  distancia radial d (v0.2) o sobre w = 1/z, el inverso de la profundidad
//  (v0.3). La fórmula es la misma; lo que cambia es la variable.

import simd

/// Cómo se elige el pivote alrededor del cual se voltea el relieve.
enum Estrategia: String, CaseIterable {
    /// Un solo pivote para toda la escena: se voltea todo, incluido el
    /// orden entre objetos.
    case global = "Global"
    /// Cada objeto se voltea alrededor de su propio pivote y se queda a su
    /// distancia promedio: el orden entre objetos se conserva.
    case porObjeto = "Por objeto"
    /// Entre las dos: el orden entre objetos se voltea en otra medida
    /// (`sOrden`) que el relieve de cada objeto (`s`).
    case hibrida = "Híbrida"
}

// lp> espacio-inversion
/// En qué variable se voltea el relieve.
enum EspacioInversion: String, CaseIterable {
    /// Sobre la distancia radial d (la de v0.2). Dobla los planos: una
    /// pared plana sale curva.
    case distancia = "Distancia"
    /// Sobre w = 1/z, con z la profundidad a lo largo del eje de C. En un
    /// plano, 1/z es lineal en las coordenadas de la imagen, y la fórmula es
    /// lineal en w: los planos siguen siendo planos.
    case inversoProfundidad = "1/z"
}
// lp< espacio-inversion

/// Las medianas de una magnitud por píxel (la distancia d o la profundidad
/// z), calculadas una vez a partir de las fotos: los pivotes de la
/// inversión en ese espacio.
struct Pivotes {
    /// D: mediana de todos los píxeles válidos.
    let global: Float
    /// d_b(k): mediana de los píxeles de cada objeto.
    let porObjeto: [UInt16: Float]
    /// Los mismos d_b en un arreglo indexado por ID (el global donde no hay
    /// objeto). `invertir` lo consulta una vez por píxel —un millón de veces
    /// con N = 1024— y leer un arreglo es mucho más barato que buscar en
    /// un diccionario.
    private let pivotePorID: [Float]

    /// Calcula D y un d_b por cada ID que aparezca en la foto (sin el 0).
    /// `distancias` puede ser cualquier magnitud por píxel: d o z.
    init(distancias: [Float], ids: [UInt16]) {
        let global = mediana(distancias: distancias, ids: ids) ?? 0
        var porObjeto: [UInt16: Float] = [:]
        for id in Set(ids) where id != 0 {
            porObjeto[id] = mediana(distancias: distancias, ids: ids, soloID: id)
        }
        self.init(global: global, porObjeto: porObjeto)
    }

    /// Pivotes dados a mano (lo usan las pruebas, y el otro `init`).
    init(global: Float, porObjeto: [UInt16: Float]) {
        self.global = global
        self.porObjeto = porObjeto
        var pivotePorID = [Float](repeating: global, count: Int(porObjeto.keys.max() ?? 0) + 1)
        for (id, pivote) in porObjeto {
            pivotePorID[Int(id)] = pivote
        }
        self.pivotePorID = pivotePorID
    }

    /// d_b del objeto `id`. Un ID sin pivote no debería pasar; se usa el
    /// global para no fallar.
    func pivote(de id: UInt16) -> Float {
        Int(id) < pivotePorID.count ? pivotePorID[Int(id)] : global
    }

    /// Valor mínimo permitido después de invertir: el 5 % del pivote
    /// global. Evita que un vértice quede pegado a C o detrás de ella
    /// (d' ≤ 0 o z' ≤ 0), que daría triángulos gigantes.
    var dMinima: Float { 0.05 * global }
}

// lp> pivotes-espacio
/// Los pivotes de los dos espacios: medianas de d y medianas de z.
struct PivotesPorEspacio {
    let distancia: Pivotes
    let profundidad: Pivotes

    /// Calcula los dos juegos de medianas a partir de las fotos.
    ///
    /// La profundidad de cada píxel sale de su distancia radial:
    /// `z = d · dot(r, adelante)`, porque d se mide a lo largo del rayo y z
    /// a lo largo del eje de C. Las medianas reutilizan `mediana`.
    init(distancias: [Float], ids: [UInt16], rayos: [SIMD3<Float>], adelante: SIMD3<Float>) {
        let profundidades = zip(distancias, rayos).map { d, r in d * simd_dot(r, adelante) }
        self.init(distancia: Pivotes(distancias: distancias, ids: ids),
                  profundidad: Pivotes(distancias: profundidades, ids: ids))
    }

    init(distancia: Pivotes, profundidad: Pivotes) {
        self.distancia = distancia
        self.profundidad = profundidad
    }

    /// Los pivotes del espacio pedido.
    func en(_ espacio: EspacioInversion) -> Pivotes {
        switch espacio {
        case .distancia: distancia
        case .inversoProfundidad: profundidad
        }
    }
}
// lp< pivotes-espacio

/// Qué inversión aplicar: la estrategia, sus factores y el espacio.
struct ParametrosInversion: Equatable {
    var estrategia: Estrategia = .global
    /// Factor de inversión del relieve, en [−1, 1]. −1 = la escena tal cual
    /// (en la global: d' = d); 0 = todo aplanado en el pivote; 1 = inversión
    /// completa. Es el `s_relieve` de R7. Los negativos llegaron en v0.4,
    /// para recorrer G0 → G1 de forma continua.
    var s: Float = 1
    /// Cuánto se voltea el orden entre objetos en la estrategia híbrida,
    /// de −1 a 1. Las otras estrategias lo fijan solas (ver `sOrden`).
    var sOrdenHibrida: Float = 0.5
    /// En qué variable se invierte. Por defecto, la distancia de v0.2.
    var espacio: EspacioInversion = .distancia

    /// El `s_orden` de la fórmula general para la estrategia elegida:
    /// - global: igual a `s`, todo se voltea junto;
    /// - por objeto: −1, cada objeto se queda en su distancia promedio;
    /// - híbrida: el que se eligió.
    var sOrden: Float {
        switch estrategia {
        case .global: s
        case .porObjeto: -1
        case .hibrida: sOrdenHibrida
        }
    }
}

// lp> formula-general
/// La fórmula general de la inversión (R7), sin recorte:
///
///     d' = [D + (D − d_b)·s_orden] + (d_b − d)·s_relieve
///
/// El corchete es dónde queda el objeto (su pivote movido); el segundo
/// término es su relieve volteado alrededor de ese punto. Con
/// `s_orden = s_relieve = s` los d_b se cancelan y queda la global,
/// `D + (D − d)·s`; con `s_orden = −1` el corchete vale d_b y queda la
/// por objeto, `d_b + (d_b − d)·s`.
///
/// No sabe qué es d: el espacio 1/z la usa con w = 1/z, W = 1/D y
/// w_b = 1/d_b en lugar de d, D y d_b.
func distanciaInvertida(d: Float, pivoteGlobal D: Float, pivoteObjeto db: Float,
                        sOrden: Float, sRelieve: Float) -> Float {
    (D + (D - db) * sOrden) + (db - d) * sRelieve
}
// lp< formula-general

/// Invierte la distancia radial de un píxel: `(d, ID, estrategia, s) → d'`.
///
/// Aplica la fórmula general con los factores de `parametros` y luego el
/// **recorte**: si d' queda por debajo de `pivotes.dMinima`, se fija en
/// ese valor y se avisa con `recortado`. Es la restricción
/// `d < d_b(1 + s)/s` del diseño (que garantiza d' > 0), con un margen.
///
/// - Returns: la distancia nueva y si hubo que recortarla.
func invertirDistancia(d: Float, id: UInt16, parametros: ParametrosInversion,
                       pivotes: Pivotes) -> (d: Float, recortado: Bool) {
    let db = pivotes.pivote(de: id)
    let nueva = distanciaInvertida(d: d, pivoteGlobal: pivotes.global, pivoteObjeto: db,
                                   sOrden: parametros.sOrden, sRelieve: parametros.s)
    if nueva < pivotes.dMinima {
        return (pivotes.dMinima, true)
    }
    return (nueva, false)
}

// lp> z-maxima
/// La profundidad más lejana a la que puede quedar un vértice en el
/// espacio 1/z, en metros: `wMin = 1/zMaxima`.
///
/// El far plane del visor es 20 m. Con 15 queda un margen de 5 m para
/// alejar el visor detrás de C sin que lo más lejano de la pieza se corte.
/// Es más que lo que necesitan las escenas: en el pasillo, con global y
/// s = 1, lo más lejano queda en z' = 6.95; en la de prueba, en 14.51.
let zMaxima: Float = 15
// lp< z-maxima

// lp> invertir-profundidad
/// Invierte la profundidad de un píxel en el espacio 1/z: `(z, ID) → z'`.
///
/// La misma fórmula general, sobre w = 1/z:
///
///     w' = [W + (W − w_b)·s_orden] + (w_b − w)·s_relieve
///
/// con W = 1/mediana(z) global y w_b = 1/mediana(z del objeto).
///
/// **Recorte.** Lo peligroso es lo *cercano*: si w ≥ (1 + s)·W/s, entonces
/// w' ≤ 0 y el punto se iría al infinito o detrás de C. Lo lejano es
/// seguro: w → 0 da un w' finito (con global y s = 1, z' = D/2). Por eso:
/// - w' ≥ wMin = 1/`zMaxima`: nada más lejos que `zMaxima` (incluye w' ≤ 0);
/// - z' ≥ 0.05·D (`dMinima`), por simetría con el recorte en distancia.
/// En los dos casos el píxel cuenta como recortado.
///
/// - Returns: la profundidad nueva y si hubo que recortarla.
func invertirProfundidad(z: Float, id: UInt16, parametros: ParametrosInversion,
                         pivotes: Pivotes) -> (z: Float, recortado: Bool) {
    let W = 1 / pivotes.global
    let wb = 1 / pivotes.pivote(de: id)
    let w = 1 / z
    let nueva = distanciaInvertida(d: w, pivoteGlobal: W, pivoteObjeto: wb,
                                   sOrden: parametros.sOrden, sRelieve: parametros.s)
    let wMin = 1 / zMaxima
    let wMax = 1 / pivotes.dMinima
    if nueva < wMin { return (zMaxima, true) }
    if nueva > wMax { return (pivotes.dMinima, true) }
    return (1 / nueva, false)
}
// lp< invertir-profundidad

// lp> invertir
/// Invierte un píxel en el espacio que digan los parámetros y devuelve
/// siempre una **distancia radial** d': el vértice se sigue moviendo por su
/// rayo, `p' = C + r·d'`, así que desde C la pieza se ve igual.
///
/// - Parameters:
///   - d: la distancia radial del píxel (la foto de distancia).
///   - coseno: `dot(r, adelante_C)` del rayo del píxel. Pasa de d a z
///     (`z = d·coseno`) y de vuelta (`d' = z'/coseno`).
func invertir(d: Float, coseno: Float, id: UInt16, parametros: ParametrosInversion,
              pivotes: PivotesPorEspacio) -> (d: Float, recortado: Bool) {
    switch parametros.espacio {
    case .distancia:
        return invertirDistancia(d: d, id: id, parametros: parametros, pivotes: pivotes.distancia)
    case .inversoProfundidad:
        let r = invertirProfundidad(z: d * coseno, id: id, parametros: parametros,
                                    pivotes: pivotes.profundidad)
        return (r.z / coseno, r.recortado)
    }
}
// lp< invertir
