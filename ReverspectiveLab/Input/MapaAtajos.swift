//  MapaAtajos.swift — ReverspectiveLab
//  Qué acción de cámara dispara cada combinación de entrada física + teclas.
//
//  VistaMetal solo dice *qué llegó* (una `Entrada` y los modificadores
//  apretados); esta tabla decide *qué hace*. Así, un atajo nuevo con una
//  acción existente es una línea en `estandar`, sin tocar los manejadores
//  de eventos.

import AppKit

/// Una entrada física del visor, sin importar qué acción produce.
enum Entrada: Hashable {
    case arrastreBotonCentral
    case dosDedos       // trackpad o Magic Mouse: deltas de scroll precisos
    case rueda          // rueda clásica: saltos por línea
    case pellizco
}

/// Las teclas modificadoras que cuentan para elegir la acción. Es un
/// subconjunto propio de `NSEvent.ModifierFlags` para que Caps Lock, fn o
/// las flechas (que también marcan flags) no cambien el atajo.
struct Modificadores: OptionSet, Hashable {
    let rawValue: UInt8

    static let shift   = Modificadores(rawValue: 1 << 0)
    static let control = Modificadores(rawValue: 1 << 1)
    static let opcion  = Modificadores(rawValue: 1 << 2)
    static let comando = Modificadores(rawValue: 1 << 3)

    init(rawValue: UInt8) { self.rawValue = rawValue }

    /// Se queda solo con Shift, Control, Opción y Comando de las flags del evento.
    init(_ flags: NSEvent.ModifierFlags) {
        var m: Modificadores = []
        if flags.contains(.shift)   { m.insert(.shift) }
        if flags.contains(.control) { m.insert(.control) }
        if flags.contains(.option)  { m.insert(.opcion) }
        if flags.contains(.command) { m.insert(.comando) }
        self = m
    }
}

/// Qué hacerle a la cámara, sin cantidades: las cantidades viajan en
/// `GestoCamara` y las sensibilidades viven en el Renderer.
enum AccionCamara {
    case orbitar
    case desplazar
    case zoom
}

/// Una combinación concreta: tal entrada con exactamente tales teclas.
struct Atajo: Hashable {
    let entrada: Entrada
    let modificadores: Modificadores

    init(_ entrada: Entrada, _ modificadores: Modificadores) {
        self.entrada = entrada
        self.modificadores = modificadores
    }
}

/// La tabla entrada + teclas → acción.
struct MapaAtajos {
    var tabla: [Atajo: AccionCamara]

    /// La acción de esa combinación, o `nil` si no está en la tabla.
    ///
    /// Los modificadores deben coincidir exactamente: así Shift y
    /// Shift + Opción pueden ser atajos distintos, y una combinación no
    /// prevista no hace nada en vez de caer en otra por accidente.
    func accion(para entrada: Entrada, modificadores: Modificadores) -> AccionCamara? {
        tabla[Atajo(entrada, modificadores)]
    }

    /// Los atajos del visor. Para añadir uno con una acción existente basta
    /// una línea aquí.
    static let estandar = MapaAtajos(tabla: [
        Atajo(.arrastreBotonCentral, []):     .orbitar,
        Atajo(.dosDedos, []):                 .orbitar,
        Atajo(.rueda, []):                    .zoom,
        Atajo(.pellizco, []):                 .zoom,
        Atajo(.arrastreBotonCentral, .shift): .desplazar,
        Atajo(.dosDedos, .shift):             .desplazar,
    ])
}
