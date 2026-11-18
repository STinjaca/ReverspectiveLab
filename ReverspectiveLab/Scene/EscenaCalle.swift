//  EscenaCalle.swift — ReverspectiveLab
//  Una calle con edificios a los dos lados y uno que la cierra al fondo.
//
//  Es la primera escena con **oclusión** entre objetos: las fachadas están
//  a distintas distancias de la calle, así que unos edificios tapan partes
//  de otros. La malla solo puede transformar lo que ve C (H invierte el
//  orden a lo largo de cada rayo); el filtro contra la foto de distancia se
//  encarga. Apagar "Solo lo que ve C" muestra qué pasa sin él.
//
//  Mundo: Y arriba, 1 unidad = 1 m. C en el origen, a 1.6 m del suelo
//  (y = −1.6), mirando hacia −Z por el centro de la calle.
//
//  Medidas: suelo de 9 × 9 m (z de −1 a −10). Cuatro edificios por lado
//  (tabla `edificios`), cada uno con su ID, y uno al fondo con la fachada
//  en z = −9. Todos más altos que el ojo: C no ve ninguna azotea.
//
//  Valores esperados:
//  - centro: el eje de C llega a la fachada del fondo, a 9 m;
//  - (0, 0) es cielo: el rayo de esa esquina sube 22.5° y pasa por encima
//    de todos los edificios de la izquierda (el más alto llega a y = 1.8 y
//    el rayo va por y = 2.2 al cruzar su fachada);
//  - la última fila es suelo: el borde de abajo de la foto toca el suelo a
//    1.6 / tan 22.5° = 3.86 m, antes que cualquier fachada.

import MetalKit
import simd

enum EscenaCalle {
    static let idSuelo: UInt16 = 1
    static let sueloY: Float = -1.6
    static let fondoZ: Float = -9

    /// Un edificio: de `x0` a `x1`, de `z0` a `z1` (hacia el fondo) y
    /// `alto` metros desde el suelo.
    struct Edificio {
        let x0, x1, z0, z1, alto: Float
        let textura: TexturaProcedural
        /// La fachada que da a la calle: la x más cercana al centro.
        var fachadaX: Float { abs(x0) < abs(x1) ? x0 : x1 }
    }

    // lp> calle-edificios
    /// Los edificios, como tabla: uno nuevo es una fila más. Las fachadas
    /// van de 1.7 a 2.3 m del centro para que unos tapen a otros.
    static let edificios: [Edificio] = [
        Edificio(x0: -4.5, x1: -1.8, z0: -2.0, z1: -3.6, alto: 2.8, textura: .fachadaOcre),
        Edificio(x0: -4.5, x1: -2.2, z0: -3.9, z1: -5.6, alto: 3.4, textura: .fachadaLadrillo),
        Edificio(x0: -4.5, x1: -1.7, z0: -5.9, z1: -7.4, alto: 2.6, textura: .fachadaVerde),
        Edificio(x0: -4.5, x1: -2.0, z0: -7.6, z1: -9.0, alto: 3.4, textura: .fachadaOcre),
        Edificio(x0: 1.9, x1: 4.5, z0: -2.0, z1: -3.2, alto: 3.4, textura: .fachadaVerde),
        Edificio(x0: 2.3, x1: 4.5, z0: -3.5, z1: -5.2, alto: 2.5, textura: .fachadaOcre),
        Edificio(x0: 1.8, x1: 4.5, z0: -5.5, z1: -7.0, alto: 3.8, textura: .fachadaLadrillo),
        Edificio(x0: 2.1, x1: 4.5, z0: -7.3, z1: -9.0, alto: 2.8, textura: .fachadaVerde),
        // El del fondo, que cierra la calle.
        Edificio(x0: -4.5, x1: 4.5, z0: -9.0, z1: -10.0, alto: 3.2, textura: .fachadaLadrillo),
    ]
    // lp< calle-edificios

    /// El ID del edificio `k`: después del suelo.
    static func id(edificio k: Int) -> UInt16 { UInt16(k) + 2 }

    static let chequeos = ChequeosEsperados(distanciaCentro: -fondoZ, idCentro: id(edificio: edificios.count - 1),
                                            queHayEnElCentro: "edificio del fondo",
                                            idPiso: idSuelo, hayFondo: true)

    static func crear(device: MTLDevice) throws -> Escena {
        let texturas = TexturasProcedurales(device: device)
        // Línea del centro en u = 0.5 (x = 0); seis tramos de asfalto a lo largo.
        let suelo = Superficie(malla: try Construir.plano([9, 9], device: device),
                               modelo: Construir.cara(u: [1, 0, 0], normal: [0, 1, 0], v: [0, 0, 1],
                                                      centro: [0, sueloY, -5.5]),
                               material: Material(textura: texturas.textura(.asfalto), uvEscala: [1, 6]))
        var objetos = [ObjetoEscena(nombre: "suelo", id: idSuelo, superficies: [suelo])]
        for (k, e) in edificios.enumerated() {
            let medida = SIMD3<Float>(e.x1 - e.x0, e.alto, abs(e.z1 - e.z0))
            let centro = SIMD3<Float>((e.x0 + e.x1) / 2, sueloY + e.alto / 2, (e.z0 + e.z1) / 2)
            // Una ventana cada ~1.3 m de ancho y ~1.6 m de alto. La caja de
            // ModelIO pone la UV de 0 a 1 en cada cara, así que la
            // repetición se calcula con la cara larga (la fachada).
            let escala = SIMD2<Float>((max(medida.x, medida.z) / 1.3).rounded(), (e.alto / 1.6).rounded())
            let caja = Superficie(malla: try Construir.caja(medida, device: device),
                                  modelo: traslacion(centro),
                                  material: Material(textura: texturas.textura(e.textura), uvEscala: escala))
            objetos.append(ObjetoEscena(nombre: "edificio \(k + 1)", id: id(edificio: k), superficies: [caja]))
        }
        let camaraC = Camara(posicion: [0, 0, 0], objetivo: [0, 0, -1], fovGrados: 45)
        return Escena(objetos: objetos, camaraC: camaraC, luz: [1.5, 4, -3], guias: guias())
    }

    // lp> calle-guias
    /// Por cada edificio de los lados: las dos verticales de la fachada, su
    /// borde de arriba y el de abajo, y el borde de arriba de la cara que
    /// mira a C. Más el borde del frente del edificio del fondo y la línea
    /// del centro de la calle.
    static func guias() -> GuiasEscena {
        var a: [(SIMD3<Float>, SIMD3<Float>)] = []
        for e in edificios.dropLast() {
            let x = e.fachadaX, arriba = sueloY + e.alto
            a += [([x, sueloY, e.z0], [x, arriba, e.z0]), ([x, sueloY, e.z1], [x, arriba, e.z1]),
                  ([x, arriba, e.z0], [x, arriba, e.z1]), ([x, sueloY, e.z0], [x, sueloY, e.z1]),
                  ([e.x0, arriba, e.z0], [e.x1, arriba, e.z0])]
        }
        let fondo = edificios[edificios.count - 1]
        a.append(([-4.5, sueloY + fondo.alto, fondoZ], [4.5, sueloY + fondo.alto, fondoZ]))
        a.append(([0, sueloY, -2], [0, sueloY, fondoZ]))
        return GuiasEscena(aristas: a, familias: GuiasEscena.familiasEjes)
    }
    // lp< calle-guias
}
