//  Homografia.swift — ReverspectiveLab
//  La transformación G0 → G1 como una sola matriz 4×4.
//
//  La inversión en 1/z con estrategia global (R14) no necesita fotos: es una
//  homografía 3D (una transformación proyectiva del espacio) que deja fijo
//  cada rayo que sale de C. Con Y = X − C (el punto visto desde C):
//
//      X' = C + Y / q,    q = ℓ·Y + m,    ℓ = (1 + s)·n,    m = −s
//
//  donde n·Y = 1 es el plano pivote. En coordenadas homogéneas es la matriz
//
//      ┌ I   0 ┐
//      └ ℓᵀ  m ┘
//
//  y por eso lleva planos a planos y rectas a rectas. `s` recorre un camino
//  continuo de G0 a G1: −1 es la identidad, 0 aplasta todo en el pivote (un
//  cuadro plano) y 1 es la reverspectiva. Desde C, ninguno de esos pasos
//  cambia la imagen.

import simd

// lp> plano-pivote
/// El plano que la homografía deja quieto: un punto y una normal.
///
/// Se guarda así (y no como `n`) porque es como se piensa: "un plano
/// frontal a D metros de C". `n` sale de aquí (ver `Homografia.n`).
struct PlanoPivote: Equatable {
    /// Un punto del plano, en el mundo.
    var punto: SIMD3<Float>
    /// La normal, unitaria. Su signo no importa: `n` la divide por
    /// `normal·(punto − C)` y el signo se cancela.
    var normal: SIMD3<Float>

    /// El plano perpendicular al eje de C a distancia `D`, opcionalmente
    /// girado (`giro`, alrededor del eje vertical de C) e inclinado
    /// (`inclinacion`, alrededor de su eje horizontal), en radianes.
    ///
    /// Frontal es lo que hace la estrategia global de R14. Girarlo o
    /// inclinarlo es un parámetro nuevo: deja quieta otra pared en vez del
    /// plano frontal.
    static func frontal(camara: Camara, distancia D: Float,
                        giro: Float = 0, inclinacion: Float = 0) -> PlanoPivote {
        let adelante = simd_normalize(camara.objetivo - camara.posicion)
        let derecha = simd_normalize(simd_cross(adelante, camara.arriba))
        let arriba = simd_cross(derecha, adelante)
        let girada = simd_quatf(angle: giro, axis: arriba).act(adelante)
        let normal = simd_quatf(angle: inclinacion, axis: derecha).act(girada)
        return PlanoPivote(punto: camara.posicion + adelante * D, normal: simd_normalize(normal))
    }
}
// lp< plano-pivote

// lp> homografia
/// La homografía G0 → G1: un centro C y la última fila de la matriz, (ℓ, m).
///
/// Guarda (ℓ, m) directamente porque no toda homografía útil sale de un
/// plano pivote y un `s`: las de la estrategia por objeto e híbrida (R26)
/// tienen otra ℓ por objeto. Los dos constructores de abajo cubren los dos
/// casos.
struct Homografia {
    /// El centro de proyección: la cámara C. Sus rayos quedan fijos.
    let centro: SIMD3<Float>
    /// ℓ y m: la última fila de la matriz (lo único que no es identidad).
    let l: SIMD3<Float>
    let m: Float
    /// El factor de relieve: m = −s. −1 = identidad, 0 = cuadro plano,
    /// 1 = inversión completa.
    let s: Float
    /// El plano de los puntos que no se mueven (q = 1). Lo usan las guías.
    let pivote: PlanoPivote

    /// La homografía de un plano pivote y un `s`: `ℓ = (1 + s)·n`, `m = −s`,
    /// con `n·Y = 1` el plano. Es la estrategia global de R14.
    init(centro: SIMD3<Float>, pivote: PlanoPivote, s: Float) {
        let n = pivote.normal / simd_dot(pivote.normal, pivote.punto - centro)
        self.centro = centro
        self.pivote = pivote
        self.s = s
        self.l = (1 + s) * n
        self.m = -s
    }

    /// Atajo para el caso de la app: plano frontal a D de la cámara C.
    init(camara: Camara, distancia D: Float, s: Float, giro: Float = 0, inclinacion: Float = 0) {
        self.init(centro: camara.posicion,
                  pivote: .frontal(camara: camara, distancia: D, giro: giro, inclinacion: inclinacion),
                  s: s)
    }

    // lp> homografia-por-objeto
    /// La homografía de un objeto con la fórmula general de R7 en 1/z
    /// (R26). Para el objeto b, con W = 1/D y w_b = 1/d_b (medianas de z):
    ///
    ///     w' = [W + (W − w_b)·s_orden] + (w_b − w)·s_relieve = A_b − s·w
    ///     A_b = W + (W − w_b)·s_orden + w_b·s
    ///
    /// Es afín en w = 1/z, y eso es una homografía: `1/z' = A_b − s/z`
    /// equivale a `q = A_b·z − s`, o sea `ℓ = A_b·adelante` y `m = −s`. Cada
    /// objeto tiene su A_b (su propia ℓ); con `s_orden = s` (la global)
    /// A_b = W·(1 + s) para todos y sale la de siempre.
    ///
    /// - Parameters:
    ///   - pivotesZ: las medianas de z (`PivotesPorEspacio.profundidad`).
    ///   - sOrden, sRelieve: los de `ParametrosInversion` (`sOrden`, `s`).
    ///     Van aparte para poder darle a un objeto otro `s` sin cambiar el
    ///     orden entre objetos (R26.5).
    static func deObjeto(_ id: UInt16, camara: Camara, pivotesZ: Pivotes,
                         sOrden: Float, sRelieve s: Float) -> Homografia {
        let adelante = simd_normalize(camara.objetivo - camara.posicion)
        let W = 1 / pivotesZ.global, wb = 1 / pivotesZ.pivote(de: id)
        let A = W + (W - wb) * sOrden + wb * s
        let l = A * adelante
        // El plano fijo (q = 1): ℓ·Y = 1 + s, frontal a z = (1 + s)/A. Si no
        // existe (s = −1 o A = 0), se usa el pivote global, que sirve igual
        // para dibujar las guías.
        let zFijo: Float = abs(1 + s) > 1e-4 && abs(A) > 1e-6 && (1 + s) / A > 0 ? (1 + s) / A : pivotesZ.global
        return Homografia(centro: camara.posicion, l: l, m: -s, s: s,
                          pivote: PlanoPivote(punto: camara.posicion + adelante * zFijo, normal: adelante))
    }
    // lp< homografia-por-objeto

    /// Directo con (ℓ, m); lo usa `deObjeto`.
    private init(centro: SIMD3<Float>, l: SIMD3<Float>, m: Float, s: Float, pivote: PlanoPivote) {
        self.centro = centro
        self.l = l
        self.m = m
        self.s = s
        self.pivote = pivote
    }

    /// El plano pivote escrito como `n·Y = 1`, con Y relativo a C.
    ///
    /// Si el plano es `ν·(X − Q) = 0`, con Y = X − C queda
    /// `ν·Y = ν·(Q − C)`; dividir por ese número deja 1 a la derecha.
    var n: SIMD3<Float> {
        pivote.normal / simd_dot(pivote.normal, pivote.punto - centro)
    }

    /// q = ℓ·Y + m: la cuarta coordenada homogénea de H·X.
    ///
    /// Es lo que divide: q > 1 acerca el punto a C y q < 1 lo aleja. Con
    /// q ≤ 0 el punto se iría al infinito o detrás de C: es lo que el
    /// recorte de R14 evita y lo que el shader de la malla descarta.
    func q(_ x: SIMD3<Float>) -> Float {
        simd_dot(l, x - centro) + m
    }

    /// El punto de G1 que corresponde a `x` de G0: el mismo rayo, otra
    /// distancia.
    func aplicar(_ x: SIMD3<Float>) -> SIMD3<Float> {
        centro + (x - centro) / q(x)
    }

    /// La misma transformación como matriz del mundo, para el shader:
    /// `T(C)·H·T(−C)`. Primero lleva C al origen, aplica H y la devuelve.
    ///
    /// Su resultado es homogéneo: `(C·q + Y, q)`. Al dividir por la cuarta
    /// coordenada queda `C + Y/q`, lo mismo que `aplicar`, y esa cuarta
    /// coordenada es justo el `q` que necesita la corrección de texturas.
    var matriz: simd_float4x4 {
        let h = simd_float4x4(columns: (SIMD4<Float>(1, 0, 0, l.x),
                                        SIMD4<Float>(0, 1, 0, l.y),
                                        SIMD4<Float>(0, 0, 1, l.z),
                                        SIMD4<Float>(0, 0, 0, m)))
        return traslacion(centro) * h * traslacion(-centro)
    }

    /// El punto de fuga de la dirección `d`, ya hecho físico.
    ///
    /// Un punto de fuga es el punto del infinito `(d, 0)` en homogéneas. H
    /// lo lleva a `(d, ℓ·d)`: un punto real a `d/(ℓ·d)` de C, donde se
    /// cruzan en G1 todas las rectas que en G0 eran paralelas a `d`. Es la
    /// punta de la pirámide del pasillo.
    ///
    /// - Returns: `nil` si `ℓ·d ≈ 0`: las rectas paralelas al plano pivote
    ///   siguen paralelas en G1 (por eso las verticales de Hughes quedan
    ///   verticales).
    func fugaFisica(direccion d: SIMD3<Float>) -> SIMD3<Float>? {
        let w = simd_dot(l, d)
        guard abs(w) > 1e-6 else { return nil }
        return centro + d / w
    }

    /// El plano `n·Y = k` donde cae el infinito de G0: k = 1/(1 + s).
    /// Todos los puntos de fuga físicos están en él. `nil` con s = −1, donde
    /// el infinito sigue en el infinito.
    var kPlanoDelInfinito: Float? {
        abs(1 + s) > 1e-6 ? 1 / (1 + s) : nil
    }

    /// El plano `n·Y = k` de G0 que se va al infinito: k = s/(1 + s) (donde
    /// q = 0). Solo está delante de C si s > 0: lo que esté entre C y ese
    /// plano no tiene imagen.
    var kPlanoDeFuga: Float? {
        s > 1e-6 ? s / (1 + s) : nil
    }
}
// lp< homografia

/// Matriz de traslación (la columna 3 es el desplazamiento).
func traslacion(_ t: SIMD3<Float>) -> simd_float4x4 {
    var m = matrix_identity_float4x4
    m.columns.3 = SIMD4<Float>(t, 1)
    return m
}
