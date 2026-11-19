//  Construir.swift — ReverspectiveLab
//  Ayudas para armar escenas: planos, cajas y esferas de ModelIO en el
//  formato común, giros, y mallas de relieve propias (para la cara): sobre
//  una rejilla cuadrada (`relieve`) o polar (`relievePolar`, R25).
//  Las usan las escenas de v0.4; las de v0.3 tienen sus propias versiones
//  y se dejaron como estaban.

import MetalKit
import ModelIO
import simd

enum Construir {

    /// Un plano de `medida.x` × `medida.y` metros (ModelIO lo crea en XZ con
    /// la normal hacia +Y; la matriz de `cara` lo lleva a su lugar).
    static func plano(_ medida: SIMD2<Float>, device: MTLDevice) throws -> MTKMesh {
        let mdl = MDLMesh(planeWithExtent: [medida.x, 0, medida.y], segments: [1, 1],
                          geometryType: .triangles, allocator: MTKMeshBufferAllocator(device: device))
        return try VertexLayout.aMetal(mdl, device: device)
    }

    /// Una caja de `medida` metros, centrada en el origen, normales hacia
    /// afuera. La UV va de 0 a 1 en cada cara.
    static func caja(_ medida: SIMD3<Float>, device: MTLDevice) throws -> MTKMesh {
        let mdl = MDLMesh(boxWithExtent: medida, segments: [1, 1, 1], inwardNormals: false,
                          geometryType: .triangles, allocator: MTKMeshBufferAllocator(device: device))
        return try VertexLayout.aMetal(mdl, device: device)
    }

    /// Una esfera de radio `radio` (en ModelIO el extent de la esfera es el
    /// radio, no el diámetro).
    static func esfera(radio: Float, segmentos: Int = 48, device: MTLDevice) throws -> MTKMesh {
        let mdl = MDLMesh(sphereWithExtent: SIMD3(repeating: radio), segments: [UInt32(segmentos), UInt32(segmentos)],
                          inwardNormals: false, geometryType: .triangles,
                          allocator: MTKMeshBufferAllocator(device: device))
        return try VertexLayout.aMetal(mdl, device: device)
    }

    /// Giro de `angulo` radianes alrededor del eje Y.
    static func rotacionY(_ angulo: Float) -> simd_float4x4 {
        simd_float4x4(simd_quatf(angle: angulo, axis: [0, 1, 0]))
    }

    /// La matriz que lleva un plano de ModelIO a una cara: columnas
    /// (u, normal, v, centro). Ver `EscenaPasillo.cara`.
    static func cara(u: SIMD3<Float>, normal: SIMD3<Float>, v: SIMD3<Float>,
                     centro: SIMD3<Float>) -> simd_float4x4 {
        EscenaPasillo.cara(u: u, normal: normal, v: v, centro: centro)
    }

    // lp> malla-relieve
    /// Una malla de relieve: una rejilla de `nu`×`nv` celdas sobre (a, b) en
    /// [0, 1]², con cada vértice en `punto(a, b)`. Las celdas con el centro
    /// fuera de `dentro` se omiten (así la cara sale con contorno de óvalo).
    ///
    /// ModelIO no tiene "superficie dada por una función", así que los
    /// vértices se escriben a mano en el formato de `VerticeEscena` y se
    /// arma un `MDLMesh` con ellos. Detalles:
    /// - **Normal** por diferencias finitas, `∂P/∂a × ∂P/∂b`, volteada para
    ///   que mire hacia +Z (hacia C, que está delante del relieve).
    /// - **UV** = (a, 1 − b): la fila 0 de la textura queda arriba (b = 1).
    static func relieve(nu: Int, nv: Int, device: MTLDevice,
                        punto: (Float, Float) -> SIMD3<Float>,
                        dentro: (Float, Float) -> Bool) throws -> MTKMesh {
        var vertices: [VerticeEscena] = []
        vertices.reserveCapacity((nu + 1) * (nv + 1))
        let e: Float = 1e-3
        for j in 0...nv {
            for i in 0...nu {
                let a = Float(i) / Float(nu), b = Float(j) / Float(nv)
                let p = punto(a, b)
                var n = simd_normalize(simd_cross(punto(a + e, b) - punto(a - e, b),
                                                  punto(a, b + e) - punto(a, b - e)))
                if n.z < 0 { n = -n }
                vertices.append(VerticeEscena(posicion: (p.x, p.y, p.z), normal: (n.x, n.y, n.z), uv: (a, 1 - b)))
            }
        }
        var indices: [UInt32] = []
        let fila = UInt32(nu + 1)
        for j in 0..<nv {
            for i in 0..<nu where dentro((Float(i) + 0.5) / Float(nu), (Float(j) + 0.5) / Float(nv)) {
                let k = UInt32(j) * fila + UInt32(i)
                indices += [k, k + 1, k + fila + 1, k, k + fila + 1, k + fila]
            }
        }

        return try mallaPropia(vertices: vertices, indices: indices, device: device)
    }
    // lp< malla-relieve

    // lp> malla-relieve-polar
    /// Un relieve sobre el disco unidad, armado en coordenadas polares
    /// (R25.2): `anillos` anillos de radio r = k/anillos y `sectores`
    /// ángulos θ = 2π·s/sectores. Cada vértice va en `punto(x, y)` con
    /// (x, y) = r·(cos θ, sin θ).
    ///
    /// **Por qué polar.** `relieve` arma una rejilla cuadrada y quita las
    /// celdas que caen fuera del óvalo: el contorno queda hecho de bordes de
    /// celdas, una escalera. Aquí el último anillo está justo en r = 1, así
    /// que el contorno es el óvalo mismo (un polígono de `sectores` lados).
    ///
    /// **El centro.** En r = 0 todos los ángulos dan el mismo punto. Si se
    /// repitiera un vértice por ángulo, los triángulos del primer anillo
    /// tendrían dos vértices iguales (área 0) y la normal promediada en la
    /// punta saldría NaN. Por eso hay **un solo** vértice en el centro y el
    /// primer anillo se cierra con un abanico de triángulos alrededor de él.
    /// Ese vértice queda exactamente en (0, 0): en la cara, sobre el eje de
    /// C (lo usa la autoprueba de distancia del centro).
    ///
    /// - **Normal** por diferencias finitas en x e y, `∂P/∂x × ∂P/∂y`, hacia
    ///   +Z. No en r y θ: en el centro ∂P/∂θ = 0 y el producto daría 0.
    /// - **UV** = ((x + 1)/2, (1 − y)/2): la misma de `relieve` con
    ///   a = (x + 1)/2 y b = (y + 1)/2 (fila 0 de la textura arriba). La
    ///   textura no depende del ángulo, así que no hace falta una costura en
    ///   θ = 2π: el último sector se cierra con el primero.
    /// - **Sentido** de los triángulos: antihorario visto desde +Z, como en
    ///   `relieve`.
    static func relievePolar(anillos: Int, sectores: Int, device: MTLDevice,
                             punto: (Float, Float) -> SIMD3<Float>) throws -> MTKMesh {
        let e: Float = 1e-3
        func vertice(_ x: Float, _ y: Float) -> VerticeEscena {
            let p = punto(x, y)
            var n = simd_normalize(simd_cross(punto(x + e, y) - punto(x - e, y),
                                              punto(x, y + e) - punto(x, y - e)))
            if n.z < 0 { n = -n }
            return VerticeEscena(posicion: (p.x, p.y, p.z), normal: (n.x, n.y, n.z),
                                 uv: ((x + 1) / 2, (1 - y) / 2))
        }

        // Vértice 0: el centro. Después, anillo por anillo, de adentro afuera.
        var vertices: [VerticeEscena] = [vertice(0, 0)]
        vertices.reserveCapacity(1 + anillos * sectores)
        for k in 1...anillos {
            let r = Float(k) / Float(anillos)
            for s in 0..<sectores {
                let theta = 2 * Float.pi * Float(s) / Float(sectores)
                vertices.append(vertice(r * cos(theta), r * sin(theta)))
            }
        }
        /// Índice del vértice del anillo k (1…anillos) y el sector s; el
        /// sector `sectores` es el 0 otra vez (el anillo se cierra).
        func indice(_ k: Int, _ s: Int) -> UInt32 {
            UInt32(1 + (k - 1) * sectores + s % sectores)
        }

        var indices: [UInt32] = []
        indices.reserveCapacity(3 * sectores * (2 * anillos - 1))
        for s in 0..<sectores {
            indices += [0, indice(1, s), indice(1, s + 1)]          // abanico del centro
        }
        for k in 1..<anillos {
            for s in 0..<sectores {
                // a, b en el anillo k; c, d en el k + 1 (b y c un sector más allá).
                let a = indice(k, s), b = indice(k, s + 1)
                let c = indice(k + 1, s + 1), d = indice(k + 1, s)
                indices += [a, d, c, a, c, b]
            }
        }
        return try mallaPropia(vertices: vertices, indices: indices, device: device)
    }
    // lp< malla-relieve-polar

    /// Arma un `MTKMesh` con vértices ya escritos en el formato de
    /// `VerticeEscena` y una lista de triángulos. Lo comparten `relieve` y
    /// `relievePolar`: ModelIO necesita los dos buffers y la descripción
    /// del formato (`VertexLayout.modelIO`) para convertirlo como cualquier
    /// otra malla.
    private static func mallaPropia(vertices: [VerticeEscena], indices: [UInt32],
                                    device: MTLDevice) throws -> MTKMesh {
        let allocator = MTKMeshBufferAllocator(device: device)
        let datosVertices = vertices.withUnsafeBytes { Data($0) }
        let datosIndices = indices.withUnsafeBytes { Data($0) }
        let submalla = MDLSubmesh(indexBuffer: allocator.newBuffer(with: datosIndices, type: .index),
                                  indexCount: indices.count, indexType: .uInt32,
                                  geometryType: .triangles, material: nil)
        let mdl = MDLMesh(vertexBuffer: allocator.newBuffer(with: datosVertices, type: .vertex),
                          vertexCount: vertices.count, descriptor: VertexLayout.modelIO,
                          submeshes: [submalla])
        return try VertexLayout.aMetal(mdl, device: device)
    }
}
