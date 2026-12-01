//  Autoprueba.swift — ReverspectiveLab
//  Chequeos que corren al arrancar (solo en DEBUG) con valores que se
//  conocen de antemano por cómo está armada cada escena
//  (`CatalogoEscenas.chequeosEsperados`). Si algo
//  del pipeline se rompe (una fila al revés, un formato mal leído), se ve
//  aquí antes que en la pantalla.

import Metal
import simd

/// Un chequeo de la autoprueba: qué se revisó, si pasó y qué se midió.
struct Chequeo {
    let nombre: String
    let paso: Bool
    /// El valor medido, para saber cuánto se alejó cuando falla.
    let detalle: String

    /// Una línea para la consola: "✓ nombre — detalle".
    var linea: String { "\(paso ? "✓" : "✗") \(nombre) — \(detalle)" }
}

enum Autoprueba {

    // lp> revisar-fotos
    /// Chequeos sobre las fotos de C ya leídas en la CPU, con los valores
    /// que `esperado` dice para la escena activa (ver `CatalogoEscenas`).
    static func revisarFotos(_ fotos: FotosLeidas, esperado: ChequeosEsperados) -> [Chequeo] {
        let n = fotos.tamaño
        let centro = fotos.indice(n / 2, n / 2)

        // El píxel del centro cae sobre el eje de C, a una distancia que se
        // conoce por cómo está armada la escena. El margen cubre que las
        // superficies curvas son de triángulos y que el centro del píxel no
        // es exactamente el eje.
        let d = fotos.distancia[centro]
        let distancia = Chequeo(nombre: "Distancia en (\(n / 2), \(n / 2)) ≈ \(esperado.distanciaCentro)",
                                paso: abs(d - esperado.distanciaCentro) <= 0.01,
                                detalle: "medido \(d)")

        let idCentro = fotos.id[centro]
        let objetoCentro = Chequeo(nombre: "ID en (\(n / 2), \(n / 2)) = \(esperado.idCentro) (\(esperado.queHayEnElCentro))",
                                   paso: idCentro == esperado.idCentro,
                                   detalle: "medido \(idCentro)")

        // El fondo vacío. En una escena con fondo, la esquina superior
        // izquierda mira hacia arriba, donde no hay nada: si la fila 0
        // quedara abajo, aparecería el piso. En una escena que llena la
        // foto (el pasillo), no puede haber ni un píxel de fondo.
        let fondo: Chequeo
        if esperado.hayFondo {
            let idEsquina = fotos.id[fotos.indice(0, 0)]
            fondo = Chequeo(nombre: "ID en (0, 0) = 0 (fondo)",
                            paso: idEsquina == 0,
                            detalle: "medido \(idEsquina)")
        } else {
            let vacios = fotos.id.filter { $0 == 0 }.count
            fondo = Chequeo(nombre: "Sin fondo vacío (ningún ID 0)",
                            paso: vacios == 0,
                            detalle: "\(vacios) píxeles con ID 0")
        }

        // La última fila (abajo) mira hacia el piso.
        let ultimaFila = (0..<n).map { fotos.id[fotos.indice($0, n - 1)] }
        let pixelesPiso = ultimaFila.filter { $0 == esperado.idPiso }.count
        let piso = Chequeo(nombre: "Fila \(n - 1) tiene piso (ID \(esperado.idPiso))",
                           paso: pixelesPiso > 0,
                           detalle: "\(pixelesPiso) de \(n) píxeles")

        return [distancia, objetoCentro, fondo, piso]
    }
    // lp< revisar-fotos

    /// R4.5: dibuja la pieza desde C en una textura de N×N y la compara con
    /// la foto de color en los píxeles válidos.
    ///
    /// Es el invariante central de la reverspectiva: como cada vértice se
    /// quedó sobre el rayo de su píxel, desde C la pieza tiene que verse
    /// igual que la escena original, aunque su relieve esté al revés. Si
    /// los rayos, la UV o la orientación de la rejilla estuvieran mal, la
    /// diferencia lo delataría.
    ///
    /// Pasa si la diferencia media absoluta por canal (RGB) es menor que
    /// 3/255.
    ///
    /// Se deja fuera el anillo de píxeles del borde de la imagen: la malla
    /// va del centro del primer píxel al centro del último, así que los
    /// centros de la última fila y la última columna caen justo sobre su
    /// borde, y la regla de rasterización de la GPU (no pinta los bordes
    /// derecho e inferior de un triángulo) los deja sin pintar. Contarlos
    /// mezclaría ese detalle con errores de verdad.
    static func revisarPiezaDesdeC(device: MTLDevice, commandQueue: MTLCommandQueue,
                                   pieza: Pieza, fotos: FotosC, leidas: FotosLeidas,
                                   camaraC: Camara) -> Chequeo {
        // Sin tintes: se compara la textura tal cual.
        let dibujada = dibujarDesdeC(device: device, commandQueue: commandQueue, pieza: pieza,
                                     fotos: fotos, camaraC: camaraC,
                                     interruptores: PiezaUniforms(resaltarParedes: 0, marcarTraseras: 0))
        let (media, validos) = diferenciaConFoto(dibujada, leidas: leidas)
        return Chequeo(nombre: "Pieza (foto) desde C = foto de color (dif. media < 3/255)",
                       paso: media < 3,
                       detalle: String(format: "medido %.2f/255 en %d píxeles válidos del interior", media, validos))
    }

    /// R6.4: desde C ningún triángulo de la pieza se ve por detrás.
    ///
    /// Comprueba la orientación de la rejilla (R3.6) junto con
    /// `setFrontFacing(.counterClockwise)`: dibuja la pieza desde C con y
    /// sin "caras traseras en azul" y exige que salgan idénticas. Si la
    /// rejilla estuviera en sentido horario, o Metal tomara el otro sentido
    /// como frontal, toda la pieza saldría azul.
    static func revisarCarasDesdeC(device: MTLDevice, commandQueue: MTLCommandQueue,
                                   pieza: Pieza, fotos: FotosC, camaraC: Camara) -> Chequeo {
        let normal = dibujarDesdeC(device: device, commandQueue: commandQueue, pieza: pieza,
                                   fotos: fotos, camaraC: camaraC,
                                   interruptores: PiezaUniforms(resaltarParedes: 0, marcarTraseras: 0))
        let conTraseras = dibujarDesdeC(device: device, commandQueue: commandQueue, pieza: pieza,
                                        fotos: fotos, camaraC: camaraC,
                                        interruptores: PiezaUniforms(resaltarParedes: 0, marcarTraseras: 1))
        let distintos = zip(normal, conTraseras).filter { $0 != $1 }.count
        return Chequeo(nombre: "Desde C no hay caras traseras",
                       paso: distintos == 0,
                       detalle: "\(distintos) píxeles azules")
    }

    /// Dibuja la pieza desde C en una textura de N×N como la foto de color,
    /// espera a la GPU y la devuelve leída en la CPU.
    private static func dibujarDesdeC(device: MTLDevice, commandQueue: MTLCommandQueue,
                                      pieza: Pieza, fotos: FotosC, camaraC: Camara,
                                      interruptores: PiezaUniforms) -> [SIMD4<UInt8>] {
        dibujarDesdeC(device: device, commandQueue: commandQueue, fotos: fotos,
                      etiqueta: "Autoprueba: pieza desde C") { encoder, formato in
            // Sin MSAA, como la foto: se compara píxel a píxel.
            encoder.setRenderPipelineState(pieza.crearPipeline(formatoColor: formato,
                                                               formatoProfundidad: fotos.profundidad.pixelFormat,
                                                               muestras: 1))
            let viewProjection = camaraC.matrizProyeccion(aspect: 1) * camaraC.matrizVista()
            pieza.dibujar(encoder: encoder, viewProjection: viewProjection, colorFoto: fotos.color,
                          interruptores: interruptores)
        }
    }

    // lp> dibujar-desde-c
    /// Dibuja algo desde C en una textura de N×N con el formato de la foto
    /// de color, espera a la GPU y la devuelve leída en la CPU. Qué se
    /// dibuja lo decide `dibujar` (la pieza de la foto o la malla); aquí solo
    /// se prepara el destino, la profundidad y el command buffer.
    ///
    /// Usa la textura de profundidad de las fotos, que está libre después
    /// de tomarlas.
    private static func dibujarDesdeC(device: MTLDevice, commandQueue: MTLCommandQueue, fotos: FotosC,
                                      etiqueta: String,
                                      dibujar: (MTLRenderCommandEncoder, MTLPixelFormat) -> Void) -> [SIMD4<UInt8>] {
        let n = fotos.tamaño
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: fotos.color.pixelFormat,
                                                                  width: n, height: n, mipmapped: false)
        descriptor.usage = [.renderTarget]
        descriptor.storageMode = .shared
        let destino = device.makeTexture(descriptor: descriptor)!
        destino.label = etiqueta

        let pasada = MTLRenderPassDescriptor()
        pasada.colorAttachments[0].texture = destino
        pasada.colorAttachments[0].loadAction = .clear
        pasada.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        pasada.colorAttachments[0].storeAction = .store
        pasada.depthAttachment.texture = fotos.profundidad
        pasada.depthAttachment.loadAction = .clear
        pasada.depthAttachment.clearDepth = 1
        pasada.depthAttachment.storeAction = .dontCare

        let depthDesc = MTLDepthStencilDescriptor()
        depthDesc.depthCompareFunction = .less
        depthDesc.isDepthWriteEnabled = true

        let commandBuffer = commandQueue.makeCommandBuffer()!
        commandBuffer.label = etiqueta
        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pasada)!
        encoder.setDepthStencilState(device.makeDepthStencilState(descriptor: depthDesc)!)
        dibujar(encoder, destino.pixelFormat)
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        return FotosC.copiar(destino, como: SIMD4<UInt8>.self)
    }
    // lp< dibujar-desde-c

    /// Diferencia media absoluta por canal (RGB) entre una imagen dibujada
    /// desde C y la foto de color, en los píxeles válidos del interior (sin
    /// el anillo del borde; ver `revisarPiezaDesdeC`).
    private static func diferenciaConFoto(_ dibujada: [SIMD4<UInt8>], leidas: FotosLeidas) -> (media: Float, validos: Int) {
        let n = leidas.tamaño
        var suma = 0, validos = 0
        for j in 1..<(n - 1) {
            for i in 1..<(n - 1) where leidas.id[leidas.indice(i, j)] != 0 {
                let k = leidas.indice(i, j)
                let a = dibujada[k], b = leidas.color[k]
                for canal in 0..<3 {
                    suma += abs(Int(a[canal]) - Int(b[canal]))
                }
                validos += 1
            }
        }
        return (Float(suma) / Float(max(validos * 3, 1)), validos)
    }

    // lp> revisar-malla
    /// R17.6: la malla transformada con s = 1, vista desde C, es la foto de
    /// color. Es el mismo invariante que R4.5, pero ahora sin foto pegada:
    /// la textura sale de los materiales originales a través de la
    /// homografía, la corrección q y el filtro de visibilidad. Si cualquiera
    /// de los tres estuviera mal, se vería aquí.
    static func revisarMallaDesdeC(device: MTLDevice, commandQueue: MTLCommandQueue, library: MTLLibrary,
                                   escena: Escena, homografia: Homografia, fotos: FotosC,
                                   visibilidad: VisibilidadC, leidas: FotosLeidas,
                                   opciones: OpcionesMalla = OpcionesMalla()) -> Chequeo {
        let camaraC = escena.camaraC
        let dibujada = dibujarDesdeC(device: device, commandQueue: commandQueue, fotos: fotos,
                                     etiqueta: "Autoprueba: malla desde C") { encoder, formato in
            let malla = PiezaMalla(device: device, library: library, formatoColor: formato,
                                   formatoProfundidad: fotos.profundidad.pixelFormat, muestras: 1)
            malla.dibujar(encoder: encoder, escena: escena, homografiaDe: { _ in homografia },
                          vistaProyeccion: camaraC.matrizProyeccion(aspect: 1) * camaraC.matrizVista(),
                          visibilidad: visibilidad, opciones: opciones)
        }
        let (media, validos) = diferenciaConFoto(dibujada, leidas: leidas)
        let cual = opciones.oclusion == .fisica ? "" : ", oclusión \(opciones.oclusion.rawValue.lowercased())"
        return Chequeo(nombre: "Malla G1 (s = 1\(cual)) desde C = foto de color (dif. media < 3/255)",
                       paso: media < 3,
                       detalle: String(format: "medido %.2f/255 en %d píxeles válidos del interior", media, validos))
    }
    // lp< revisar-malla

    // lp> revisar-profundidades
    /// R20.3: lo más cercano que ve C está más lejos que D/2, con D la
    /// mediana de z. Si no, con la inversión global en 1/z y s = 1 algo
    /// quedaría más cerca que el plano que se va al infinito: en la pieza de
    /// la foto se recortaría, y en la malla no tendría imagen. El detalle
    /// muestra z_min/D, para compararlo con el 0.6 de margen de R13.3.
    static func revisarProfundidades(_ leidas: FotosLeidas, rayos: [SIMD3<Float>],
                                     adelante: SIMD3<Float>, pivoteZ D: Float) -> Chequeo {
        var zMin = Float.infinity
        for k in leidas.id.indices where leidas.id[k] != 0 {
            zMin = min(zMin, leidas.distancia[k] * simd_dot(rayos[k], adelante))
        }
        return Chequeo(nombre: "z_min > D/2 (en 1/z con s = 1 nada se va al infinito)",
                       paso: zMin > D / 2,
                       detalle: String(format: "z_min = %.3f, D = %.3f, z_min/D = %.3f", zMin, D, zMin / D))
    }
    // lp< revisar-profundidades

    static func imprimir(_ chequeos: [Chequeo]) {
        print("Autoprueba de arranque:")
        for chequeo in chequeos {
            print("  " + chequeo.linea)
        }
    }
}
