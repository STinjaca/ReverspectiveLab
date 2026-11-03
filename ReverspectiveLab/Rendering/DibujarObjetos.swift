//  DibujarObjetos.swift — ReverspectiveLab
//  El loop que dibuja los objetos de la escena. Lo usan el visor
//  (`Renderer`) y las fotos de C (`PasadaFotos`): antes cada uno tenía su
//  copia, y las dos tenían que cambiar igual cada vez que se agregaba algo
//  por objeto.

import MetalKit
import simd

extension Escena {

    // lp> dibujar-objetos
    /// Dibuja todos los objetos de la escena en `encoder`, cada uno con sus
    /// uniforms.
    ///
    /// No elige pipeline ni depth state: eso lo decide quien llama, porque
    /// el visor y las fotos usan fragment shaders distintos (`fs_main` y
    /// `fs_fotos`). Sí sube todo lo que depende del objeto.
    ///
    /// - Parameter viewProjection: proyección × vista de la cámara que mira
    ///   (la del visor o C).
    func dibujarObjetos(encoder: MTLRenderCommandEncoder, viewProjection: simd_float4x4) {
        for obj in objetos {
            var uniforms = Uniforms(modelMatrix: obj.modelo,
                                    mvpMatrix: viewProjection * obj.modelo,
                                    baseColor: obj.color,
                                    shininess: 32,
                                    objetoID: UInt32(obj.id))
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)

            let vb = obj.malla.vertexBuffers[0]
            encoder.setVertexBuffer(vb.buffer, offset: vb.offset, index: 0)

            for submesh in obj.malla.submeshes {
                encoder.drawIndexedPrimitives(type: submesh.primitiveType,
                                              indexCount: submesh.indexCount,
                                              indexType: submesh.indexType,
                                              indexBuffer: submesh.indexBuffer.buffer,
                                              indexBufferOffset: submesh.indexBuffer.offset)
            }
        }
    }
    // lp< dibujar-objetos
}
