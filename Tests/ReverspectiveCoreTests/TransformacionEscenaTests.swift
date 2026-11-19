//  TransformacionEscenaTests.swift — pruebas de G0 → G1 por objeto (R26).

import Testing
import simd
@testable import ReverspectiveCore

/// Una foto de ID de 4×4 con la mitad izquierda del objeto 1 y la derecha
/// del 2, tomada por `camaraPasillo` (en el origen, mirando a −Z).
func transformacionDosMitades() -> TransformacionEscena {
    let ids: [UInt16] = (0..<16).map { k in k % 4 < 2 ? 1 : 2 }
    let pivotes = Pivotes(global: 4, porObjeto: [1: 3, 2: 5])
    func h(_ id: UInt16) -> Homografia {
        Homografia.deObjeto(id, camara: camaraPasillo, pivotesZ: pivotes, sOrden: -1, sRelieve: 1)
    }
    return TransformacionEscena(global: Homografia(camara: camaraPasillo, distancia: 4, s: 1),
                                porID: [1: h(1), 2: h(2)], ids: ids, lado: 4,
                                vistaProyeccionC: camaraPasillo.matrizProyeccion(aspect: 1) * camaraPasillo.matrizVista())
}

/// Un punto a la izquierda del eje es del objeto 1; a la derecha, del 2;
/// detrás de C, de ninguno.
@Test func elIDSaleDeLaFoto() {
    let t = transformacionDosMitades()
    #expect(t.idDe([-0.5, 0, -4]) == 1)
    #expect(t.idDe([0.5, 0, -4]) == 2)
    #expect(t.idDe([0, 0, 4]) == 0)
}

/// Cada punto se transforma con la homografía de su objeto: un punto en el
/// pivote de su objeto (z = 3 en el 1, z = 5 en el 2) no se mueve.
@Test func cadaPuntoUsaLaDeSuObjeto() throws {
    let t = transformacionDosMitades()
    let a = SIMD3<Float>(-0.5, 0, -3), b = SIMD3<Float>(0.5, 0, -5)
    #expect(simd_distance(try #require(t.aplicar(a)), a) < 1e-4)
    #expect(simd_distance(try #require(t.aplicar(b)), b) < 1e-4)
}
