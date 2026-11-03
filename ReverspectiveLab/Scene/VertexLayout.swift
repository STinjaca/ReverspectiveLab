//  VertexLayout.swift — ReverspectiveLab
//  Formato de los vértices, en un solo lugar: lo usan las mallas de la
//  escena (ModelIO) y el pipeline (Metal).
//
//  En el shader: [[attribute(0)]] = posición, [[attribute(1)]] = normal,
//  [[attribute(2)]] = UV.

import MetalKit
import ModelIO

// lp> vertice-escena
/// Un vértice de la escena tal como queda en el buffer: tres floats de
/// posición, tres de normal y dos de UV, pegados.
///
/// No se usa para escribir vértices (eso lo hace ModelIO); existe para
/// **medir** offsets y stride con `MemoryLayout` en vez de escribirlos a
/// mano. Las tuplas de `Float` no tienen relleno; un `SIMD3<Float>` sí
/// (mide 16 bytes), y el formato `.float3` de Metal lee solo 12.
struct VerticeEscena {
    var posicion: (Float, Float, Float)
    var normal: (Float, Float, Float)
    var uv: (Float, Float)
}
// lp< vertice-escena

enum VertexLayout {

    // lp> vertex-layout
    /// Posición (float3) + normal (float3) + UV (float2), intercaladas en el
    /// buffer 0. Offsets y stride salen de `VerticeEscena`: 0, 12, 24 y 32.
    ///
    /// La UV dice qué punto de la textura cae en cada vértice. ModelIO ya
    /// la genera en planos, cajas y esferas (de 0 a 1 en cada cara); este
    /// descriptor solo le pide que la deje en el atributo 2.
    static let modelIO: MDLVertexDescriptor = {
        let d = MDLVertexDescriptor()
        d.attributes[0] = MDLVertexAttribute(name: MDLVertexAttributePosition, format: .float3,
                                             offset: MemoryLayout<VerticeEscena>.offset(of: \.posicion)!,
                                             bufferIndex: 0)
        d.attributes[1] = MDLVertexAttribute(name: MDLVertexAttributeNormal, format: .float3,
                                             offset: MemoryLayout<VerticeEscena>.offset(of: \.normal)!,
                                             bufferIndex: 0)
        d.attributes[2] = MDLVertexAttribute(name: MDLVertexAttributeTextureCoordinate, format: .float2,
                                             offset: MemoryLayout<VerticeEscena>.offset(of: \.uv)!,
                                             bufferIndex: 0)
        d.layouts[0] = MDLVertexBufferLayout(stride: MemoryLayout<VerticeEscena>.stride)
        return d
    }()
    // lp< vertex-layout

    /// El mismo formato traducido a Metal, para `MTLRenderPipelineDescriptor`.
    static let metal: MTLVertexDescriptor = MTKMetalVertexDescriptorFromModelIO(modelIO)!

    // lp> a-metal
    /// Pasa una malla de ModelIO al formato común y la sube a la GPU.
    ///
    /// Asignar `vertexDescriptor` hace que ModelIO **reordene** los datos de
    /// la malla a este formato (no solo los reinterpreta). En DEBUG se
    /// comprueba que el buffer resultante mide lo que dice `VerticeEscena`:
    /// si algún día cambia el formato y no coincide, falla aquí y no como
    /// una textura corrida en pantalla.
    static func aMetal(_ mdl: MDLMesh, device: MTLDevice) throws -> MTKMesh {
        mdl.vertexDescriptor = modelIO
        let malla = try MTKMesh(mesh: mdl, device: device)
        #if DEBUG
        let esperado = mdl.vertexCount * MemoryLayout<VerticeEscena>.stride
        assert(malla.vertexBuffers[0].length == esperado,
               "El buffer de vértices mide \(malla.vertexBuffers[0].length), se esperaban \(esperado)")
        #endif
        return malla
    }
    // lp< a-metal
}
