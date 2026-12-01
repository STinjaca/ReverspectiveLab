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
/// campos de 4 bytes desde el 208 y stride 240. El shader tiene un
/// `static_assert` con el mismo 240.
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
    /// El rango de distancias a C de todo lo que se dibuja, para la
    /// profundidad de la oclusión original (R30).
    var dMin: Float
    var dMax: Float
    var relleno: (Float, Float, Float) = (0, 0, 0)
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
    /// Qué profundidad usa el z-buffer (R30).
    var oclusion: Oclusion = .fisica
    /// Pintar de magenta lo que el visor ve y C no vio (R31).
    var verHuecos = false
    /// Comparar cada objeto con su propia foto de distancia (R32). Solo
    /// tiene sentido con la oclusión original; el estado lo apaga con la
    /// física.
    var capasPorObjeto = false
}

/// Lo que dice qué ve C, para el filtro de visibilidad: la foto de
/// distancia y el rango de distancias de todo lo que se dibuja.
struct VisibilidadC {
    let distancia: MTLTexture
    let rango: ClosedRange<Float>
    /// Con capas por objeto (R32), la foto de cada objeto solo, por ID: cada
    /// objeto se compara con la suya en vez de con la combinada.
    var capas: [UInt16: MTLTexture] = [:]
}

/// La pieza como malla: los pipelines y cómo dibujarla. Una por destino
/// (el visor con MSAA 4×, la autoprueba con 1 muestra), porque los
/// pipelines llevan el número de muestras.
final class PiezaMalla {

    /// Tolerancia al comparar con la foto de distancia: 2 %. La foto guarda
    /// la distancia del centro de cada píxel; un punto del mismo píxel puede
    /// estar un poco más lejos en una superficie vista de lado (en el piso
    /// del pasillo, a 5 m, un píxel cubre ~0.3 %). Lo escondido de verdad
    /// está mucho más atrás.
    static let margenVisibilidad: Float = 0.02

    /// Un pipeline por oclusión: la original escribe la profundidad desde el
    /// fragment shader y la física no (así no pierde el early-z).
    private let pipelines: [Oclusion: MTLRenderPipelineState]
    /// "Ver huecos" (R31): la geometría en magenta, debajo de la pieza.
    private let pipelineHueco: MTLRenderPipelineState
    /// La profundidad de siempre (`.less`, escribe) y la de la pasada de
    /// huecos: no prueba ni escribe, para que la pieza pinte encima de todo
    /// el magenta.
    private let profundidadNormal: MTLDepthStencilState
    private let profundidadHueco: MTLDepthStencilState

    init(device: MTLDevice, library: MTLLibrary, formatoColor: MTLPixelFormat,
         formatoProfundidad: MTLPixelFormat, muestras: Int) {
        let hueco = MTLRenderPipelineDescriptor()
        hueco.label = "Pieza (huecos)"
        hueco.vertexFunction = library.makeFunction(name: "vs_malla")
        hueco.fragmentFunction = library.makeFunction(name: "fs_hueco")
        hueco.vertexDescriptor = VertexLayout.metal
        hueco.colorAttachments[0].pixelFormat = formatoColor
        hueco.depthAttachmentPixelFormat = formatoProfundidad
        hueco.rasterSampleCount = muestras
        pipelineHueco = try! device.makeRenderPipelineState(descriptor: hueco)

        let normal = MTLDepthStencilDescriptor()
        normal.depthCompareFunction = .less
        normal.isDepthWriteEnabled = true
        profundidadNormal = device.makeDepthStencilState(descriptor: normal)!
        let sinProfundidad = MTLDepthStencilDescriptor()
        sinProfundidad.depthCompareFunction = .always
        sinProfundidad.isDepthWriteEnabled = false
        profundidadHueco = device.makeDepthStencilState(descriptor: sinProfundidad)!

        assert(MemoryLayout<MallaUniforms>.stride == 240, "MallaUniforms no coincide con Shaders.metal")
        let fragmentos: [Oclusion: String] = [.fisica: "fs_malla", .original: "fs_malla_original"]
        pipelines = fragmentos.mapValues { fragmento in
            Self.crearPipeline(device: device, library: library, fragmento: fragmento, formatoColor: formatoColor,
                               formatoProfundidad: formatoProfundidad, muestras: muestras)
        }
    }

    // lp> malla-pipeline
    /// Pipeline de la malla: `vs_malla` + el fragment shader de la
    /// oclusión, con el mismo formato de vértices de la escena (son las
    /// mismas mallas).
    ///
    /// **Alpha-to-coverage (R25.1).** El fragment shader devuelve en el alfa
    /// qué fracción del punto ve C. Con `isAlphaToCoverageEnabled` la GPU no
    /// mezcla ese alfa: lo convierte en cuántas de las muestras del MSAA
    /// (4 en el visor) pinta el fragmento. Así el borde de visibilidad sale
    /// suavizado como cualquier borde de triángulo, sin ordenar los objetos
    /// y con el z-buffer por muestra. Con una sola muestra (la autoprueba)
    /// queda en "se pinta si alfa ≥ ½".
    ///
    /// `isAlphaToOneEnabled`: las muestras que sí se pintan guardan alfa 1.
    /// Si no, el alfa < 1 llegaría a la imagen final y la ventana se
    /// trasluciría en el borde.
    private static func crearPipeline(device: MTLDevice, library: MTLLibrary, fragmento: String,
                                      formatoColor: MTLPixelFormat, formatoProfundidad: MTLPixelFormat,
                                      muestras: Int) -> MTLRenderPipelineState {
        let desc = MTLRenderPipelineDescriptor()
        desc.label = "Pieza (malla, \(fragmento))"
        desc.vertexFunction = library.makeFunction(name: "vs_malla")
        desc.fragmentFunction = library.makeFunction(name: fragmento)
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
    ///
    /// Las dos oclusiones usan el mismo depth state (`.less` con
    /// escritura); solo cambia qué profundidad llega. Con "Ver huecos" se
    /// dibuja todo dos veces: primero el magenta, después la pieza encima.
    func dibujar(encoder: MTLRenderCommandEncoder, escena: Escena, homografiaDe: (ObjetoEscena) -> Homografia,
                 vistaProyeccion: simd_float4x4, visibilidad: VisibilidadC, opciones: OpcionesMalla) {
        encoder.pushDebugGroup("Pieza (malla)")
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
                              margen: Self.margenVisibilidad,
                              dMin: visibilidad.rango.lowerBound, dMax: visibilidad.rango.upperBound)

        let subirHomografia = { (objeto: ObjetoEscena) in
            encoder.setFragmentTexture(visibilidad.capas[objeto.id] ?? visibilidad.distancia, index: 1)
            u.homografia = homografiaDe(objeto).matriz
            encoder.setVertexBytes(&u, length: MemoryLayout<MallaUniforms>.stride, index: 3)
            encoder.setFragmentBytes(&u, length: MemoryLayout<MallaUniforms>.stride, index: 3)
        }
        if opciones.verHuecos {
            encoder.setRenderPipelineState(pipelineHueco)
            encoder.setDepthStencilState(profundidadHueco)
            escena.dibujarObjetos(encoder: encoder, viewProjection: vistaProyeccion, antesDeCadaObjeto: subirHomografia)
        }
        encoder.setRenderPipelineState(pipelines[opciones.oclusion]!)
        encoder.setDepthStencilState(profundidadNormal)
        escena.dibujarObjetos(encoder: encoder, viewProjection: vistaProyeccion, antesDeCadaObjeto: subirHomografia)
        encoder.popDebugGroup()
    }
    // lp< malla-dibujar
}
