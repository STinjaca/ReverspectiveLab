//
//  Renderer.swift
//  ReverspectiveLab
//
//  Created by Santi T on 25/10/26.
//

import MetalKit
import simd

// lp> uniforms-swift
/// Uniforms por objeto, subidos una vez por objeto en el loop de draw.
///
/// `modelMatrix` viaja aparte de `mvpMatrix` porque `vs_main` la necesita
/// sin proyectar: con ella pasa posición y normal a world space, que es
/// donde `fs_main` calcula la iluminación.
///
/// Tiene que coincidir **byte a byte** con `Uniforms` de Shaders.metal: la
/// GPU no sabe de nombres, lee offsets. Medido con `MemoryLayout`: `uvEscala`
/// en el byte 152, `usaTextura` en el 160, stride 176. El shader tiene un
/// `static_assert` con el mismo 176.
struct Uniforms {
    var modelMatrix: simd_float4x4
    var mvpMatrix: simd_float4x4
    var baseColor: SIMD4<Float>
    var shininess: Float
    var objetoID: UInt32    // UInt32 y no UInt16: tiene que medir lo mismo que `uint` en Metal
    /// Cuántas veces se repite la textura a lo largo de la cara (u, v).
    var uvEscala: SIMD2<Float>
    /// 1 si el color base sale de la textura, 0 si sale de `baseColor`.
    /// `UInt32` y no `Bool`, como en `PiezaUniforms`: 4 bytes en los dos
    /// lados, sin depender de cómo acomoda cada compilador un campo de 1 byte.
    var usaTextura: UInt32
}
// lp< uniforms-swift

/// Uniforms globales de la escena, subidos una sola vez por frame (buffer
/// distinto al de `Uniforms`, índice 2) — no dependen de qué objeto se esté
/// dibujando, así que no tiene sentido repetirlos por draw call.
struct SceneUniforms {
    var lightPosition: SIMD3<Float>
    var cameraPosition: SIMD3<Float>
}

final class Renderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    
    /// Cuál escena del catálogo es (para saber qué espera la autoprueba).
    let eleccion: CatalogoEscenas
    let escena: Escena

    /// Texturas de N×N donde la cámara C toma las fotos (N en `FotosC`).
    let fotos: FotosC
    let pasadaFotos: PasadaFotos
    /// Copia de las fotos en la CPU, leída una vez después de tomarlas.
    let fotosLeidas: FotosLeidas
    let miniaturas: Miniaturas

    // --- Pieza invertida ---
    /// Rayos de C por píxel; dependen solo de C y de N.
    let rayos: [SIMD3<Float>]
    /// D y los d_b de cada objeto, en distancia y en profundidad, sacados
    /// de las fotos.
    let pivotes: PivotesPorEspacio
    /// Dirección de vista de C: pasa de distancia radial a profundidad.
    let adelanteC: SIMD3<Float>
    /// Los parámetros con que se calculó `geometria`. Si `estado.parametros`
    /// es distinto, la pieza está "sucia" y se recalcula (una vez).
    private var parametrosDibujados: ParametrosInversion
    /// El τ con que se calcularon `paredes`.
    private var umbralDibujado: Float
    /// Qué triángulos de `geometria` son pared.
    private(set) var paredes: Paredes
    /// Resultado de la inversión actual (posiciones, recortados…).
    private(set) var geometria: GeometriaPieza
    let pieza: Pieza
    let pipelinePieza: MTLRenderPipelineState
    /// Pipeline de la pieza como malla (G0 → G1), para la pantalla.
    let malla: PiezaMalla
    let library: MTLLibrary
    /// El fondo del visor, y el de "Ver huecos" (R31.2): un gris que no se
    /// confunde con el negro de las miniaturas ni con el fondo de siempre.
    /// Sus componentes son múltiplos exactos de 1/255, para que la medición
    /// lo reconozca byte a byte.
    let fondoNormal: MTLClearColor
    static let fondoHuecos = MTLClearColor(red: 56 / 255, green: 56 / 255, blue: 61 / 255, alpha: 1)
    private var huecosAtendidos = 0
    /// Puntos de G0 que ve C, sacados de las fotos: las muestras del
    /// medidor de ilusión (R21).
    let muestrasIlusion: [SIMD3<Float>]
    /// El medidor corre en una cola aparte: en Debug una medición tarda
    /// decenas de ms y trabaría el visor. Cada pedido lleva un número; si
    /// llega una respuesta vieja (ya se pidió otra), se descarta.
    private let colaMedidor = DispatchQueue(label: "medidor-ilusion", qos: .userInitiated)
    private var pedidoMedicion = 0, pedidoCurva = 0
    private var claveMedicion: ClaveMedicion?, claveCurva: ClaveCurva?
    /// Las líneas del modo debug y con qué se armaron por última vez.
    let lineas: Lineas
    private var guiasDibujadas: ClaveGuias?
    /// d_min…d_max de los píxeles válidos; normaliza la miniatura de distancia.
    let rangoDistancias: ClosedRange<Float>

    /// Lo que comparte con la interfaz: modo, inversión, cámara del visor.
    /// Se lee en cada frame.
    let estado: EstadoVisor

    #if DEBUG
    /// Volver a tomar las fotos en cada frame. La captura de GPU de Xcode
    /// solo muestra lo que pasa dentro de un frame: con esto en `true` la
    /// pasada de las fotos aparece en la captura. Las fotos salen iguales,
    /// porque la escena y C no cambian.
    var fotosEnCadaFrame = false
    #endif

    // Pipeline "normal": Blinn-Phong real, escribe y prueba profundidad.
    let pipelineState: MTLRenderPipelineState
    let depthState: MTLDepthStencilState

    var aspect: Float = 1

    /// - Parameter estado: la cámara del visor vive ahí (`estado.camaraVisor`),
    ///   separada de `escena.camaraC`, que se queda fija para las fotos.
    init(
        vista: MTKView,
        estado: EstadoVisor
    ) {
        self.estado = estado
        self.device = vista.device!
        self.commandQueue =
            device
            .makeCommandQueue()!
        let library = device.makeDefaultLibrary()!
        self.library = library
        self.fondoNormal = vista.clearColor
        vista.colorPixelFormat = .bgra8Unorm
        vista.depthStencilPixelFormat = .depth32Float
        // MSAA 4×: la GPU evalúa la cobertura de cada triángulo en 4 puntos
        // por píxel y promedia, así que los bordes (la silueta de la pieza,
        // los contornos de la escena) salen suaves y no en escalera. MTKView
        // crea sola las texturas de 4 muestras y al final las "resuelve"
        // (promedia) en el drawable. Todo pipeline que dibuje en esta vista
        // tiene que declarar las mismas muestras (`rasterSampleCount`).
        vista.sampleCount = 4
        
        // El mismo tamaño que el `static_assert` de Shaders.metal.
        assert(MemoryLayout<Uniforms>.stride == 176, "Uniforms no coincide con Shaders.metal")

        self.eleccion = estado.escena
        self.escena = try! eleccion.crear(device: device)
        self.fotos = FotosC(device: device)
        self.pasadaFotos = PasadaFotos(device: device, library: library,
                                       fotos: fotos, fondo: vista.clearColor)

        // --- pipeline normal: vs_main + fs_main (Blinn-Phong) ---
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction =
            library
            .makeFunction(
                name: "vs_main"
            )
        desc.fragmentFunction =
            library
            .makeFunction(
                name: "fs_main"
            )
        desc.vertexDescriptor = VertexLayout.metal
        desc
            .colorAttachments[0].pixelFormat = vista.colorPixelFormat
        desc.depthAttachmentPixelFormat = vista.depthStencilPixelFormat
        desc.rasterSampleCount = vista.sampleCount
        self.pipelineState =
            try! device
            .makeRenderPipelineState(
                descriptor: desc
            )

        let depthDesc = MTLDepthStencilDescriptor()
        depthDesc.depthCompareFunction = .less
        depthDesc.isDepthWriteEnabled = true
        self.depthState =
            device
            .makeDepthStencilState(
                descriptor: depthDesc
            )!

        self.fotosLeidas = Self.tomarFotos(commandQueue: commandQueue, pasada: pasadaFotos,
                                           escena: escena, fotos: fotos)
        self.rangoDistancias = fotosLeidas.rangoDistancias()
        self.miniaturas = Miniaturas(device: device, library: library, vista: vista)

        // La pieza: todo lo que depende solo de las fotos se calcula aquí, una vez.
        self.rayos = escena.camaraC.rayos(n: fotos.tamaño)
        self.adelanteC = simd_normalize(escena.camaraC.objetivo - escena.camaraC.posicion)
        self.pivotes = PivotesPorEspacio(distancias: fotosLeidas.distancia, ids: fotosLeidas.id,
                                         rayos: rayos, adelante: adelanteC)
        self.parametrosDibujados = estado.parametros
        self.geometria = GeometriaPieza.calcular(rayos: rayos, origen: escena.camaraC.posicion, adelante: adelanteC,
                                                 distancias: fotosLeidas.distancia, ids: fotosLeidas.id,
                                                 parametros: parametrosDibujados, pivotes: pivotes)
        self.umbralDibujado = estado.umbralPared
        self.paredes = Paredes.calcular(distancias: geometria.distancias, ids: fotosLeidas.id,
                                        n: fotos.tamaño, umbral: umbralDibujado)
        self.pieza = Pieza(device: device, library: library, n: fotos.tamaño,
                           ids: fotosLeidas.id, geometria: geometria, paredes: paredes)
        self.pipelinePieza = pieza.crearPipeline(formatoColor: vista.colorPixelFormat,
                                                 formatoProfundidad: vista.depthStencilPixelFormat,
                                                 muestras: vista.sampleCount)
        self.malla = PiezaMalla(device: device, library: library, formatoColor: vista.colorPixelFormat,
                                formatoProfundidad: vista.depthStencilPixelFormat, muestras: vista.sampleCount)
        self.muestrasIlusion = Self.muestrasDeLasFotos(fotosLeidas, rayos: rayos,
                                                       origen: escena.camaraC.posicion)
        self.lineas = Lineas(device: device, library: library, formatoColor: vista.colorPixelFormat,
                             formatoProfundidad: vista.depthStencilPixelFormat, muestras: vista.sampleCount)
        super.init()

        var nombres: [UInt16: String] = [:]
        for obj in escena.objetos { nombres[obj.id] = obj.nombre }
        estado.preparar(camaraC: escena.camaraC, pivotes: pivotes, nombresObjetos: nombres)
        estado.porcentajeRecortados = geometria.porcentajeRecortados
        estado.porcentajeParedes = paredes.porcentaje

        #if DEBUG
        var chequeos = Autoprueba.revisarFotos(fotosLeidas, esperado: eleccion.chequeosEsperados)
        chequeos.append(Autoprueba.revisarPiezaDesdeC(device: device, commandQueue: commandQueue,
                                                      pieza: pieza, fotos: fotos, leidas: fotosLeidas,
                                                      camaraC: escena.camaraC))
        chequeos.append(Autoprueba.revisarCarasDesdeC(device: device, commandQueue: commandQueue,
                                                      pieza: pieza, fotos: fotos, camaraC: escena.camaraC))
        chequeos.append(revisarOtroEspacioDesdeC())
        chequeos.append(Autoprueba.revisarProfundidades(fotosLeidas, rayos: rayos, adelante: adelanteC,
                                                        pivoteZ: pivotes.profundidad.global))
        // La malla desde C, con las dos oclusiones (R17.6 de v0.4 y R30.4).
        for oclusion in Oclusion.allCases {
            var opciones = OpcionesMalla()
            opciones.oclusion = oclusion
            chequeos.append(Autoprueba.revisarMallaDesdeC(device: device, commandQueue: commandQueue,
                                                          library: library, escena: escena,
                                                          homografia: homografia(s: 1), fotos: fotos,
                                                          visibilidad: VisibilidadC(distancia: fotos.distancia,
                                                                                    rango: rangoDistancias),
                                                          leidas: fotosLeidas, opciones: opciones))
        }
        chequeos.append(contentsOf: revisarCapas(library: library))
        Autoprueba.imprimir(chequeos)
        imprimirMedidor()
        imprimirHuecos()
        estado.autoprueba = chequeos
        #endif
    }

    #if DEBUG
    // lp> autoprueba-1z
    /// El invariante central también en el otro espacio de inversión: desde
    /// C, la pieza invertida se ve igual que la foto de color.
    ///
    /// La pieza arranca en 1/z (el espacio por defecto desde v0.4) y el
    /// chequeo anterior ya la revisó; aquí se sube una geometría en el otro
    /// espacio (distancia), se compara y se deja la pieza como estaba. Así
    /// los dos espacios siguen cubiertos aunque el panel ya no los ofrezca.
    private func revisarOtroEspacioDesdeC() -> Chequeo {
        var parametros = parametrosDibujados
        parametros.espacio = parametros.espacio == .distancia ? .inversoProfundidad : .distancia
        let otra = GeometriaPieza.calcular(rayos: rayos, origen: escena.camaraC.posicion, adelante: adelanteC,
                                           distancias: fotosLeidas.distancia, ids: fotosLeidas.id,
                                           parametros: parametros, pivotes: pivotes)
        pieza.actualizar(otra, paredes: paredes)
        let r = Autoprueba.revisarPiezaDesdeC(device: device, commandQueue: commandQueue, pieza: pieza,
                                              fotos: fotos, leidas: fotosLeidas, camaraC: escena.camaraC)
        pieza.actualizar(geometria, paredes: paredes)
        // Otro nombre: el panel identifica cada chequeo por su nombre.
        return Chequeo(nombre: "Pieza en \(parametros.espacio.rawValue) desde C = foto de color",
                       paso: r.paso, detalle: r.detalle)
    }
    // lp< autoprueba-1z
    #endif

    // lp> homografia-actual
    /// La homografía G0 → G1 con el pivote de la estrategia global en 1/z:
    /// plano frontal a D = mediana de z, girado e inclinado según el panel.
    /// Con giro e inclinación en 0 es exactamente la inversión global de R14.
    private func homografia(s: Float) -> Homografia {
        Homografia(camara: escena.camaraC, distancia: pivotes.profundidad.global, s: s,
                   giro: estado.pivoteGiro * .pi / 180,
                   inclinacion: estado.pivoteInclinacion * .pi / 180)
    }
    // lp< homografia-actual

    // lp> transformacion-actual
    /// G0 → G1 de la escena con la estrategia del panel (R26): una
    /// homografía por objeto. Con la global (y sin `s` propios) todas son la
    /// misma. `estado.sPorObjeto` le da a un objeto su propio `s` de relieve,
    /// sin cambiar el orden entre objetos (R26.5).
    private func transformacion(_ clave: ClaveInversion) -> TransformacionEscena {
        let global = homografia(s: clave.parametros.s)
        var porID: [UInt16: Homografia] = [:]
        for objeto in escena.objetos {
            let sPropio = clave.sPorObjeto[objeto.nombre]
            if clave.parametros.estrategia == .global && sPropio == nil {
                porID[objeto.id] = global
            } else {
                porID[objeto.id] = Homografia.deObjeto(objeto.id, camara: escena.camaraC,
                                                       pivotesZ: pivotes.profundidad,
                                                       sOrden: clave.parametros.sOrden,
                                                       sRelieve: sPropio ?? clave.parametros.s)
            }
        }
        let c = escena.camaraC
        return TransformacionEscena(global: global, porID: porID, ids: fotosLeidas.id, lado: fotosLeidas.tamaño,
                                    vistaProyeccionC: c.matrizProyeccion(aspect: 1) * c.matrizVista())
    }

    /// Lo que define la inversión actual, para saber si hay que rehacer algo.
    private var claveInversion: ClaveInversion {
        ClaveInversion(parametros: estado.parametros, giro: estado.pivoteGiro,
                       inclinacion: estado.pivoteInclinacion, sPorObjeto: estado.sPorObjeto)
    }

    /// La transformación vigente; se rehace solo cuando cambia la clave.
    private var transformacionVigente: (clave: ClaveInversion, t: TransformacionEscena)?
    private func transformacionActual() -> TransformacionEscena {
        let clave = claveInversion
        if let v = transformacionVigente, v.clave == clave { return v.t }
        let t = transformacion(clave)
        transformacionVigente = (clave, t)
        return t
    }
    // lp< transformacion-actual

    // lp> muestras-ilusion
    /// Un píxel de cada tantos de la foto (una rejilla de 20×20), llevado a
    /// su punto 3D: C + rayo·distancia. Son puntos que C ve, de cualquier
    /// escena, sin que la escena tenga que declararlos.
    private static func muestrasDeLasFotos(_ leidas: FotosLeidas, rayos: [SIMD3<Float>],
                                           origen: SIMD3<Float>) -> [SIMD3<Float>] {
        // 20×20 basta: el error es un promedio y con más puntos casi no
        // cambia (en la cara, a 10°: 0.99° con 400 muestras y 1.00° con
        // 1681), pero el ajuste tarda 4 veces más.
        let n = leidas.tamaño, paso = max(1, n / 20)
        var puntos: [SIMD3<Float>] = []
        for j in stride(from: paso / 2, to: n, by: paso) {
            for i in stride(from: paso / 2, to: n, by: paso) {
                let k = leidas.indice(i, j)
                if leidas.id[k] != 0 { puntos.append(origen + rayos[k] * leidas.distancia[k]) }
            }
        }
        return puntos
    }
    // lp< muestras-ilusion

    // lp> actualizar-medidor
    /// Pide una medición nueva si cambió el visor o la homografía, y una
    /// curva nueva si cambió la homografía. Las dos se calculan en
    /// `colaMedidor` y vuelven al hilo principal para escribir en `estado`.
    private func actualizarMedidorSiCambio() {
        let t = transformacionActual()
        let visor = estado.camaraVisor
        let camaraC = escena.camaraC, p = estado.puntoP, muestras = muestrasIlusion
        let trayectoria = estado.trayectoria
        let clave = ClaveMedicion(inversion: claveInversion,
                                  posicion: visor.posicion, objetivo: visor.objetivo)
        if clave != claveMedicion {
            claveMedicion = clave
            pedidoMedicion += 1
            let pedido = pedidoMedicion
            colaMedidor.async { [weak self] in
                let m = MedidorIlusion.medir(transformar: t.aplicar, muestras: muestras, camaraC: camaraC,
                                             p: p, visor: visor)
                DispatchQueue.main.async {
                    guard let self, pedido == self.pedidoMedicion else { return }
                    self.estado.medicion = m
                }
            }
        }
        let claveC = ClaveCurva(inversion: claveInversion, trayectoria: trayectoria)
        if claveC != claveCurva {
            claveCurva = claveC
            pedidoCurva += 1
            let pedido = pedidoCurva
            colaMedidor.async { [weak self] in
                // De 1° en 1°, como la línea de la consola: con pasos de 2° el
                // panel decía ±8° donde la consola decía ±7° (R24.2).
                // Por el mismo camino que el visor (R29): con la cabeza, paralelo.
                let curva = MedidorIlusion.barrido(transformar: t.aplicar, muestras: muestras, camaraC: camaraC,
                                                   p: p, rango: 30, paso: 1, trayectoria: trayectoria)
                DispatchQueue.main.async {
                    guard let self, pedido == self.pedidoCurva else { return }
                    self.estado.curvaIlusion = curva
                }
            }
        }
    }
    // lp< actualizar-medidor

    #if DEBUG
    /// Para la tabla de la bitácora (R21.4): θ_max con s = 1 y umbral 1°,
    /// y el error a 10°. Una vez, al arrancar, en la cola del medidor (en
    /// Debug el barrido tarda varios segundos y no debe trabar la ventana).
    private func imprimirMedidor() {
        let muestras = muestrasIlusion, camaraC = escena.camaraC, p = estado.puntoP
        // Una línea por estrategia (R27: la tabla teórica por escena y
        // estrategia), con s = 1 y la híbrida con s_orden = 0.5.
        let casos: [(String, TransformacionEscena)] = Estrategia.allCases.map { e in
            let parametros = ParametrosInversion(estrategia: e, s: 1, sOrdenHibrida: 0.5, espacio: .inversoProfundidad)
            return (e.rawValue, transformacion(ClaveInversion(parametros: parametros, giro: 0, inclinacion: 0,
                                                              sPorObjeto: [:])))
        }
        colaMedidor.async {
            // Los dos caminos del visor (R29): órbita (trackpad) y traslación (cabeza).
            for trayectoria in MedidorIlusion.Trayectoria.allCases {
            for (nombre, t) in casos {
                let curva = MedidorIlusion.barrido(transformar: t.aplicar, muestras: muestras, camaraC: camaraC,
                                                   p: p, rango: 30, paso: 1, trayectoria: trayectoria)
                let (neg, pos) = MedidorIlusion.thetaMax(curva, umbral: 1)
                let a10 = curva.min { abs($0.theta - 10) < abs($1.theta - 10) }!
                func f(_ x: Float?) -> String { x.map { String(format: "%.0f°", $0) } ?? "> 30°" }
                print(String(format: "Medidor [%@, %@] (s = 1, umbral 1°): θ_max = −%@ / +%@; en θ = 10°: θ' = %.1f°, error %.2f° (%.1f px); %d muestras",
                             nombre, trayectoria.rawValue, f(neg), f(pos), a10.thetaAparente, a10.errorGrados,
                             a10.errorPixeles, muestras.count))
            }
            }
        }
    }
    #endif

    #if DEBUG
    // lp> autoprueba-capas
    /// R32.7: con capas y oclusión original, desde C la malla sigue siendo
    /// la foto (lo escondido que agregan las capas queda detrás de lo que C
    /// ve y no se filtra encima). Y a 20° las capas dejan menos huecos que
    /// sin capas (o los mismos, si no hay nada escondido detrás de otro).
    private func revisarCapas(library: MTLLibrary) -> [Chequeo] {
        var opciones = OpcionesMalla()
        opciones.oclusion = .original
        opciones.capasPorObjeto = true
        let desdeC = Autoprueba.revisarMallaDesdeC(device: device, commandQueue: commandQueue, library: library,
                                                   escena: escena, homografia: homografia(s: 1), fotos: fotos,
                                                   visibilidad: visibilidadActual(opciones), leidas: fotosLeidas,
                                                   opciones: opciones)
        let visor = MedidorIlusion.visorOrbitado(camaraC: escena.camaraC, p: estado.puntoP, theta: 20)
        var sin = opciones
        sin.capasPorObjeto = false
        let huecosSin = medirHuecos(visor: visor, opciones: sin) ?? 0
        let huecosCon = medirHuecos(visor: visor, opciones: opciones) ?? 0
        let menos = Chequeo(nombre: "Capas: menos huecos a 20° (oclusión original)",
                            paso: huecosCon <= huecosSin,
                            detalle: String(format: "sin capas %.1f %%, con capas %.1f %%", huecosSin, huecosCon))
        return [Chequeo(nombre: desdeC.nombre.replacingOccurrences(of: "original)", with: "original, capas)"),
                        paso: desdeC.paso, detalle: desdeC.detalle), menos]
    }
    // lp< autoprueba-capas

    /// Para la bitácora (R31): el % de huecos en la órbita, con s = 1 y la
    /// estrategia de la escena, para cada oclusión.
    private func imprimirHuecos() {
        for oclusion in Oclusion.allCases {
            var opciones = estado.opcionesMalla
            opciones.oclusion = oclusion
            let fila = [0, 10, 20, 30].map { (theta: Float) -> String in
                let visor = MedidorIlusion.visorOrbitado(camaraC: escena.camaraC, p: estado.puntoP, theta: theta)
                return String(format: "θ = %.0f°: %.1f %%", theta, medirHuecos(visor: visor, opciones: opciones) ?? -1)
            }
            print("Huecos [\(oclusion.rawValue)]: " + fila.joined(separator: "; "))
        }
    }
    #endif

    // lp> actualizar-guias
    /// Rehace los segmentos del modo debug si cambió algo de lo que
    /// dependen. Como `actualizarPiezaSiCambio`: se llama en cada frame y
    /// solo trabaja cuando la clave cambia.
    private func actualizarGuiasSiCambio() {
        let clave = ClaveGuias(inversion: claveInversion, capas: estado.capasDebug)
        guard clave != guiasDibujadas else { return }
        guiasDibujadas = clave
        let t = transformacionActual()
        var guias = Guias(guias: escena.guias, homografia: t.global)
        guias.homografiaDe = t.homografia(en:)
        lineas.actualizar(guias.segmentos(capas: clave.capas))
    }
    // lp< actualizar-guias

    /// Si la interfaz cambió la estrategia, `s` o τ, vuelve a invertir las
    /// distancias, recalcula las paredes y sube todo a la GPU.
    ///
    /// Se llama en cada frame, pero solo trabaja cuando los parámetros
    /// cambiaron: comparar dos structs pequeños es casi gratis, y así no
    /// hace falta que la interfaz avise. Mientras se arrastra el slider sí
    /// recalcula en cada frame, porque cada frame trae un `s` distinto.
    private func actualizarPiezaSiCambio() {
        guard estado.parametros != parametrosDibujados || estado.umbralPared != umbralDibujado else { return }
        parametrosDibujados = estado.parametros
        umbralDibujado = estado.umbralPared
        geometria = GeometriaPieza.calcular(rayos: rayos, origen: escena.camaraC.posicion, adelante: adelanteC,
                                            distancias: fotosLeidas.distancia, ids: fotosLeidas.id,
                                            parametros: parametrosDibujados, pivotes: pivotes)
        paredes = Paredes.calcular(distancias: geometria.distancias, ids: fotosLeidas.id,
                                   n: fotos.tamaño, umbral: umbralDibujado)
        pieza.actualizar(geometria, paredes: paredes)
        estado.porcentajeRecortados = geometria.porcentajeRecortados
        estado.porcentajeParedes = paredes.porcentaje
    }

    /// Toma las fotos desde C una sola vez, antes del primer frame.
    ///
    /// La escena y C no cambian, así que repetirlas en cada frame sería
    /// trabajo perdido. Usa un command buffer propio y espera a que la GPU
    /// termine (`waitUntilCompleted`): así, al volver, las texturas ya tienen
    /// los datos y la CPU las puede leer. Esperar bloquea el hilo, pero pasa
    /// una vez al arrancar y la pasada es pequeña.
    ///
    /// Es `static` para poder llamarla dentro de `init` antes de
    /// `super.init()`, cuando todavía no se puede usar `self`.
    private static func tomarFotos(commandQueue: MTLCommandQueue, pasada: PasadaFotos,
                                   escena: Escena, fotos: FotosC) -> FotosLeidas {
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            fatalError("No se pudo crear el command buffer de las fotos")
        }
        commandBuffer.label = "Fotos C (arranque)"
        pasada.tomar(escena: escena, fotos: fotos, commandBuffer: commandBuffer)
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        return fotos.leer()
    }

    func mtkView(
        _ view: MTKView,
        drawableSizeWillChange size: CGSize
    ) {
        guard size.height > 0 else { return }   // ventana minimizada: alto 0, evitar dividir por 0
        aspect = Float(size.width / size.height)
    }

    func draw(
        in view: MTKView
    ) {
        // Antes de pedir el render pass: ahí se lee el color de borrado.
        view.clearColor = verHuecos ? Self.fondoHuecos : fondoNormal
        if estado.pedidoHuecos != huecosAtendidos {
            huecosAtendidos = estado.pedidoHuecos
            estado.huecos = MedicionHuecos(porcentaje: medirHuecos(), theta: estado.thetaConSigno)
        }

        guard let drawable = view.currentDrawable,
            let descriptor = view.currentRenderPassDescriptor,
            let commandBuffer = commandQueue.makeCommandBuffer()
        else {
            return
        }

        #if DEBUG
        // Solo para verlas en la captura de GPU (ver `fotosEnCadaFrame`).
        // Un command buffer admite un encoder abierto a la vez, así que el
        // del visor se abre después.
        if fotosEnCadaFrame {
            pasadaFotos.tomar(escena: escena, fotos: fotos, commandBuffer: commandBuffer)
        }
        #endif

        guard let encoder = commandBuffer.makeRenderCommandEncoder(
            descriptor: descriptor
        ) else {
            return
        }
        encoder.label = "Visor"

        let camaraVisor = estado.camaraVisor
        let viewProjection = camaraVisor.matrizProyeccion(aspect: aspect)
            * camaraVisor.matrizVista()
        
        var scene = SceneUniforms(
            lightPosition: escena.luz,
            cameraPosition: camaraVisor.posicion
        )
        encoder
            .setFragmentBytes(
                &scene,
                length: MemoryLayout<SceneUniforms>.stride,
                index: 2
            )
        
        encoder.setDepthStencilState(depthState)

        // También en modo escena: el panel muestra los datos de la inversión.
        actualizarPiezaSiCambio()

        switch estado.modo {
        case .pieza:
            encoder.setRenderPipelineState(pipelinePieza)
            let interruptores = PiezaUniforms(resaltarParedes: estado.resaltarParedes ? 1 : 0,
                                              marcarTraseras: estado.marcarTraseras ? 1 : 0,
                                              usarMipmaps: estado.mipmapsFoto ? 1 : 0)
            pieza.dibujar(encoder: encoder, viewProjection: viewProjection, colorFoto: fotos.color,
                          interruptores: interruptores)
        case .malla:
            malla.dibujar(encoder: encoder, escena: escena,
                          homografiaDe: { [t = transformacionActual()] objeto in t.homografia(de: objeto.id) },
                          vistaProyeccion: viewProjection,
                          visibilidad: visibilidadActual(), opciones: estado.opcionesMalla)
        case .escena:
            encoder.setRenderPipelineState(pipelineState)
            escena.dibujarObjetos(encoder: encoder, viewProjection: viewProjection)
        }

        actualizarMedidorSiCambio()

        // Las guías van encima de todo (sin profundidad), antes de las
        // miniaturas para no taparlas.
        actualizarGuiasSiCambio()
        lineas.dibujar(encoder: encoder, vistaProyeccion: viewProjection)

        // Al final, porque cambia el viewport del encoder.
        if estado.mostrarFotos {
            let escala = view.bounds.width > 0 ? view.drawableSize.width / view.bounds.width : 1
            miniaturas.dibujar(encoder: encoder, fotos: fotos, rango: rangoDistancias,
                               escala: escala, altoPixeles: view.drawableSize.height)
        }

        encoder
            .endEncoding()
        commandBuffer
            .present(
                drawable
            )
        commandBuffer
            .commit()
    }
    
    // lp> medir-huecos
    /// Si se ven los huecos en el visor ahora.
    private var verHuecos: Bool { estado.modo == .malla && estado.opcionesMalla.verHuecos }

    /// Qué ve C, para el filtro de visibilidad de la malla: la foto
    /// combinada y, con capas por objeto (solo con oclusión original), la
    /// de cada objeto.
    private func visibilidadActual(_ opciones: OpcionesMalla? = nil) -> VisibilidadC {
        let opciones = opciones ?? estado.opcionesMalla
        guard opciones.capasPorObjeto && opciones.oclusion == .original else {
            return VisibilidadC(distancia: fotos.distancia, rango: rangoDistancias)
        }
        let capas = capasPorObjeto
        return VisibilidadC(distancia: fotos.distancia, rango: capas.rango, capas: capas.distancias)
    }

    /// Las fotos de cada objeto solo (R32). `lazy`: se toman la primera vez
    /// que se encienden las capas.
    private lazy var capasPorObjeto: CapasPorObjeto = {
        let capas = CapasPorObjeto(device: device, commandQueue: commandQueue, pasada: pasadaFotos,
                                   escena: escena, rangoCombinada: rangoDistancias)
        #if DEBUG
        print(String(format: "Capas por objeto: %d fotos, %.0f MB de GPU, %.0f ms; rango %.3f…%.3f (combinada %.3f…%.3f)",
                     capas.distancias.count, capas.megabytes, capas.milisegundos, capas.rango.lowerBound,
                     capas.rango.upperBound, rangoDistancias.lowerBound, rangoDistancias.upperBound))
        #endif
        return capas
    }()

    /// La malla para medir: una sola muestra (sin MSAA, para que no haya
    /// bordes mezclados que no son ni magenta ni fondo) y RGBA en vez del
    /// BGRA de la pantalla, para leer los bytes en orden.
    private lazy var mallaMedicion = PiezaMalla(device: device, library: library, formatoColor: .rgba8Unorm,
                                                formatoProfundidad: .depth32Float, muestras: 1)

    /// "Medir huecos" (R31.3): dibuja lo que ve el visor ahora, con "Ver
    /// huecos" encendido, en una imagen de 512 de alto fuera de pantalla, y
    /// cuenta el magenta. Es puntual (botón), no de cada cuadro: espera a la
    /// GPU (`waitUntilCompleted`) y lee la imagen en la CPU.
    func medirHuecos() -> Float? {
        guard estado.modo == .malla else { return nil }
        return medirHuecos(visor: estado.camaraVisor, opciones: estado.opcionesMalla)
    }

    /// La medición con cualquier visor y opciones (la usa también la consola
    /// de Debug, que barre θ).
    func medirHuecos(visor: Camara, opciones: OpcionesMalla) -> Float? {
        let alto = 512, ancho = max(1, Int((Float(alto) * aspect).rounded()))
        func textura(_ formato: MTLPixelFormat, _ almacen: MTLStorageMode) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: formato, width: ancho, height: alto,
                                                             mipmapped: false)
            d.usage = [.renderTarget]
            d.storageMode = almacen
            return device.makeTexture(descriptor: d)!
        }
        let color = textura(.rgba8Unorm, .shared), profundidad = textura(.depth32Float, .private)
        let pasada = MTLRenderPassDescriptor()
        pasada.colorAttachments[0].texture = color
        pasada.colorAttachments[0].loadAction = .clear
        pasada.colorAttachments[0].clearColor = Self.fondoHuecos
        pasada.colorAttachments[0].storeAction = .store
        pasada.depthAttachment.texture = profundidad
        pasada.depthAttachment.loadAction = .clear
        pasada.depthAttachment.clearDepth = 1
        pasada.depthAttachment.storeAction = .dontCare

        let commandBuffer = commandQueue.makeCommandBuffer()!
        commandBuffer.label = "Medir huecos"
        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pasada)!
        var opciones = opciones
        opciones.verHuecos = true
        mallaMedicion.dibujar(encoder: encoder, escena: escena,
                              homografiaDe: { [t = transformacionActual()] objeto in t.homografia(de: objeto.id) },
                              vistaProyeccion: visor.matrizProyeccion(aspect: aspect) * visor.matrizVista(),
                              visibilidad: visibilidadActual(opciones), opciones: opciones)
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let f = Self.fondoHuecos
        let fondo = SIMD4<UInt8>(UInt8((f.red * 255).rounded()), UInt8((f.green * 255).rounded()),
                                 UInt8((f.blue * 255).rounded()), 255)
        return Huecos.porcentaje(FotosC.copiar(color, como: SIMD4<UInt8>.self), fondo: fondo)
    }
    // lp< medir-huecos

    /// Traduce un gesto a la cámara del visor. Las sensibilidades viven aquí
    /// y no en VistaMetal, que solo sabe de dispositivos.
    func aplicar(_ gesto: GestoCamara) {
        // Un gesto deja la ventana de la cabeza (R29): orbitar o desplazar
        // con ella puesta mezclaría dos cámaras. Si la cabeza sigue, el
        // próximo cuadro la vuelve a poner desde donde dejó el gesto.
        estado.camaraVisor.ventana = nil
        switch gesto {
        case let .orbitar(dx, dy):
            let radianesPorPunto: Float = 0.01
            estado.camaraVisor.orbitar(yaw: -Float(dx) * radianesPorPunto,
                                       pitch: Float(dy) * radianesPorPunto)
        case let .desplazar(dx, dy):
            // Proporcional a la distancia al objetivo: lejos un punto de
            // pantalla cubre más mundo, así se siente igual a cualquier zoom.
            let camara = estado.camaraVisor
            let unidadesPorPunto = simd_distance(camara.posicion, camara.objetivo) * 0.0015
            // Se "agarra" la escena: arrastrar a la derecha la lleva a la
            // derecha (la cámara va a la izquierda); Y de pantalla va hacia abajo.
            estado.camaraVisor.desplazar(derecha: -Float(dx) * unidadesPorPunto,
                                         arriba: Float(dy) * unidadesPorPunto)
        case let .zoom(magnificacion):
            // Distancia a P (no al origen): no tan cerca que se entre en la
            // pieza, y dentro del far plane (20).
            estado.camaraVisor.acercar(magnificacion: Float(magnificacion), radio: 1.5...15)
        }
    }
}

/// Lo que define G0 → G1: la estrategia y sus factores, el pivote y los `s`
/// propios de algunos objetos.
private struct ClaveInversion: Equatable {
    let parametros: ParametrosInversion
    let giro: Float
    let inclinacion: Float
    let sPorObjeto: [String: Float]
}

/// De qué dependen los segmentos del modo debug. Si no cambia, no se rehacen.
private struct ClaveGuias: Equatable {
    let inversion: ClaveInversion
    let capas: Set<CapaDebug>
}

/// De qué depende la curva del medidor: la inversión y el camino del visor.
private struct ClaveCurva: Equatable {
    let inversion: ClaveInversion
    let trayectoria: MedidorIlusion.Trayectoria
}

/// De qué depende una medición de la ilusión: la inversión y el visor.
private struct ClaveMedicion: Equatable {
    let inversion: ClaveInversion
    let posicion: SIMD3<Float>
    let objetivo: SIMD3<Float>
}
