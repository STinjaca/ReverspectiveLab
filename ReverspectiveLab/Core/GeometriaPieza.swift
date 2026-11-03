//  GeometriaPieza.swift — ReverspectiveLab
//  Las posiciones 3D de la pieza invertida: cada píxel de las fotos se
//  vuelve un vértice, movido sobre su propio rayo hasta la distancia d'.

import simd

/// La forma de la pieza para una inversión dada: un vértice por píxel.
struct GeometriaPieza {
    /// `p'(i, j) = C + r(i, j)·d'(i, j)`, en el orden de los píxeles.
    let posiciones: [SIMD3<Float>]
    /// d' por píxel. 0 en los no válidos.
    let distancias: [Float]
    /// Cuántos píxeles válidos hubo que recortar (ver `invertir`).
    let recortados: Int
    /// Cuántos píxeles válidos (ID ≠ 0) hay.
    let validos: Int

    /// Recortados como porcentaje de los válidos, para mostrar en el panel.
    var porcentajeRecortados: Float {
        validos > 0 ? 100 * Float(recortados) / Float(validos) : 0
    }

    /// Invierte todas las distancias de las fotos y arma las posiciones.
    ///
    /// Como cada vértice se queda sobre el rayo de su píxel, desde C se ve
    /// exactamente en el mismo lugar de la imagen que el punto original:
    /// por eso la pieza, vista desde C, es idéntica a la escena. Lo único
    /// que cambia es qué tan lejos está.
    ///
    /// Los píxeles no válidos (fondo) quedan sobre su rayo a la distancia
    /// del pivote global. Su posición da igual porque no se dibujan, pero
    /// así no son puntos raros (ni NaN ni pegados a C).
    ///
    /// - Parameters:
    ///   - rayos: `camaraC.rayos(n:)`, calculados una vez.
    ///   - origen: la posición de C.
    ///   - adelante: la dirección de vista de C (unitaria). Con ella cada
    ///     píxel pasa de distancia radial a profundidad, `z = d·dot(r, adelante)`,
    ///     que es lo que usa el espacio 1/z.
    ///   - distancias, ids: las fotos de C, un valor por píxel.
    // lp> geometria-calcular
    static func calcular(rayos: [SIMD3<Float>], origen: SIMD3<Float>, adelante: SIMD3<Float>,
                         distancias: [Float], ids: [UInt16],
                         parametros: ParametrosInversion,
                         pivotes: PivotesPorEspacio) -> GeometriaPieza {
        // Arreglos del tamaño final desde el principio: con un millón de
        // píxeles, ir agregando de a uno (`append`) es notablemente más lento.
        var posiciones = [SIMD3<Float>](repeating: .zero, count: rayos.count)
        var nuevas = [Float](repeating: 0, count: rayos.count)
        var recortados = 0, validos = 0

        for k in rayos.indices {
            guard ids[k] != 0 else {
                posiciones[k] = origen + rayos[k] * pivotes.distancia.global
                continue
            }
            let r = invertir(d: distancias[k], coseno: simd_dot(rayos[k], adelante), id: ids[k],
                             parametros: parametros, pivotes: pivotes)
            posiciones[k] = origen + rayos[k] * r.d
            nuevas[k] = r.d
            validos += 1
            if r.recortado { recortados += 1 }
        }
        return GeometriaPieza(posiciones: posiciones, distancias: nuevas,
                              recortados: recortados, validos: validos)
    }
    // lp< geometria-calcular
}
