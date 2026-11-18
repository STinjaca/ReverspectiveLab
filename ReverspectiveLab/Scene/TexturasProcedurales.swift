//  TexturasProcedurales.swift — ReverspectiveLab
//  Texturas pintadas en código para las escenas de v0.4 (cubo, calle,
//  esfera, cara). No hay archivos que descargar ni créditos que dar: cada
//  textura es una función "píxel → color".
//
//  Se cargan como las de Poly Haven: `rgba8Unorm` (sin sRGB, ver
//  `Texturas.swift`) y con mipmaps generados por la GPU.

import Metal
import simd

// lp> textura-procedural
/// Una textura procedural. Agregar una es un caso más con su función de
/// pintado (`color(u:v:)`), sin tocar el cargador.
enum TexturaProcedural: CaseIterable {
    /// Cuadros de 4×4 en azul, crema y naranja con bordes: líneas fuertes
    /// para la perspectiva de las caras del cubo.
    case tablero
    /// Ajedrez de dos colores, con juntas oscuras: el piso de las escenas.
    case ajedrez
    /// Asfalto con una línea discontinua en el centro (u = 0.5).
    case asfalto
    /// Fachadas: una ventana por repetición, en tres colores de muro.
    case fachadaOcre, fachadaVerde, fachadaLadrillo
    /// Gajos de un globo (ajedrez de 2×2): meridianos y paralelos visibles.
    case globo
    /// Estuco claro con una junta en el borde: la pared del fondo.
    case estuco
    /// Piel con cejas, ojos, mejillas y labios en el lugar del relieve de
    /// `EscenaCara` (u, v de 0 a 1 sobre la cara).
    case piel

    /// Lado en píxeles. Potencia de 2 para que la cadena de mipmaps baje
    /// limpia hasta 1×1.
    var lado: Int { self == .piel ? 1024 : 512 }

    /// El color (RGB, de 0 a 1) en el punto (u, v) de la textura, con u
    /// hacia la derecha y v hacia abajo (la fila 0 arriba, como en Metal).
    func color(u: Float, v: Float) -> SIMD3<Float> {
        switch self {
        case .tablero:
            let i = Int(u * 4), j = Int(v * 4)
            let paleta: [SIMD3<Float>] = [[0.18, 0.36, 0.83], [0.95, 0.93, 0.88], [0.94, 0.54, 0.14], [0.95, 0.93, 0.88]]
            return junta(u, v, cada: 0.25, ancho: 0.012) ? [0.09, 0.12, 0.17] : paleta[(i + j) % 4]
        case .ajedrez:
            let claro = (Int(u * 2) + Int(v * 2)) % 2 == 0
            let base: SIMD3<Float> = claro ? [0.85, 0.82, 0.77] : [0.29, 0.31, 0.34]
            return junta(u, v, cada: 0.5, ancho: 0.01) ? [0.17, 0.18, 0.2] : base * ruido(u, v, 0.08)
        case .asfalto:
            if abs(u - 0.5) < 0.012 && (v * 6).truncatingRemainder(dividingBy: 1) < 0.55 { return [0.91, 0.83, 0.42] }
            if abs(u - 0.06) < 0.008 || abs(u - 0.94) < 0.008 { return [0.8, 0.82, 0.85] }
            return SIMD3<Float>(repeating: 0.24) * ruido(u, v, 0.25)
        case .fachadaOcre:     return fachada(u, v, muro: [0.79, 0.64, 0.42])
        case .fachadaVerde:    return fachada(u, v, muro: [0.56, 0.66, 0.65])
        case .fachadaLadrillo: return fachada(u, v, muro: [0.71, 0.4, 0.3])
        case .globo:
            let claro = (Int(u * 2) + Int(v * 2)) % 2 == 0
            return junta(u, v, cada: 0.5, ancho: 0.008) ? [0.09, 0.12, 0.17] : (claro ? [0.95, 0.93, 0.88] : [0.18, 0.36, 0.83])
        case .estuco:
            return junta(u, v, cada: 1, ancho: 0.006) ? [0.5, 0.46, 0.42] : SIMD3<Float>(0.81, 0.79, 0.74) * ruido(u, v, 0.06)
        case .piel:
            return pintarPiel(u, v)
        }
    }
}
// lp< textura-procedural

/// ¿(u, v) cae en una junta de una cuadrícula de paso `cada`?
private func junta(_ u: Float, _ v: Float, cada: Float, ancho: Float) -> Bool {
    let fu = (u / cada).truncatingRemainder(dividingBy: 1), fv = (v / cada).truncatingRemainder(dividingBy: 1)
    let a = ancho / cada
    return fu < a || fu > 1 - a || fv < a || fv > 1 - a
}

/// Un factor cerca de 1 que varía con (u, v) de forma pseudoaleatoria pero
/// fija (un hash), para que las superficies no se vean de plástico.
private func ruido(_ u: Float, _ v: Float, _ amplitud: Float) -> Float {
    let h = sin(u * 12.9898 * 512 + v * 78.233 * 512) * 43758.5453
    return 1 - amplitud * (h - h.rounded(.down))
}

/// Una ventana centrada sobre el muro, con marco y parteluces.
private func fachada(_ u: Float, _ v: Float, muro: SIMD3<Float>) -> SIMD3<Float> {
    let enVentana = (0.25...0.75).contains(u) && (0.2...0.78).contains(v)
    let enMarco = (0.22...0.78).contains(u) && (0.17...0.81).contains(v)
    if enVentana {
        if abs(u - 0.5) < 0.012 || abs(v - 0.49) < 0.012 { return muro * 0.9 }
        return u < 0.4 ? [0.38, 0.47, 0.58] : [0.22, 0.29, 0.38]   // vidrio con un reflejo
    }
    return enMarco ? muro * 0.7 : muro * ruido(u, v, 0.12)
}

/// La piel con los rasgos pintados. Las coordenadas de la cara van de −1 a
/// 1 (x = 2u − 1, y = 1 − 2v), las mismas de `EscenaCara.alto(x:y:)`.
private func pintarPiel(_ u: Float, _ v: Float) -> SIMD3<Float> {
    let x = 2 * u - 1, y = 1 - 2 * v
    func elipse(_ cx: Float, _ cy: Float, _ rx: Float, _ ry: Float) -> Float {
        ((x - cx) / rx) * ((x - cx) / rx) + ((y - cy) / ry) * ((y - cy) / ry)
    }
    let base = SIMD3<Float>(0.91, 0.72, 0.6) * (1 - 0.18 * min(1, x * x + y * y)) * ruido(u, v, 0.05)
    // Los rasgos son simétricos: con |x| basta pintar el lado derecho.
    let ax = abs(x)
    // Ojos: blanco, iris y pupila.
    if ((ax - 0.32) / 0.15) * ((ax - 0.32) / 0.15) + ((y - 0.16) / 0.065) * ((y - 0.16) / 0.065) < 1 {
        let r = hypot(ax - 0.31, y - 0.16)
        if r < 0.022 { return [0.07, 0.06, 0.06] }
        if r < 0.052 { return [0.31, 0.42, 0.24] }
        return [0.95, 0.93, 0.9]
    }
    // Cejas: un arco grueso sobre cada ojo.
    let cejaY = 0.33 + 0.08 * (1 - ((ax - 0.33) / 0.2) * ((ax - 0.33) / 0.2))
    if (0.13...0.53).contains(ax) && abs(y - cejaY) < 0.028 { return [0.29, 0.2, 0.15] }
    // Labios.
    if elipse(0, -0.56, 0.2, 0.06) < 1 { return abs(y + 0.56) < 0.006 ? [0.35, 0.16, 0.13] : [0.71, 0.35, 0.31] }
    // Mejillas: un poco de rubor.
    let rubor = max(0, 1 - ((ax - 0.48) * (ax - 0.48) + (y + 0.25) * (y + 0.25)) / 0.02)
    return simd_mix(base, [0.85, 0.48, 0.45], SIMD3(repeating: 0.35 * rubor))
}

// lp> cargar-procedural
/// Pinta las texturas procedurales en la CPU y las sube a la GPU con sus
/// mipmaps. Guarda las ya creadas: una escena pide la misma varias veces.
final class TexturasProcedurales {
    private let device: MTLDevice
    private let cola: MTLCommandQueue
    private var creadas: [TexturaProcedural: MTLTexture] = [:]

    init(device: MTLDevice) {
        self.device = device
        self.cola = device.makeCommandQueue()!
    }

    /// La textura `t`, creándola la primera vez.
    ///
    /// El nivel 0 se llena desde la CPU (`replace`); los demás los calcula
    /// la GPU con un blit (`generateMipmaps`), como en la foto de color. Se
    /// espera a la GPU: pasa una vez por textura al armar la escena.
    func textura(_ t: TexturaProcedural) -> MTLTexture {
        if let ya = creadas[t] { return ya }
        let n = t.lado
        var pixeles = [SIMD4<UInt8>](repeating: .zero, count: n * n)
        for j in 0..<n {
            for i in 0..<n {
                let c = t.color(u: (Float(i) + 0.5) / Float(n), v: (Float(j) + 0.5) / Float(n))
                let b = simd_clamp(c, .zero, .one) * 255
                pixeles[j * n + i] = SIMD4(UInt8(b.x), UInt8(b.y), UInt8(b.z), 255)
            }
        }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: n, height: n,
                                                            mipmapped: true)
        desc.usage = [.shaderRead]
        let textura = device.makeTexture(descriptor: desc)!
        textura.label = "Procedural \(t)"
        textura.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0,
                        withBytes: pixeles, bytesPerRow: n * MemoryLayout<SIMD4<UInt8>>.stride)
        let cb = cola.makeCommandBuffer()!
        let blit = cb.makeBlitCommandEncoder()!
        blit.generateMipmaps(for: textura)
        blit.endEncoding()
        cb.commit()
        cb.waitUntilCompleted()
        creadas[t] = textura
        return textura
    }
}
// lp< cargar-procedural
