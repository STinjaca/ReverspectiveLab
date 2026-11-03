//  GestoCamara.swift — ReverspectiveLab
//  Lo que el usuario quiere hacerle a la cámara, sin importar con qué
//  dispositivo lo pidió. VistaMetal traduce eventos a gestos (vía
//  MapaAtajos); el Renderer traduce gestos a la cámara.

import CoreGraphics

enum GestoCamara {
    /// Girar alrededor del objetivo. En puntos de pantalla, con Y hacia abajo
    /// (arrastrar hacia la derecha = dx positivo).
    case orbitar(dx: CGFloat, dy: CGFloat)

    /// Mover la cámara en el plano de la pantalla, sin cambiar la profundidad.
    /// Mismas unidades y ejes que `.orbitar`.
    case desplazar(dx: CGFloat, dy: CGFloat)

    /// Acercar (> 0) o alejar (< 0). Misma unidad que `NSEvent.magnification`:
    /// 0.1 ≈ acercar un 10 %.
    case zoom(magnificacion: CGFloat)

    /// Junta la acción que eligió el mapa de atajos con la cantidad que trajo
    /// la entrada.
    ///
    /// Las acciones de dos ejes usan `dx, dy`; el zoom usa solo `dy`. Cada
    /// entrada conserva sus unidades naturales (puntos al arrastrar,
    /// magnificación en rueda y pellizco), así que mapear una entrada a una
    /// acción de la otra familia funciona, pero con otra sensibilidad.
    init(_ accion: AccionCamara, delta: CGVector) {
        switch accion {
        case .orbitar:   self = .orbitar(dx: delta.dx, dy: delta.dy)
        case .desplazar: self = .desplazar(dx: delta.dx, dy: delta.dy)
        case .zoom:      self = .zoom(magnificacion: delta.dy)
        }
    }
}
