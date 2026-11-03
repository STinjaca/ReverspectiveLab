//  Texturas.swift — ReverspectiveLab
//  Las texturas de la escena: qué archivos hay, cuánto mide cada una en el
//  mundo y cómo se cargan a la GPU.
//
//  Los JPG están en `Recursos/Texturas/` (Poly Haven, CC0; créditos en el
//  README). Al estar dentro de la carpeta sincronizada del target, Xcode
//  los copia al bundle de la app.

import MetalKit

// lp> textura-enum
/// Una textura disponible. Agregar una es un caso más con su archivo y su
/// tamaño real, sin tocar el cargador.
enum Textura: CaseIterable {
    case baldosa
    case ladrillo
    case puertaGaraje
    case techo

    /// El nombre del JPG en el bundle, sin extensión: el mismo de Poly
    /// Haven, para encontrar el asset original.
    var archivo: String {
        switch self {
        case .baldosa:      "checkered_pavement_tiles_diff_1k"
        case .ladrillo:     "red_brick_03_diff_1k"
        case .puertaGaraje: "wooden_garage_door_diff_1k"
        case .techo:        "square_tiles_03_diff_1k"
        }
    }

    /// Cuánto mide en el mundo una copia de la textura, en metros (1 unidad
    /// de la escena = 1 m). Lo da Poly Haven para cada asset. Sirve para
    /// elegir `uvEscala`: una cara de L metros repite la textura L / lado
    /// veces, y así los ladrillos miden lo mismo en todas las caras.
    var ladoMetros: Float {
        switch self {
        case .baldosa:      2
        case .ladrillo:     1
        case .puertaGaraje: 2
        case .techo:        2
        }
    }
}
// lp< textura-enum

// lp> texturas-cargador
/// Carga texturas del bundle a la GPU, cada una una sola vez.
final class Texturas {
    private let cargador: MTKTextureLoader
    private var cargadas: [Textura: MTLTexture] = [:]

    init(device: MTLDevice) {
        cargador = MTKTextureLoader(device: device)
    }

    /// La textura `t` en la GPU. La primera vez la lee del bundle; después
    /// devuelve la misma.
    ///
    /// Opciones de carga:
    /// - `.generateMipmaps: true`: crea las versiones reducidas (1/2, 1/4…)
    ///   que usa el sampler de lejos. Sin ellas, `mip_filter::linear` no
    ///   tiene de dónde leer y el piso hace moiré.
    /// - `.SRGB: false`: los bytes del JPG se leen **tal cual**, sin pasarlos
    ///   a luz lineal. Todo el pipeline trabaja en espacio gamma: el
    ///   drawable es `bgra8Unorm` (no sRGB), y la foto de color también, así
    ///   que nadie vuelve a codificar en sRGB al escribir. Si la textura se
    ///   cargara como sRGB, el shader recibiría valores linealizados (más
    ///   oscuros) y se escribirían así: las texturas saldrían oscuras al
    ///   lado de los `baseColor`, que también están en gamma.
    /// - `.private`: solo la GPU la lee; no hace falta que la CPU la vea.
    func textura(_ t: Textura) throws -> MTLTexture {
        if let ya = cargadas[t] { return ya }
        guard let url = Bundle.main.url(forResource: t.archivo, withExtension: "jpg") else {
            throw ErrorTextura.noEstaEnElBundle(t.archivo)
        }
        let nueva = try cargador.newTexture(URL: url, options: [
            .generateMipmaps: true,
            .SRGB: false,
            .textureUsage: MTLTextureUsage.shaderRead.rawValue,
            .textureStorageMode: MTLStorageMode.private.rawValue,
        ])
        nueva.label = t.archivo
        cargadas[t] = nueva
        return nueva
    }
}
// lp< texturas-cargador

enum ErrorTextura: Error {
    case noEstaEnElBundle(String)
}
