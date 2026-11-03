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
    /// `fs_fotos`). Sí sube todo lo que depende del objeto: uniforms,
    /// textura y malla. Los dos fragment shaders leen la textura en el mismo
    /// índice (0), así que el mismo enlace sirve para los dos.
    ///
    /// - Parameter viewProjection: proyección × vista de la cámara que mira
    ///   (la del visor o C).
    func dibujarObjetos(encoder: MTLRenderCommandEncoder, viewProjection: simd_float4x4) {
        for obj in objetos {
            var uniforms = Uniforms(modelMatrix: obj.modelo,
                                    mvpMatrix: viewProjection * obj.modelo,
                                    baseColor: obj.color,
                                    shininess: 32,
                                    objetoID: UInt32(obj.id),
                                    uvEscala: obj.uvEscala,
                                    usaTextura: obj.textura != nil ? 1 : 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            // Sin textura se deja el índice 0 vacío: con `usaTextura = 0` el
            // shader no la lee.
            encoder.setFragmentTexture(obj.textura, index: 0)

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
