//  EscenaPrueba.swift — ReverspectiveLab
//  Fábrica de la escena de prueba con distancias conocidas (para el paso 5).
//
//  Mundo: Y hacia arriba. La cámara C está en (0, 0, 5) mirando al origen.
//  IDs: 0 = fondo (nada), 1 = esfera, 2 = cubo, 3 = piso.
//
//  Valor esperado en el paso 5: el píxel del centro de la foto cae en la
//  esfera (radio 1, centro en el origen), así que su distancia a C es
//  5 - 1 = 4.0 (más o menos 0.01 porque la esfera está hecha de triángulos).

import MetalKit
import ModelIO
import simd

enum EscenaPrueba {

    static func crear(device: MTLDevice) throws -> Escena {
        let allocator = MTKMeshBufferAllocator(device: device)
        let texturas = Texturas(device: device)

        func aMetal(_ mdl: MDLMesh) throws -> MTKMesh {
            try VertexLayout.aMetal(mdl, device: device)
        }

        // Esfera de radio 1. Ojo: en la esfera, extent es el RADIO
        // (en la caja y el plano sí es el tamaño completo).
        let esfera = MDLMesh(sphereWithExtent: [1, 1, 1], segments: [48, 48],
                             inwardNormals: false, geometryType: .triangles,
                             allocator: allocator)

        // Cubo de lado 1
        let cubo = MDLMesh(boxWithExtent: [1, 1, 1], segments: [1, 1, 1],
                           inwardNormals: false, geometryType: .triangles,
                           allocator: allocator)

        // Piso de 8 × 8 en el plano XZ (normal hacia +Y)
        let piso = MDLMesh(planeWithExtent: [8, 0, 8], segments: [1, 1],
                           geometryType: .triangles, allocator: allocator)

        // Cada objeto tiene una sola superficie: la escena de v0.2 tal cual.
        let objetos = [
            ObjetoEscena(nombre: "esfera", id: 1, superficies: [
                Superficie(malla: try aMetal(esfera),
                           modelo: traslacion([0, 0, 0]),         // toca el piso en y = -1
                           material: Material(color: [1.0, 0.5, 0.0, 1.0])),
            ]),
            ObjetoEscena(nombre: "cubo", id: 2, superficies: [
                Superficie(malla: try aMetal(cubo),
                           modelo: traslacion([1.8, -0.5, -1]),   // apoyado en el piso, más atrás
                           material: Material(color: [1.0, 0.0, 1.0, 1.0])),
            ]),
            // Baldosa de 2 m en un piso de 8 m: 4 repeticiones por lado.
            ObjetoEscena(nombre: "piso", id: 3, superficies: [
                Superficie(malla: try aMetal(piso),
                           modelo: traslacion([0, -1, 0]),
                           material: Material(textura: try texturas.textura(.baldosa),
                                              uvEscala: SIMD2(repeating: 8 / Textura.baldosa.ladoMetros))),
            ]),
        ]

        // La foto es cuadrada (N×N), así que esta cámara siempre usa aspecto 1.
        let camaraC = Camara(posicion: [0, 0, 5], objetivo: [0, 0, 0], fovGrados: 45)

        return Escena(objetos: objetos, camaraC: camaraC, luz: [3, 5, 4], guias: guias())
    }

    /// Aristas para el modo debug: las del cubo que ve C (cara de adelante y
    /// cara izquierda), el ecuador y un meridiano de la esfera (la mitad que
    /// mira a C) y tres líneas del piso hacia el fondo.
    static func guias() -> GuiasEscena {
        let x0: Float = 1.3, x1: Float = 2.3, y0: Float = -1, y1: Float = 0, z0: Float = -1.5, z1: Float = -0.5
        var aristas = GuiasEscena.contorno([[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]])
        aristas += [([x0, y0, z0], [x0, y0, z1]), ([x0, y1, z0], [x0, y1, z1]), ([x0, y0, z0], [x0, y1, z0])]
        aristas += GuiasEscena.polilinea(24) { t in
            let a = Float.pi * (t - 0.5)
            return [sin(a), 0, cos(a)]
        }
        aristas += GuiasEscena.polilinea(24) { t in
            let a = Float.pi * (t - 0.5)
            return [0, sin(a), cos(a)]
        }
        for x: Float in [-2, 0, 2] {
            aristas.append(([x, -1, 2], [x, -1, -4]))
        }
        return GuiasEscena(aristas: aristas, familias: GuiasEscena.familiasEjes)
    }

    static func traslacion(_ t: SIMD3<Float>) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4<Float>(t, 1)
        return m
    }
}
