//  SeguidorCabeza.swift — ReverspectiveLab
//  Sigue la cabeza de la persona con la webcam (R28): AVFoundation entrega
//  los cuadros, Vision encuentra la cara, `PoseCabeza` (núcleo) la pasa a
//  θ y φ, y el visor orbita con ellos.
//
//  Dos partes, por los hilos:
//  - `CapturaCaras` vive en una cola propia (fuera del hilo principal):
//    la sesión de captura y Vision bloquean, y no deben trabar la ventana.
//  - `SeguidorCabeza` vive en el hilo principal (MainActor): guarda el
//    estado que muestra la interfaz, filtra, calibra y avisa al visor.

import AVFoundation
import Observation
import Vision

// lp> estado-camara
/// En qué está el seguidor. Es una tabla: cada caso trae su texto y su
/// símbolo, para que la barra y el indicador no repitan `if`s.
enum EstadoCamara: Equatable {
    case apagada
    case pidiendoPermiso
    case sinPermiso
    case sinCamara
    case buscandoCara
    case siguiendo

    /// Texto corto para la píldora del indicador.
    var texto: String {
        switch self {
        case .apagada:         "cámara apagada"
        case .pidiendoPermiso: "pidiendo permiso…"
        case .sinPermiso:      "sin permiso"
        case .sinCamara:       "sin cámara"
        case .buscandoCara:    "buscando cara"
        case .siguiendo:       "siguiendo"
        }
    }

    /// SF Symbol del botón de la barra: con un problema cambia, para que el
    /// botón "lo diga" (R28.4).
    var simbolo: String {
        switch self {
        case .sinPermiso, .sinCamara: "video.slash"
        case .siguiendo:              "person.crop.circle.badge.checkmark"
        default:                      "person.crop.circle"
        }
    }

    /// Qué hacer, si hay algo que hacer. Lo muestra el indicador debajo de
    /// la píldora y la ayuda del botón.
    var ayuda: String? {
        switch self {
        case .sinPermiso:
            "Sin permiso para la cámara. Actívalo en Ajustes del Sistema → Privacidad y seguridad → Cámara → ReverspectiveLab, y vuelve a abrir la app. El trackpad sigue funcionando."
        case .sinCamara:
            "No se encontró una cámara. El trackpad sigue funcionando."
        case .buscandoCara:
            "Ponte frente a la cámara, con la cara a la vista."
        default:
            nil
        }
    }

    /// Un problema que impide seguir: el botón se apaga, pero el aviso se
    /// queda hasta el próximo intento.
    var esProblema: Bool { self == .sinPermiso || self == .sinCamara }
}
// lp< estado-camara

/// Lo que manda la captura al hilo principal en cada cuadro procesado.
nonisolated enum EventoCaptura: Sendable {
    /// No hay dispositivo de video.
    case sinCamara
    /// Un cuadro procesado: la pose de la cara más grande, o `nil` si no
    /// hay cara; `tiempo` en segundos (el reloj de la captura).
    case cuadro(pose: PoseCabeza?, tiempo: Double)
}

// lp> seguidor-cabeza
/// El seguidor del lado de la interfaz. `@Observable`: la barra y el
/// indicador se redibujan solos cuando cambia `estado`.
@Observable
final class SeguidorCabeza {
    /// En qué está, para la interfaz.
    private(set) var estado: EstadoCamara = .apagada
    /// Los últimos ángulos de la cabeza, ya filtrados y relativos al
    /// centro (grados): (θ, φ). `nil` sin cara.
    private(set) var angulos: SIMD2<Double>?

    /// Se llama en el hilo principal con (θ, φ) en grados cada vez que hay
    /// una pose nueva. Lo conecta `EstadoVisor` para mover el visor.
    @ObservationIgnored var alMoverse: ((SIMD2<Double>) -> Void)?
    /// Se llama si no se puede seguir (sin cámara o sin permiso), para que
    /// el interruptor vuelva a apagado.
    @ObservationIgnored var alFallar: (() -> Void)?

    @ObservationIgnored private var captura: CapturaCaras?
    @ObservationIgnored private var filtroTheta = FiltroUnEuro()
    @ObservationIgnored private var filtroPhi = FiltroUnEuro()
    @ObservationIgnored private var calibracion = CalibracionCabeza()
    /// Los ángulos absolutos ya filtrados (antes de calibrar), para que
    /// "Centrar" tome justo esos como cero.
    @ObservationIgnored private var ultimaPose: PoseCabeza?
    /// Centrar solo con la primera cara de cada encendido: así el visor
    /// arranca en θ = 0 aunque la persona no esté enfrente de la webcam.
    @ObservationIgnored private var centrarAlEncontrar = false
    /// Para ignorar los cuadros que llegan de una captura ya detenida.
    @ObservationIgnored private var generacion = 0

    /// Empieza a seguir. Primero el permiso: si no está decidido se pide
    /// (macOS muestra su diálogo) y se sigue cuando llega la respuesta.
    func empezar() {
        guard captura == nil else { return }
        generacion += 1
        let esta = generacion
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            arrancarCaptura()
        case .notDetermined:
            estado = .pidiendoPermiso
            Task {
                // `requestAccess` async: vuelve aquí, en el hilo principal.
                let concedido = await AVCaptureDevice.requestAccess(for: .video)
                // Si mientras tanto se apagó el interruptor, no arrancar.
                guard esta == self.generacion, self.estado == .pidiendoPermiso else { return }
                if concedido { self.arrancarCaptura() } else { self.fallar(.sinPermiso) }
            }
        default:
            // .denied o .restricted (control parental, MDM): no se puede pedir de nuevo.
            fallar(.sinPermiso)
        }
    }

    /// Deja de seguir y apaga la cámara (se apaga la luz verde). Un aviso de
    /// problema se conserva: es información para la persona.
    func detener() {
        generacion += 1
        captura?.detener()
        captura = nil
        angulos = nil
        ultimaPose = nil
        if !estado.esProblema { estado = .apagada }
    }

    /// "Centrar": la posición actual de la cabeza pasa a ser θ = φ = 0.
    func centrar() {
        guard let pose = ultimaPose else { return }
        calibracion.centrar(en: pose)
        publicar()
    }

    private func arrancarCaptura() {
        estado = .buscandoCara
        filtroTheta.reiniciar()
        filtroPhi.reiniciar()
        centrarAlEncontrar = true
        let esta = generacion
        // La captura llama desde su cola; se salta al hilo principal para
        // tocar el estado. `[weak self]`: si el seguidor desaparece, nada.
        let captura = CapturaCaras { [weak self] evento in
            DispatchQueue.main.async {
                guard let self, esta == self.generacion else { return }
                self.recibir(evento)
            }
        }
        self.captura = captura
        captura.empezar()
    }

    /// Un evento de la captura, ya en el hilo principal.
    private func recibir(_ evento: EventoCaptura) {
        switch evento {
        case .sinCamara:
            fallar(.sinCamara)
        case .cuadro(nil, _):
            // Sin cara: el visor se queda donde está (y el trackpad vuelve a
            // mandar). Al volver la cara, el filtro empieza de cero.
            estado = .buscandoCara
            angulos = nil
            filtroTheta.reiniciar()
            filtroPhi.reiniciar()
        case .cuadro(let pose?, let tiempo):
            var filtrada = pose
            filtrada.theta = filtroTheta.filtrar(pose.theta, en: tiempo)
            filtrada.phi = filtroPhi.filtrar(pose.phi, en: tiempo)
            ultimaPose = filtrada
            if centrarAlEncontrar {
                calibracion.centrar(en: filtrada)
                centrarAlEncontrar = false
            }
            estado = .siguiendo
            publicar()
        }
    }

    /// Calcula los ángulos relativos al centro y se los pasa al visor.
    private func publicar() {
        guard let pose = ultimaPose else { return }
        let relativos = calibracion.relativos(pose)
        angulos = relativos
        alMoverse?(relativos)
    }

    private func fallar(_ problema: EstadoCamara) {
        detener()
        estado = problema
        alFallar?()
    }
}
// lp< seguidor-cabeza

// lp> captura-caras
/// La sesión de captura y la detección de caras, fuera del hilo principal.
///
/// `nonisolated`: el proyecto aísla todo en el MainActor por defecto, y
/// esta clase trabaja en su propia cola. `@unchecked Sendable`: la sesión y
/// el estado solo se tocan desde `cola` (la serie de cuadros también llega
/// ahí), así que no hay carreras aunque el compilador no lo pueda probar.
nonisolated final class CapturaCaras: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    /// A lo más 30 cuadros por segundo a Vision: más no se nota en el visor
    /// y gasta batería.
    static let intervaloMinimo = 1.0 / 30

    private let sesion = AVCaptureSession()
    private let cola = DispatchQueue(label: "seguidor-cabeza", qos: .userInitiated)
    private let alEvento: @Sendable (EventoCaptura) -> Void
    /// Instante del último cuadro procesado (solo en `cola`).
    private var ultimoTiempo = -Double.infinity
    /// Lo que se sabe de la webcam; el aspecto y el espejo se leen de los
    /// cuadros y de la conexión (macOS no da la apertura: queda la típica).
    private var optica = OpticaWebcam()

    init(alEvento: @escaping @Sendable (EventoCaptura) -> Void) {
        self.alEvento = alEvento
    }

    /// Configura y arranca la sesión en la cola: `startRunning` bloquea.
    func empezar() {
        cola.async { [self] in
            guard let dispositivo = AVCaptureDevice.default(for: .video),
                  let entrada = try? AVCaptureDeviceInput(device: dispositivo),
                  sesion.canAddInput(entrada) else {
                alEvento(.sinCamara)
                return
            }
            let salida = AVCaptureVideoDataOutput()
            // Si Vision se atrasa, se botan cuadros en vez de acumularlos.
            salida.alwaysDiscardsLateVideoFrames = true
            salida.setSampleBufferDelegate(self, queue: cola)

            sesion.beginConfiguration()
            // 640 × 480 alcanza para una cara a un metro y es barato.
            if sesion.canSetSessionPreset(.vga640x480) { sesion.sessionPreset = .vga640x480 }
            sesion.addInput(entrada)
            if sesion.canAddOutput(salida) { sesion.addOutput(salida) }
            sesion.commitConfiguration()

            // Espejo: se lee, no se cambia. `PoseCabeza` necesita saberlo
            // para que tu derecha sea θ > 0 (ver `OpticaWebcam.espejada`).
            optica.espejada = salida.connection(with: .video)?.isVideoMirrored ?? false
            sesion.startRunning()
        }
    }

    /// Detiene la sesión en la cola (también bloquea).
    func detener() {
        cola.async { [self] in
            if sesion.isRunning { sesion.stopRunning() }
        }
    }

    /// Un cuadro de la webcam (en `cola`): la cara más grande → pose.
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let tiempo = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        guard tiempo - ultimoTiempo >= Self.intervaloMinimo * 0.9,   // margen por el jitter del reloj
              let imagen = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        ultimoTiempo = tiempo

        let ancho = CVPixelBufferGetWidth(imagen), alto = CVPixelBufferGetHeight(imagen)
        if alto > 0 { optica.aspecto = Double(ancho) / Double(alto) }
        optica.espejada = connection.isVideoMirrored

        let pedido = VNDetectFaceRectanglesRequest()
        let manejador = VNImageRequestHandler(cvPixelBuffer: imagen, orientation: .up)
        try? manejador.perform([pedido])

        // La cara más grande es la de quien está más cerca: la persona que mira.
        let cara = (pedido.results ?? []).max {
            $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height
        }
        let pose = cara.flatMap { observacion -> PoseCabeza? in
            let r = observacion.boundingBox   // normalizado, origen abajo a la izquierda
            return PoseCabeza.estimar(cara: RectanguloCara(x: r.minX, y: r.minY,
                                                            ancho: r.width, alto: r.height),
                                      optica: optica)
        }
        alEvento(.cuadro(pose: pose, tiempo: tiempo))
    }
}
// lp< captura-caras
