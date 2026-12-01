//  EstadoVisor.swift — ReverspectiveLab
//  El estado que comparten la interfaz (SwiftUI) y el Renderer (Metal):
//  la interfaz lo cambia con los controles y el Renderer lo lee en cada
//  frame. El Renderer también escribe aquí los datos que la interfaz muestra.

import Foundation
import Observation
import simd

/// Qué se ve en el visor.
enum ModoVista {
    /// La escena 3D de verdad, con Blinn-Phong.
    case escena
    /// La pieza invertida, con la foto de color pegada (T0 → T1).
    case pieza
    /// La malla original transformada por la homografía (G0 → G1, v0.4).
    case malla

    // lp> signo-cabeza
    /// Hacia dónde mueve la cabeza al visor en esta vista (R29): `+1`, al
    /// mismo lado; `−1`, al contrario.
    ///
    /// Lo que se busca es que la persona vea lo que esperaría de la escena
    /// de verdad: a la izquierda de un pasillo, el muro izquierdo se ve más
    /// chico (de canto). En la escena (G0) eso pasa moviendo el visor con la
    /// cabeza. En la pieza (G1) la profundidad está al revés, así que el
    /// visor va al lado contrario. Es una tabla: una vista nueva es un caso.
    var signoCabeza: Float {
        switch self {
        case .escena:        1
        case .pieza, .malla: -1
        }
    }
    // lp< signo-cabeza
}

/// Una medición de "Medir huecos" (R31): el % de la pieza en pantalla
/// que es hueco (`nil` si no había pieza) y el θ del visor en ese momento.
struct MedicionHuecos {
    let porcentaje: Float?
    let theta: Float?
}

/// `@Observable` hace que SwiftUI se entere sola de los cambios: cada vista
/// que lee una propiedad se vuelve a dibujar cuando esa propiedad cambia.
/// No hace falta `@Published` ni avisar a mano.
@Observable
final class EstadoVisor {

    // MARK: Lo que cambia la interfaz

    /// La escena activa. Cambiarla recrea la vista Metal y su Renderer (ver
    /// `ContentView`): fotos, pivotes y autoprueba nuevas.
    var escena: CatalogoEscenas
    /// `true` mientras se arma una escena nueva, para mostrar el aviso.
    var cargandoEscena = false
    var modo: ModoVista = .escena
    /// Estrategia, `s` y espacio. El Renderer recalcula la pieza cuando
    /// cambian. El espacio arranca en 1/z (conserva los planos) y ya no está
    /// en el panel: la comparación con "distancia" queda con
    /// `--espacio Distancia`.
    var parametros = ParametrosInversion(espacio: .inversoProfundidad)
    /// Dibujar las tres fotos de C en una esquina del visor. Apagado por
    /// defecto: tapan parte de la pieza, justo donde está la ilusión.
    var mostrarFotos = false
    /// τ: diferencia relativa de d' a partir de la cual un triángulo es
    /// pared. El Renderer recalcula las paredes cuando cambia.
    var umbralPared: Float = 0.08
    /// Teñir de rojo las paredes.
    var resaltarParedes = false
    /// Teñir de azul las caras que el visor ve por detrás.
    var marcarTraseras = false
    /// Interruptores de la vista malla (corrección q, solo lo que ve C,
    /// oclusión, huecos y capas).
    var opcionesMalla = OpcionesMalla() {
        didSet {
            // Las capas solo con oclusión original (R32.4): con la física,
            // lo escondido quedaría delante de lo que C ve.
            if opcionesMalla.oclusion == .fisica && opcionesMalla.capasPorObjeto {
                opcionesMalla.capasPorObjeto = false
            }
        }
    }
    /// Giro del plano pivote alrededor del eje vertical de C, en grados.
    /// Solo en la vista malla: la estrategia global usa el plano frontal (0).
    var pivoteGiro: Float = 0
    /// Inclinación del plano pivote alrededor del eje horizontal de C, en
    /// grados.
    var pivoteInclinacion: Float = 0
    /// Leer la foto de color con mipmaps en la vista Pieza (foto) (R19).
    var mipmapsFoto = true
    /// Un `s` de relieve propio para algunos objetos, por nombre (R26.5):
    /// por ejemplo `["piso": -1]` deja el piso como está mientras el resto
    /// se invierte. Viene de `--s-objeto piso=-1,pared=0`.
    var sPorObjeto: [String: Float] = [:]
    /// Pedidos de "Medir huecos" (R31): el botón suma uno y el Renderer
    /// mide en el próximo cuadro, con la cámara de ese momento.
    var pedidoHuecos = 0
    /// La última medición de huecos y dónde se hizo.
    var huecos: MedicionHuecos?
    /// Capas encendidas del modo debug (R18).
    var capasDebug: Set<CapaDebug> = CapaDebug.porDefecto
    /// La cámara del visor. La mueven los gestos y los botones; orbita
    /// alrededor de P (ver `preparar`).
    var camaraVisor = Camara(posicion: [0, 0, 5], objetivo: [0, 0, 0])

    // lp> seguir-cabeza-estado
    // MARK: Seguir la cabeza (R28)

    /// Orbitar el visor con la cabeza (webcam). Encenderlo pide el permiso
    /// de la cámara la primera vez. Si no hay cámara o no hay permiso, vuelve
    /// solo a `false` y `estadoCamara` dice por qué. La ventana del
    /// experimento (R27) lo lee para anotar `fuente = cabeza`.
    var seguirCabeza = false {
        didSet {
            guard seguirCabeza != oldValue else { return }
            if seguirCabeza {
                seguidor.empezar()
            } else {
                seguidor.detener()
                reiniciarOrbita()      // de la ventana a la órbita, sin saltos raros
            }
        }
    }
    /// Invertir el movimiento en la pieza (`ModoVista.signoCabeza`). Se puede
    /// apagar con `--cabeza-sin-invertir`, para comparar las dos opciones en
    /// la prueba con personas.
    var invertirCabezaEnPieza = true
    /// Cómo se mueve el visor, y por tanto por dónde barre el medidor: con
    /// la cabeza, paralelo a la pieza; con el trackpad, en órbita.
    var trayectoria: MedidorIlusion.Trayectoria { seguirCabeza ? .traslacion : .orbita }
    /// La webcam y la detección de la cara. Es `@Observable`: quien lee
    /// `estadoCamara` se entera de sus cambios.
    @ObservationIgnored let seguidor = SeguidorCabeza()
    /// En qué está la cámara, para la barra y el indicador.
    var estadoCamara: EstadoCamara { seguidor.estado }

    // lp> trasladar-con-cabeza
    /// Mueve el visor con la cabeza (R29): paralelo a la pieza, sin girar.
    /// La pantalla es una ventana perpendicular al eje de C que pasa por P,
    /// y el ojo se corre sobre ella lo que hace falta para ver P con los
    /// ángulos de la cabeza (ganancia 1), al lado que dice la vista
    /// (`ModoVista.signoCabeza`).
    ///
    /// La profundidad es la que tenga el visor ahora (el zoom sigue
    /// mandando), medida sobre el eje de C, que no cambia al trasladarse.
    func trasladarA(theta: Float, phi: Float) {
        guard let c = camaraC else { return }
        let ejeC = simd_normalize(c.posicion - puntoP)
        let profundidad = max(simd_dot(camaraVisor.posicion - puntoP, ejeC), 0.5)
        let signo = invertirCabezaEnPieza ? modo.signoCabeza : 1
        let ventana = Ventana.frente(a: Camara(posicion: c.posicion, objetivo: puntoP, fovGrados: c.fovGrados),
                                     centro: puntoP, profundidad: profundidad)
        camaraVisor.mirarPor(ventana, profundidad: profundidad,
                             x: signo * profundidad * tan(theta * .pi / 180),
                             y: signo * profundidad * tan(phi * .pi / 180))
    }
    // lp< trasladar-con-cabeza

    /// Conecta el seguidor con el visor: cada pose nueva lo traslada, y un
    /// fallo apaga el interruptor.
    private func conectarSeguidor() {
        seguidor.alMoverse = { [weak self] angulos in
            self?.trasladarA(theta: Float(angulos.x), phi: Float(angulos.y))
        }
        seguidor.alFallar = { [weak self] in self?.seguirCabeza = false }
    }
    // lp< seguir-cabeza-estado

    // MARK: Lo que escribe el Renderer

    /// La cámara de las fotos. `nil` hasta que el Renderer llama a `preparar`.
    private(set) var camaraC: Camara?
    /// El centro de la pieza visto desde C (ver `Camara.puntoP`).
    private(set) var puntoP: SIMD3<Float> = .zero
    private(set) var pivotes: PivotesPorEspacio?
    /// Nombre de cada objeto por su ID, para mostrar los pivotes.
    private(set) var nombresObjetos: [UInt16: String] = [:]
    /// % de píxeles válidos recortados en la inversión actual.
    var porcentajeRecortados: Float = 0
    /// % de triángulos válidos que son pared.
    var porcentajeParedes: Float = 0
    /// Umbral del medidor de ilusión, en grados de ángulo visual: a partir
    /// de cuánto error se considera rota la ilusión. Es una hipótesis; la
    /// pregunta de investigación es calibrarlo con personas.
    var umbralIlusion: Float = 1
    /// La medición del medidor para el visor actual (R21), o `nil` mientras
    /// se calcula la primera.
    var medicion: MedicionIlusion?
    /// El barrido de θ = −30…30° con la homografía actual, para la curva y
    /// para θ_max.
    var curvaIlusion: [MedicionIlusion] = []

    /// Resultado de la autoprueba de arranque (vacío en Release).
    var autoprueba: [Chequeo] = []

    /// - Parameter argumentos: los de lanzamiento; de ahí sale la escena
    ///   inicial (`--escena`). El resto se aplica en `aplicarArgumentos`.
    init(argumentos: [String] = ProcessInfo.processInfo.arguments) {
        self.escena = CatalogoEscenas.desdeArgumentos(argumentos)
        self.argumentos = argumentos
        conectarSeguidor()
    }

    /// Los argumentos de lanzamiento, que se aplican una sola vez (con la
    /// primera escena; cambiar de escena no vuelve a orbitar, por ejemplo).
    private var argumentos: [String]?

    /// Lo llama el Renderer al arrancar, cuando ya conoce C y los pivotes.
    /// Deja el visor en C mirando a P, para que el primer cuadro se vea
    /// igual que antes y orbitar sea girar alrededor de la pieza.
    func preparar(camaraC: Camara, pivotes: PivotesPorEspacio, nombresObjetos: [UInt16: String]) {
        self.camaraC = camaraC
        self.pivotes = pivotes
        self.nombresObjetos = nombresObjetos
        // P usa el pivote en distancia en los dos espacios: así el centro de
        // la órbita y θ no saltan al cambiar de espacio.
        self.puntoP = camaraC.puntoP(distancia: pivotes.distancia.global)
        // Lo medido era de la escena anterior.
        medicion = nil
        curvaIlusion = []
        irAC()
        if let argumentos {
            aplicarArgumentos(argumentos)
            self.argumentos = nil
        }
        cargandoEscena = false
    }

    /// Pose inicial pedida al lanzar la app, para que las capturas de la
    /// bitácora y del PDF se puedan repetir exactas:
    /// - `--vista pieza`: arranca mostrando la pieza (la malla);
    ///   `--vista foto`: la pieza de la foto pegada (v0.3), que ya no está en
    ///   el panel;
    /// - `--sin-correccion-q`, `--sin-visibilidad`, `--sin-mipmaps`: apagan
    ///   las demostraciones de v0.4 que salieron del panel;
    /// - `--s 0.5`: arranca con ese `s` (de −1 a 1);
    /// - `--debug todo`: arranca con todas las capas del modo debug;
    /// - `--fotos`: arranca mostrando las fotos de C;
    /// - `--estrategia "Por objeto"`: arranca con esa estrategia (el texto
    ///   de `Estrategia`);
    /// - `--s-objeto piso=-1,pared=0`: un `s` propio para esos objetos;
    /// - `--orbita 10`: arranca orbitado 10° alrededor de P, en horizontal
    ///   (θ = 10°);
    /// - `--espacio 1/z`: arranca invirtiendo en 1/z (el texto de
    ///   `EspacioInversion`);
    /// - `--oclusion original`: arranca con la oclusión original (R30);
    /// - `--huecos`: arranca con "Ver huecos" (R31);
    /// - `--capas`: arranca con capas por objeto (R32; necesita
    ///   `--oclusion original`, si no se apaga sola);
    /// - `--seguir-cabeza`: arranca siguiendo la cabeza con la webcam (R28);
    /// - `--cabeza-sin-invertir`: la cabeza mueve el visor al mismo lado
    ///   también en la pieza (R29), para comparar;
    /// - `--cabeza-simulada 10`: pone el visor donde lo dejaría una cabeza
    ///   a θ = 10°, sin cámara (para capturas y para revisar el signo).
    /// Se llama después de `preparar`, que deja el visor en C.
    private func aplicarArgumentos(_ argumentos: [String]) {
        func valor(_ nombre: String) -> String? {
            guard let i = argumentos.firstIndex(of: nombre), i + 1 < argumentos.count else { return nil }
            return argumentos[i + 1]
        }
        switch valor("--vista") {
        case "pieza", "malla": modo = .malla
        case "foto": modo = .pieza          // la pieza de v0.3 (foto pegada), fuera del panel desde v0.5
        default: break
        }
        // Las demostraciones de v0.4 que salieron del panel en v0.5 (R24).
        if argumentos.contains("--sin-correccion-q") { opcionesMalla.correccionQ = false }
        if argumentos.contains("--sin-visibilidad") { opcionesMalla.soloLoQueVeC = false }
        if let o = valor("--oclusion"), let oclusion = Oclusion.allCases.first(where: {
            $0.rawValue.folding(options: .diacriticInsensitive, locale: nil).lowercased() == o.lowercased()
        }) {
            opcionesMalla.oclusion = oclusion
        }
        if argumentos.contains("--huecos") { opcionesMalla.verHuecos = true }
        if argumentos.contains("--capas") { opcionesMalla.capasPorObjeto = true }
        if argumentos.contains("--sin-mipmaps") { mipmapsFoto = false }
        if let s = valor("--s").flatMap(Float.init) { parametros.s = min(max(s, -1), 1) }
        if valor("--debug") == "todo" { capasDebug = Set(CapaDebug.allCases) }
        if argumentos.contains("--fotos") { mostrarFotos = true }
        if let lista = valor("--s-objeto") {
            for par in lista.split(separator: ",") {
                let partes = par.split(separator: "=")
                if partes.count == 2, let s = Float(partes[1]) { sPorObjeto[String(partes[0])] = min(max(s, -1), 1) }
            }
        }
        if let e = valor("--estrategia").flatMap(Estrategia.init(rawValue:)) { parametros.estrategia = e }
        if let espacio = valor("--espacio").flatMap(EspacioInversion.init(rawValue:)) {
            parametros.espacio = espacio
        }
        if let grados = valor("--orbita").flatMap(Float.init) {
            camaraVisor.orbitar(yaw: grados * .pi / 180, pitch: 0)
        }
        if argumentos.contains("--cabeza-sin-invertir") { invertirCabezaEnPieza = false }
        if argumentos.contains("--seguir-cabeza") { seguirCabeza = true }
        if let grados = valor("--cabeza-simulada").flatMap(Float.init) { trasladarA(theta: grados, phi: 0) }
    }

    /// θ actual en grados, o `nil` antes de `preparar`. Se calcula al leerlo,
    /// así siempre corresponde a la cámara de ahora.
    var theta: Float? {
        guard let c = camaraC else { return nil }
        return anguloTheta(c: c.posicion, visor: camaraVisor.posicion, p: puntoP)
    }

    /// θ con signo (positivo hacia +X alrededor de P), para el indicador del
    /// visor: el signo dice hacia qué lado se movió, y se compara con el de θ′.
    var thetaConSigno: Float? {
        guard let c = camaraC else { return nil }
        return MedidorIlusion.anguloAlrededor(camaraVisor.posicion, de: c.posicion, p: puntoP)
    }

    /// Pone el visor exactamente en C, mirando a P. Desde ahí la pieza se ve
    /// idéntica a la escena (θ = 0, y también la misma distancia).
    func irAC() {
        guard let c = camaraC else { return }
        camaraVisor.ventana = nil
        camaraVisor.posicion = c.posicion
        camaraVisor.objetivo = puntoP
    }

    /// Deshace la órbita y el desplazamiento pero no el zoom: vuelve a mirar
    /// a P desde la línea de C (θ = 0), a la distancia de P donde estaba el visor.
    func reiniciarOrbita() {
        guard let c = camaraC else { return }
        let radio = simd_distance(camaraVisor.posicion, puntoP)
        camaraVisor.ventana = nil
        camaraVisor.objetivo = puntoP
        camaraVisor.posicion = puntoP + simd_normalize(c.posicion - puntoP) * radio
    }
}
