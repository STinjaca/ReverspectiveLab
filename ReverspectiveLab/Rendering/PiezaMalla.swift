//  PiezaMalla.swift — ReverspectiveLab
//  La pieza como malla (v0.4): en vez de pegar la foto sobre una rejilla
//  (T0 → T1), se transforma la malla original de la escena con la
//  homografía G0 → G1 en el vertex shader. Conserva las texturas con sus
//  mipmaps y no depende de la resolución de la foto.
//
//  Solo usa las fotos para una cosa: la de distancia dice qué ve C, y lo que
//  C no ve se descarta (ver `fs_malla`). Desde R25 la respuesta es una
//  fracción que va a la cobertura del MSAA: los bordes salen suaves.

import MetalKit
import simd

// lp> malla-uniforms-swift
/// Espejo de `MallaUniforms` de Shaders.metal (buffer 3). Medido con
/// `MemoryLayout`: tres matrices (192 bytes), `centroC` en el 192, los
/// cuatro campos de 4 bytes en el 208 y stride 224. El shader tiene un
/// `static_assert` con el mismo 224.
struct MallaUniforms {
    var homografia: simd_float4x4
    var vistaProyeccion: simd_float4x4
    var vistaProyeccionC: simd_float4x4
    /// xyz = C. `SIMD4` y no `SIMD3` para que el lado Metal sea un `float4`
    /// sin sorpresas de alineación.
    var centroC: SIMD4<Float>
    /// `UInt32` y no `Bool`: 4 bytes en los dos lados (como `PiezaUniforms`).
    var correccionQ: UInt32
    var visibilidad: UInt32
    var margen: Float
    var relleno: Float = 0
}
// lp< malla-uniforms-swift

/// Interruptores de la vista malla, que vienen del panel.
struct OpcionesMalla: Equatable {
    /// Entregar la posición homogénea H·X sin dividir por q (lo correcto:
    /// la GPU interpola lineal en G0). Apagarlo divide en el vertex shader y
    /// muestra la textura torcida dentro de cada triángulo.
    var correccionQ = true
    /// Descartar lo que C no ve. Apagarlo muestra qué pasa si se transforma
    /// también la geometría escondida.
    var soloLoQueVeC = true
}

enum PiezaMalla {

    /// Tolerancia al comparar con la foto de distancia: 2 %. La foto guarda
    /// la distancia del centro de cada píxel; un punto del mismo píxel puede
    /// estar un poco más lejos en una superficie vista de lado (en el piso
    /// del pasillo, a 5 m, un píxel cubre ~0.3 %). Lo escondido de verdad
    /// está mucho más atrás.
    static let margenVisibilidad: Float = 0.02

    // lp> malla-pipeline
    /// Pipeline de la malla: `vs_malla` + `fs_malla`, con el mismo formato
    /// de vértices de la escena (son las mismas mallas).
    ///
    /// **Alpha-to-coverage (R25.1).** `fs_malla` devuelve en el alfa qué
    /// fracción del punto ve C. Con `isAlphaToCoverageEnabled` la GPU no
    /// mezcla ese alfa: lo convierte en cuántas de las muestras del MSAA
    /// (4 en el visor) pinta el fragmento. Así el borde de visibilidad sale
    /// suavizado como cualquier borde de triángulo, sin ordenar los objetos
    /// y con el z-buffer por muestra. Con una sola muestra (la autoprueba)
    /// queda en "se pinta si alfa ≥ ½".
    ///
    /// `isAlphaToOneEnabled`: las muestras que sí se pintan guardan alfa 1.
    /// Si no, el alfa < 1 llegaría a la imagen final y la ventana se
    /// trasluciría en el borde.
    static func crearPipeline(device: MTLDevice, library: MTLLibrary, formatoColor: MTLPixelFormat,
                              formatoProfundidad: MTLPixelFormat, muestras: Int) -> MTLRenderPipelineState {
        let desc = MTLRenderPipelineDescriptor()
        desc.label = "Pieza (malla)"
        desc.vertexFunction = library.makeFunction(name: "vs_malla")
        desc.fragmentFunction = library.makeFunction(name: "fs_malla")
        desc.vertexDescriptor = VertexLayout.metal
        desc.colorAttachments[0].pixelFormat = formatoColor
        desc.depthAttachmentPixelFormat = formatoProfundidad
        desc.rasterSampleCount = muestras
        desc.isAlphaToCoverageEnabled = true
        desc.isAlphaToOneEnabled = true
        return try! device.makeRenderPipelineState(descriptor: desc)
    }
    // lp< malla-pipeline

    // lp> malla-dibujar
    /// Dibuja la escena transformada, vista con `vistaProyeccion` (la cámara
    /// del visor, o C en la autoprueba). Cada objeto con su homografía
    /// (`homografiaDe`): con la estrategia global es la misma para todos; con
    /// la por objeto o la híbrida, cada uno tiene la suya (R26).
    ///
    /// Reusa `dibujarObjetos`: sube por objeto los mismos uniforms, textura
    /// y malla que la escena. Lo único nuevo va en el buffer 3 (subido antes
    /// de cada objeto, con su homografía) y en la textura 1 (la foto de
    /// distancia).
    static func dibujar(encoder: MTLRenderCommandEncoder, pipeline: MTLRenderPipelineState,
                        escena: Escena, homografiaDe: (ObjetoEscena) -> Homografia,
                        vistaProyeccion: simd_float4x4, fotos: FotosC, opciones: OpcionesMalla) {
        encoder.pushDebugGroup("Pieza (malla)")
        encoder.setRenderPipelineState(pipeline)
        // H puede voltear el sentido de los triángulos vistos desde el visor.
        encoder.setCullMode(.none)

        // La cámara en C, no en el visor: la luz (y el brillo especular)
        // queda pintada como en la foto.
        let camaraC = escena.camaraC
        var scene = SceneUniforms(lightPosition: escena.luz, cameraPosition: camaraC.posicion)
        encoder.setFragmentBytes(&scene, length: MemoryLayout<SceneUniforms>.stride, index: 2)

        var u = MallaUniforms(homografia: matrix_identity_float4x4,
                              vistaProyeccion: vistaProyeccion,
                              vistaProyeccionC: camaraC.matrizProyeccion(aspect: 1) * camaraC.matrizVista(),
                              centroC: SIMD4<Float>(camaraC.posicion, 1),
                              correccionQ: opciones.correccionQ ? 1 : 0,
                              visibilidad: opciones.soloLoQueVeC ? 1 : 0,
                              margen: margenVisibilidad)
        encoder.setFragmentTexture(fotos.distancia, index: 1)

        escena.dibujarObjetos(encoder: encoder, viewProjection: vistaProyeccion) { objeto in
            u.homografia = homografiaDe(objeto).matriz
            encoder.setVertexBytes(&u, length: MemoryLayout<MallaUniforms>.stride, index: 3)
            encoder.setFragmentBytes(&u, length: MemoryLayout<MallaUniforms>.stride, index: 3)
        }
        encoder.popDebugGroup()
    }
    // lp< malla-dibujar
}
