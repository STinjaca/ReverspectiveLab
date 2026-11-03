//  VistaMetal.swift — ReverspectiveLab
//  MTKView que convierte eventos de mouse y trackpad en GestoCamara.
//
//  Cada manejador solo identifica la `Entrada` y su delta; qué acción
//  hace cada combinación con teclas está en `MapaAtajos.estandar`.
//
//  DragGesture de SwiftUI no deja filtrar por botón ni distinguir trackpad
//  de rueda, así que se escuchan los eventos de AppKit directamente.

import MetalKit

final class VistaMetal: MTKView {
    var alGesto: ((GestoCamara) -> Void)?
    var atajos = MapaAtajos.estandar

    // Los `otherMouse*` llegan para cualquier botón que no sea el izquierdo
    // o el derecho; el central es el 2.
    override func otherMouseDragged(with event: NSEvent) {
        guard event.buttonNumber == 2 else { return }
        // deltaX/deltaY ya son el cambio desde el evento anterior, Y hacia abajo.
        despachar(.arrastreBotonCentral, CGVector(dx: event.deltaX, dy: event.deltaY), event)
    }

    override func scrollWheel(with event: NSEvent) {
        // Trackpad (y Magic Mouse): deltas continuos en puntos.
        // La rueda clásica da saltos por línea.
        guard event.hasPreciseScrollingDeltas else {
            // Con "desplazamiento natural" macOS invierte el signo; se deshace
            // para que girar la rueda hacia adelante siempre acerque.
            let lineas = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaY
                                                             : event.scrollingDeltaY
            let magnificacionPorLinea: CGFloat = 0.1
            despachar(.rueda, CGVector(dx: 0, dy: lineas * magnificacionPorLinea), event)
            return
        }
        // Ignorar la inercia que sigue al levantar los dedos: la cámara
        // se detiene cuando se detiene la mano.
        guard event.momentumPhase.isEmpty else { return }
        despachar(.dosDedos, CGVector(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY), event)
    }

    override func magnify(with event: NSEvent) {
        // Separar los dedos da magnificación positiva: acercar.
        despachar(.pellizco, CGVector(dx: 0, dy: event.magnification), event)
    }

    /// Busca en el mapa qué acción corresponde a la entrada con las teclas
    /// apretadas en ese evento, y la emite como gesto. Si la combinación no
    /// está en el mapa, no hace nada.
    private func despachar(_ entrada: Entrada, _ delta: CGVector, _ event: NSEvent) {
        let modificadores = Modificadores(event.modifierFlags)
        guard let accion = atajos.accion(para: entrada, modificadores: modificadores) else { return }
        alGesto?(GestoCamara(accion, delta: delta))
    }
}
