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
/// La homografía G0 → G1 para un centro C, un plano pivote y un `s`.
struct Homografia {
    /// El centro de proyección: la cámara C. Sus rayos quedan fijos.
    let centro: SIMD3<Float>
    let pivote: PlanoPivote
    /// −1 = identidad, 0 = cuadro plano, 1 = inversión completa.
    let s: Float

    init(centro: SIMD3<Float>, pivote: PlanoPivote, s: Float) {
        self.centro = centro
        self.pivote = pivote
        self.s = s
    }

    /// Atajo para el caso de la app: plano frontal a D de la cámara C.
    init(camara: Camara, distancia D: Float, s: Float, giro: Float = 0, inclinacion: Float = 0) {
        self.init(centro: camara.posicion,
                  pivote: .frontal(camara: camara, distancia: D, giro: giro, inclinacion: inclinacion),
                  s: s)
    }

    /// El plano pivote escrito como `n·Y = 1`, con Y relativo a C.
    ///
    /// Si el plano es `ν·(X − Q) = 0`, con Y = X − C queda
    /// `ν·Y = ν·(Q − C)`; dividir por ese número deja 1 a la derecha.
    var n: SIMD3<Float> {
        pivote.normal / simd_dot(pivote.normal, pivote.punto - centro)
    }

    /// ℓ y m: la última fila de la matriz (lo único que no es identidad).
    var l: SIMD3<Float> { (1 + s) * n }
    var m: Float { -s }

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
