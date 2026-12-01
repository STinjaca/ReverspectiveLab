//  DibujarObjetos.swift — ReverspectiveLab
//  El loop que dibuja los objetos de la escena. Lo usan el visor
//  (`Renderer`) y las fotos de C (`PasadaFotos`): antes cada uno tenía su
//  copia, y las dos tenían que cambiar igual cada vez que se agregaba algo
//  por objeto.

import MetalKit
import simd

extension Escena {

    // lp> dibujar-objetos
    /// Dibuja todas las superficies de todos los objetos en `encoder`, cada
    /// una con sus uniforms: matriz y material de la superficie, ID del
    /// objeto. Así varias superficies de un objeto escriben el mismo ID en
    /// la foto, aunque se vean distintas.
    ///
    /// No elige pipeline ni depth state: eso lo decide quien llama, porque
    /// el visor y las fotos usan fragment shaders distintos (`fs_main` y
    /// `fs_fotos`). Sí sube todo lo que depende del objeto: uniforms,
    /// textura y malla. Los dos fragment shaders leen la textura en el mismo
    /// índice (0), así que el mismo enlace sirve para los dos.
    ///
    /// - Parameters:
    ///   - viewProjection: proyección × vista de la cámara que mira (la del
    ///     visor o C).
    ///   - soloObjeto: si no es `nil`, dibuja solo el objeto con ese ID. Las
    ///     capas por objeto (R32) toman así una foto de cada objeto solo.
    ///   - antesDeCadaObjeto: se llama antes de dibujar las superficies de
    ///     cada objeto, para subir lo que depende del objeto y no de la
    ///     superficie. La malla (R26) sube ahí la homografía del objeto.
    func dibujarObjetos(encoder: MTLRenderCommandEncoder, viewProjection: simd_float4x4,
                        soloObjeto: UInt16? = nil,
                        antesDeCadaObjeto: (ObjetoEscena) -> Void = { _ in }) {
        // No opcional a propósito: un closure opcional siempre es "escaping"
        // en Swift, y este se llama solo durante el bucle.
        for obj in objetos where soloObjeto == nil || obj.id == soloObjeto {
            antesDeCadaObjeto(obj)
            for superficie in obj.superficies {
                // El ID es del objeto; el resto, de la superficie y su material.
                let material = superficie.material
                var uniforms = Uniforms(modelMatrix: superficie.modelo,
                                        mvpMatrix: viewProjection * superficie.modelo,
                                        baseColor: material.color,
                                        shininess: 32,
                                        objetoID: UInt32(obj.id),
                                        uvEscala: material.uvEscala,
                                        usaTextura: material.textura != nil ? 1 : 0)
                encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
                // Sin textura se deja el índice 0 vacío: con `usaTextura = 0` el
                // shader no la lee.
                encoder.setFragmentTexture(material.textura, index: 0)

                let vb = superficie.malla.vertexBuffers[0]
                encoder.setVertexBuffer(vb.buffer, offset: vb.offset, index: 0)

                for submesh in superficie.malla.submeshes {
                    encoder.drawIndexedPrimitives(type: submesh.primitiveType,
                                                  indexCount: submesh.indexCount,
                                                  indexType: submesh.indexType,
                                                  indexBuffer: submesh.indexBuffer.buffer,
                                                  indexBufferOffset: submesh.indexBuffer.offset)
                }
            }
        }
    }
    // lp< dibujar-objetos
}
