//  Construir.swift — ReverspectiveLab
//  Ayudas para armar escenas: planos, cajas y esferas de ModelIO en el
//  formato común, giros, y una malla de relieve propia (para la cara).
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
    // lp< malla-relieve
}
