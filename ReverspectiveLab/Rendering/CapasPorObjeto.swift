//  CapasPorObjeto.swift — ReverspectiveLab
//  Una foto de distancia por objeto (R32): lo que C vería de cada objeto si
//  estuviera solo en la escena.
//
//  Para qué. El filtro de visibilidad de la malla (`fs_malla`) solo deja
//  pasar lo que C ve en la foto combinada: el piso que el cubo le tapa a C
//  se descarta y, al moverse, queda un hueco (R31). Si cada objeto se
//  compara con **su propia** foto, el piso debajo del cubo pasa el filtro:
//  se dibuja con la textura del piso, que la malla ya tiene.
//
//  Solo con oclusión original. Con la física, ese piso escondido queda en G1
//  **delante** del cubo (la inversión reordena cada rayo) y desde C lo
//  taparía. Una pieza que se pueda construir no puede tener superficies
//  escondidas; en pantalla sí, porque el z-buffer ordena como la escena.

import Metal

final class CapasPorObjeto {
    /// La foto de distancia de cada objeto solo, por ID. Es lo único que se
    /// guarda: el color sale de las texturas de la malla y el ID de cada
    /// capa es su propio objeto.
    let distancias: [UInt16: MTLTexture]
    /// Distancias mínima y máxima entre los píxeles válidos de todas las
    /// capas: el rango de la profundidad de la oclusión original. Si fuera
    /// solo el de la combinada, lo escondido podría quedar fuera y pelear
    /// por la misma profundidad (trampa del documento, §7).
    let rango: ClosedRange<Float>
    /// Cuánto tardó tomar y leer las fotos, en ms, y cuánta memoria de GPU
    /// quedan ocupando, en MB (para la bitácora, R32.8).
    let milisegundos: Double
    let megabytes: Double

    /// Toma una foto por objeto, todas en un command buffer, y espera a la
    /// GPU (`waitUntilCompleted`) para leer los rangos. Se crea la primera
    /// vez que se encienden las capas: con muchos objetos (la calle) son
    /// decenas de MB que no hace falta pagar si nadie las usa.
    ///
    /// La pasada de fotos escribe color, distancia e ID a la vez; el color,
    /// el ID y la profundidad de cada capa se botan al terminar (son el 75 %
    /// de la memoria).
    init(device: MTLDevice, commandQueue: MTLCommandQueue, pasada: PasadaFotos, escena: Escena,
         rangoCombinada: ClosedRange<Float>) {
        let inicio = Date()
        var capas: [UInt16: FotosC] = [:]
        let commandBuffer = commandQueue.makeCommandBuffer()!
        commandBuffer.label = "Capas por objeto"
        for objeto in escena.objetos where capas[objeto.id] == nil {
            let capa = FotosC(device: device)
            pasada.tomar(escena: escena, fotos: capa, commandBuffer: commandBuffer, soloObjeto: objeto.id)
            capas[objeto.id] = capa
        }
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        // Solo la distancia: 0 = nada en ese píxel (la foto se borra con 0).
        var menor = rangoCombinada.lowerBound, mayor = rangoCombinada.upperBound
        for capa in capas.values {
            for d in FotosC.copiar(capa.distancia, como: Float.self) where d > 0 {
                menor = min(menor, d)
                mayor = max(mayor, d)
            }
        }
        self.distancias = capas.mapValues(\.distancia)
        self.rango = menor...mayor
        self.milisegundos = Date().timeIntervalSince(inicio) * 1000
        self.megabytes = distancias.values.reduce(0) { $0 + Double($1.allocatedSize) } / 1_048_576
    }
}
