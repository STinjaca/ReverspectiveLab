//  Oclusion.swift — ReverspectiveLab
//  Quién tapa a quién en la pieza (v0.6, "oclusión y huecos").
//
//  La inversión **reordena** la profundidad a lo largo de cada rayo de C:
//  lo lejano (el piso) queda más cerca del visor que lo cercano (el cubo).
//  Desde C no se nota, pero desde otro ángulo el piso puede tapar al cubo.
//  Eso haría una pieza física de verdad; en pantalla se puede elegir.

import Foundation

// lp> oclusion
/// Qué profundidad usa el z-buffer al dibujar la pieza (R30).
enum Oclusion: String, CaseIterable {
    /// La de la geometría invertida (G1), como una pieza real: lo
    /// invertido puede tapar. Es lo de siempre (v0.4).
    case fisica = "Física"
    /// La de la escena original (G0): la distancia a C de cada punto antes
    /// de invertir. El z-buffer ordena como en la escena, así que el cubo le
    /// gana al piso aunque la geometría esté al revés. Una pieza construida
    /// no puede hacer esto: solo existe en pantalla.
    case original = "Original"
}
// lp< oclusion

// lp> profundidad-normalizada
/// La distancia original `d` llevada al rango del z-buffer, para escribirla
/// como profundidad con oclusión original:
///
///     prof = 0.001 + 0.998 · saturate((d − dMin) / (dMax − dMin))
///
/// - Monótona: más cerca de C, menor valor (el depth test es `.less`).
/// - Siempre dentro de (0, 1), con margen: 1 es el valor con que se borra
///   el z-buffer y un fragmento con 1 no pasaría el `.less`.
/// - `dMin` y `dMax` tienen que cubrir **todo** lo que se dibuja (todas las
///   capas, R32): fuera de ese rango el `saturate` aplasta las distancias y
///   dos superficies distintas pelearían por el mismo valor (z-fighting).
///
/// El shader (`profundidadNormalizada` en Shaders.metal) hace la misma
/// cuenta; esta versión es la que se prueba con `swift test`.
func profundidadNormalizada(d: Float, dMin: Float, dMax: Float) -> Float {
    let t = (d - dMin) / max(dMax - dMin, 1e-6)
    return 0.001 + 0.998 * min(max(t, 0), 1)
}
// lp< profundidad-normalizada

// lp> contar-huecos
/// Cuánto de la pieza en pantalla es hueco (R31).
///
/// Un **hueco** es donde el visor ve geometría que C no vio (el piso detrás
/// del cubo, la cara de atrás de la esfera) y nada que C sí viera encima.
/// Con "Ver huecos" se pinta de magenta puro; el resto de la pieza tiene su
/// textura y lo que no es pieza queda del color del fondo.
enum Huecos {
    /// El magenta de los huecos, en RGBA de 8 bits: `(1, 0, 1)`.
    static let magenta = SIMD4<UInt8>(255, 0, 255, 255)

    /// `magenta / píxeles distintos del fondo`, en %, o `nil` si no hay
    /// pieza en la imagen. Solo cuenta el magenta exacto: la imagen se dibuja
    /// sin MSAA para que no haya bordes mezclados (trampa del documento, §7).
    static func porcentaje(_ pixeles: [SIMD4<UInt8>], fondo: SIMD4<UInt8>) -> Float? {
        var pieza = 0, huecos = 0
        for p in pixeles where p != fondo {
            pieza += 1
            if p == magenta { huecos += 1 }
        }
        return pieza == 0 ? nil : 100 * Float(huecos) / Float(pieza)
    }
}
// lp< contar-huecos
