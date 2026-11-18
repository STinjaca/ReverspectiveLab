//  Lineas.swift — ReverspectiveLab
//  Dibuja los segmentos de colores del modo debug (R18) encima de lo que
//  haya en el visor. Qué segmentos son lo decide `Guias` en el núcleo; aquí
//  solo se suben a la GPU y se dibujan.

import MetalKit
import simd

// lp> vertice-linea
/// Espejo de `VerticeLinea` de Shaders.metal: dos `float4`, 32 bytes.
struct VerticeLinea {
    var posicion: SIMD4<Float>
    var color: SIMD4<Float>
}
// lp< vertice-linea

final class Lineas {
    private let device: MTLDevice
    private let pipeline: MTLRenderPipelineState
    /// Sin prueba de profundidad: las guías se ven siempre, aunque estén
    /// detrás de la pieza (se dibujan al final, encima de todo).
    private let sinProfundidad: MTLDepthStencilState
    private var buffer: MTLBuffer?
    private var cantidad = 0

    init(device: MTLDevice, library: MTLLibrary, formatoColor: MTLPixelFormat,
         formatoProfundidad: MTLPixelFormat, muestras: Int) {
        self.device = device
        assert(MemoryLayout<VerticeLinea>.stride == 32, "VerticeLinea no coincide con Shaders.metal")
        let desc = MTLRenderPipelineDescriptor()
        desc.label = "Líneas de debug"
        desc.vertexFunction = library.makeFunction(name: "vs_linea")
        desc.fragmentFunction = library.makeFunction(name: "fs_linea")
        desc.colorAttachments[0].pixelFormat = formatoColor
        // Mezcla alfa clásica: color·α + fondo·(1 − α). Así una línea
        // translúcida (los rayos, los planos) deja ver lo que hay detrás.
        let color = desc.colorAttachments[0]!
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .sourceAlpha
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        color.sourceAlphaBlendFactor = .one
        color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        desc.depthAttachmentPixelFormat = formatoProfundidad
        desc.rasterSampleCount = muestras
        self.pipeline = try! device.makeRenderPipelineState(descriptor: desc)

        let depthDesc = MTLDepthStencilDescriptor()
        depthDesc.depthCompareFunction = .always
        depthDesc.isDepthWriteEnabled = false
        self.sinProfundidad = device.makeDepthStencilState(descriptor: depthDesc)!
    }

    /// Sube los segmentos a un buffer nuevo. Se llama solo cuando cambian
    /// (s, el pivote o las capas), no en cada frame.
    func actualizar(_ segmentos: [SegmentoGuia]) {
        let vertices = segmentos.flatMap {
            [VerticeLinea(posicion: SIMD4($0.a, 1), color: $0.color),
             VerticeLinea(posicion: SIMD4($0.b, 1), color: $0.color)]
        }
        cantidad = vertices.count
        buffer = vertices.isEmpty ? nil
            : device.makeBuffer(bytes: vertices, length: vertices.count * MemoryLayout<VerticeLinea>.stride)
    }

    /// Dibuja los segmentos con la cámara del visor. Deja el depth state
    /// cambiado: llamarla al final del frame.
    func dibujar(encoder: MTLRenderCommandEncoder, vistaProyeccion: simd_float4x4) {
        guard let buffer, cantidad > 0 else { return }
        encoder.pushDebugGroup("Líneas de debug")
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(sinProfundidad)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        var vp = vistaProyeccion
        encoder.setVertexBytes(&vp, length: MemoryLayout<simd_float4x4>.stride, index: 1)
        encoder.drawPrimitives(type: .line, vertexStart: 0, vertexCount: cantidad)
        encoder.popDebugGroup()
    }
}
