//  PoseCabeza.swift — ReverspectiveLab
//  Del rectángulo de una cara en la imagen de la webcam a dónde está la
//  cabeza frente a la pantalla, y de ahí a los ángulos θ y φ con que el
//  visor orbita alrededor de P (R28).
//
//  Es matemática pura (sin AVFoundation ni Vision) para poder probarla con
//  `swift test`: quien captura (`Input/SeguidorCabeza.swift`) solo entrega
//  el rectángulo.
//
//  Ejes de la pantalla (los mismos que el mundo de la escena visto desde C):
//    x hacia la derecha **del observador** (la persona frente a la pantalla),
//    y hacia arriba,
//    z de la pantalla hacia el observador.
//  Con esos ejes, θ = atan2(x, z) es positivo cuando la persona se mueve a
//  SU derecha, igual que θ en la app (`MedidorIlusion.anguloAlrededor`:
//  positivo hacia +X alrededor de P, con C en +Z mirando a −Z). Así, mover
//  la cabeza a tu derecha orbita el visor a la derecha.

import Foundation
import simd

// lp> rectangulo-cara
/// El rectángulo de una cara en coordenadas normalizadas de la imagen, con
/// la convención de Vision: de 0 a 1 en cada eje y el origen **abajo a la
/// izquierda** (y hacia arriba). Vision entrega `boundingBox` así.
///
/// Es un tipo propio, y no `CGRect`, para que el núcleo no dependa de
/// CoreGraphics.
nonisolated struct RectanguloCara: Equatable {
    var x: Double
    var y: Double
    var ancho: Double
    var alto: Double

    /// El centro del rectángulo, en las mismas unidades normalizadas.
    var centro: SIMD2<Double> { [x + ancho / 2, y + alto / 2] }
}
// lp< rectangulo-cara

/// Lo que hace falta saber de la webcam para pasar de la imagen al espacio.
///
/// macOS no expone la apertura de la cámara (`videoFieldOfView` solo existe
/// en iOS), así que es un parámetro con un valor típico de las webcams de
/// portátil. Si está mal, θ sale escalado (más o menos ganancia), no con
/// otro signo.
nonisolated struct OpticaWebcam: Equatable {
    /// Apertura horizontal, en grados.
    var aperturaHorizontalGrados: Double = 65
    /// Ancho / alto de la imagen (1280 × 720 → 16/9).
    var aspecto: Double = 16.0 / 9.0
    /// `true` si la imagen llega como en un espejo (la derecha de la persona
    /// a la derecha de la imagen). La imagen cruda de una cámara que mira a
    /// la persona **no** es espejo: su derecha cae a la izquierda.
    var espejada = false

    /// La focal en "anchos de imagen": a distancia z, algo de ancho a ocupa
    /// a·focal/z de la imagen. Sale de tan(apertura/2) = 0.5 / focal.
    var focal: Double { 0.5 / tan(aperturaHorizontalGrados * .pi / 360) }
}

// lp> pose-cabeza
/// Dónde está la cabeza respecto al centro de la pantalla, y con qué
/// ángulos se ve desde ahí.
nonisolated struct PoseCabeza: Equatable {
    /// Posición de la cabeza en metros, en los ejes de la pantalla (ver el
    /// encabezado del archivo).
    var posicion: SIMD3<Double>
    /// Ángulo horizontal en grados: positivo hacia la derecha del observador.
    var theta: Double
    /// Ángulo vertical (elevación) en grados: positivo hacia arriba.
    var phi: Double

    /// Distancia de la cabeza al centro de la pantalla, en metros.
    var distancia: Double { simd_length(posicion) }

    /// Ancho medio de una cara adulta (de sien a sien, lo que encierra el
    /// rectángulo de Vision), en metros. Solo afecta la distancia; los
    /// ángulos no dependen de él (ver `estimar`).
    static let anchoCaraMedio = 0.14

    /// Estima la pose a partir de la cara detectada.
    ///
    /// Modelo de cámara estenopeica (pinhole):
    /// - **Distancia:** una cara de ancho real `anchoCara` a distancia z
    ///   ocupa `anchoCara·focal/z` de la imagen; despejando,
    ///   z = anchoCara·focal / ancho. Cara más chica → más lejos.
    /// - **Desplazamiento:** el centro de la cara a `u` anchos del centro de
    ///   la imagen está a x = u·z/focal en el espacio. El eje vertical de
    ///   Vision está normalizado al alto, así que se pasa a "anchos"
    ///   dividiendo por el aspecto.
    /// - **Espejo:** sin espejo, la derecha de la persona cae a la izquierda
    ///   de la imagen, así que x de la pantalla = −x de la imagen.
    ///
    /// Los ángulos solo dependen de u/focal (z se cancela en atan2), así que
    /// el ancho de cara supuesto no los cambia; la apertura sí.
    ///
    /// - Parameters:
    ///   - cara: el rectángulo de Vision (origen abajo a la izquierda).
    ///   - optica: apertura, aspecto y espejo de la webcam.
    ///   - anchoCara: ancho real de la cara, en metros.
    ///   - alturaWebcam: cuánto está la webcam por encima del centro de la
    ///     pantalla, en metros. Con 0 se mide desde la webcam; el sesgo que
    ///     deja lo quita igual `CalibracionCabeza`.
    /// - Returns: `nil` si el rectángulo no tiene ancho.
    static func estimar(cara: RectanguloCara, optica: OpticaWebcam = OpticaWebcam(),
                        anchoCara: Double = anchoCaraMedio, alturaWebcam: Double = 0) -> PoseCabeza? {
        guard cara.ancho > 0, optica.aspecto > 0 else { return nil }
        let focal = optica.focal
        let z = anchoCara * focal / cara.ancho

        // Del centro de la imagen al centro de la cara, en anchos de imagen.
        let u = cara.centro.x - 0.5
        let v = (cara.centro.y - 0.5) / optica.aspecto
        let xImagen = u * z / focal
        let yImagen = v * z / focal

        // La imagen cruda está invertida de izquierda a derecha respecto a
        // la persona; la espejada no.
        let x = optica.espejada ? xImagen : -xImagen
        let posicion = SIMD3<Double>(x, yImagen + alturaWebcam, z)
        return PoseCabeza(posicion: posicion)
    }

    /// Arma la pose con los ángulos que corresponden a `posicion`, con la
    /// misma convención que `Camara.orbitar`: θ alrededor del eje vertical
    /// (atan2(x, z)) y φ como elevación sobre el plano horizontal.
    init(posicion: SIMD3<Double>) {
        self.posicion = posicion
        let horizontal = (posicion.x * posicion.x + posicion.z * posicion.z).squareRoot()
        theta = atan2(posicion.x, posicion.z) * 180 / .pi
        phi = atan2(posicion.y, horizontal) * 180 / .pi
    }
}
// lp< pose-cabeza

// lp> calibracion-cabeza
/// "Centrar": guarda los ángulos de una pose como el cero, para que θ y φ
/// se midan desde donde está la persona al calibrar.
///
/// Por qué hace falta: la webcam casi nunca está en el centro de la
/// pantalla (en un portátil está arriba, así que φ sale con un sesgo de
/// varios grados) y la persona no se sienta justo enfrente. Restar el cero
/// absorbe las dos cosas.
nonisolated struct CalibracionCabeza: Equatable {
    /// Los ángulos (θ, φ) que valen cero, en grados.
    var cero = SIMD2<Double>(0, 0)

    /// Toma la pose actual como θ = φ = 0.
    mutating func centrar(en pose: PoseCabeza) {
        cero = [pose.theta, pose.phi]
    }

    /// Los ángulos de `pose` relativos al cero, en grados: (θ, φ).
    func relativos(_ pose: PoseCabeza) -> SIMD2<Double> {
        SIMD2<Double>(pose.theta, pose.phi) - cero
    }
}
// lp< calibracion-cabeza
