//  TransformacionEscena.swift — ReverspectiveLab
//  G0 → G1 para la escena entera (R26): una homografía por objeto y la forma
//  de saber de qué objeto es un punto.
//
//  Con la estrategia global todos los objetos comparten la misma
//  homografía. Con la por objeto o la híbrida cada uno tiene la suya
//  (`Homografia.deObjeto`), y entonces el medidor y las guías necesitan
//  saber, para cada punto de G0, con cuál transformarlo. La respuesta está
//  en la foto de ID de C: se proyecta el punto y se lee el ID del píxel.
//
//  Es un valor (struct) sin referencias a Metal: se puede copiar a la cola
//  del medidor sin carreras.

import simd

// lp> transformacion-escena
struct TransformacionEscena {
    /// La de la estrategia global: la de los objetos sin homografía propia y
    /// la de los planos de las guías.
    let global: Homografia
    /// La de cada objeto, por ID.
    let porID: [UInt16: Homografia]
    /// La foto de ID de C (fila 0 arriba), su lado y la cámara que la tomó,
    /// para saber de qué objeto es un punto.
    let ids: [UInt16]
    let lado: Int
    let vistaProyeccionC: simd_float4x4

    /// La homografía del objeto `id` (la global si no tiene propia).
    func homografia(de id: UInt16) -> Homografia { porID[id] ?? global }

    /// El ID del objeto que C ve en la dirección de `p`: se proyecta `p` con
    /// la cámara C y se lee la foto de ID en ese píxel. 0 si cae fuera de la
    /// foto o en el fondo. Es el mismo paso de NDC a píxel que hace
    /// `fs_malla` con la foto de distancia.
    func idDe(_ p: SIMD3<Float>) -> UInt16 {
        let clip = vistaProyeccionC * SIMD4<Float>(p, 1)
        guard clip.w > 0 else { return 0 }
        let ndc = SIMD2<Float>(clip.x, clip.y) / clip.w
        guard abs(ndc.x) <= 1, abs(ndc.y) <= 1 else { return 0 }
        let i = min(Int((ndc.x + 1) / 2 * Float(lado)), lado - 1)
        let j = min(Int((1 - ndc.y) / 2 * Float(lado)), lado - 1)
        return ids[j * lado + i]
    }

    /// La homografía con que se transforma el punto `p` de G0.
    func homografia(en p: SIMD3<Float>) -> Homografia { homografia(de: idDe(p)) }

    /// El punto de G1 de `p`, o `nil` si no tiene imagen (q ≤ 0).
    func aplicar(_ p: SIMD3<Float>) -> SIMD3<Float>? {
        let h = homografia(en: p)
        return h.q(p) > 1e-3 ? h.aplicar(p) : nil
    }
}
// lp< transformacion-escena
