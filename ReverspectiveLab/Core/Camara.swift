//  Camara.swift — ReverspectiveLab
//  Cámara de mira (look-at) con proyección en perspectiva.
//
//  Hay dos instancias con propósitos distintos:
//    - Cámara C (`camaraC`, creada en EscenaPrueba.crear): fija, toma las fotos de N×N (aspecto 1).
//    - Cámara del visor (Renderer.camaraVisor): se mueve, usa el aspecto de la ventana.

import simd

struct Camara {
    var posicion: SIMD3<Float>
    var objetivo: SIMD3<Float>
    var arriba = SIMD3<Float>(0, 1, 0)
    var fovGrados: Float = 45   // apertura vertical
    var cerca: Float = 0.1
    var lejos: Float = 20
    /// Si no es `nil`, la pantalla es esta ventana fija y la cámara mira a
    /// través de ella (R29, seguir la cabeza): la orientación es la de la
    /// ventana, no la de `objetivo`, y la proyección se descentra.
    var ventana: Ventana?

    func matrizVista() -> simd_float4x4 {
        guard let ventana else { return matrix4x4LookAt(eye: posicion, center: objetivo, up: arriba) }
        // Mirar perpendicular a la ventana, nunca hacia su centro: así
        // moverse en x e y traslada la vista sin rotarla.
        return matrix4x4LookAt(eye: posicion, center: posicion - ventana.normal, up: ventana.arriba)
    }

    func matrizProyeccion(aspect: Float) -> simd_float4x4 {
        guard let ventana else {
            return matrix4x4Perspective(fovYRadians: fovGrados * .pi / 180,
                                        aspect: aspect, near: cerca, far: lejos)
        }
        let b = ventana.bordes(desde: posicion, aspect: aspect, near: cerca)
        return matrix4x4Frustum(izquierda: b.izquierda, derecha: b.derecha, abajo: b.abajo, arriba: b.arriba,
                                near: cerca, far: lejos)
    }

    /// Pone la cámara a `profundidad` de la ventana, corrida `(x, y)` sobre
    /// sus ejes, mirando a través de ella. Es lo que hace el seguidor de la
    /// cabeza: una persona que camina paralela a la pantalla.
    ///
    /// `objetivo` queda en la ventana, justo enfrente del ojo: el medidor y
    /// los gestos lo leen, y así ven una cámara que mira de frente.
    mutating func mirarPor(_ ventana: Ventana, profundidad: Float, x: Float, y: Float) {
        self.ventana = ventana
        let enLaVentana = ventana.centro + ventana.derecha * x + ventana.arriba * y
        posicion = enLaVentana + ventana.normal * profundidad
        objetivo = enLaVentana
    }

    /// Gira la cámara alrededor de `objetivo` sin cambiar la distancia.
    ///
    /// Pasa `posicion - objetivo` a esféricas con Y arriba (yaw alrededor de Y,
    /// pitch = elevación sobre el plano XZ), suma los incrementos y vuelve a
    /// cartesianas. El estado es la propia `posicion`, así que cada llamada
    /// parte de donde quedó la anterior.
    mutating func orbitar(yaw dYaw: Float, pitch dPitch: Float) {
        let offset = posicion - objetivo
        let radio = simd_length(offset)
        guard radio > 0 else { return }

        let yaw = atan2(offset.x, offset.z) + dYaw
        // En ±90° la dirección de vista queda paralela a `arriba` y el look-at
        // no puede armar la base (el producto cruz da cero).
        let limite = Float.pi / 2 - 0.01
        // Por redondeo offset.y / radio puede salir 1.0000001, y asin de algo
        // fuera de [-1, 1] es NaN: la cámara desaparecería y no volvería.
        let seno = min(max(offset.y / radio, -1), 1)
        let pitch = min(max(asin(seno) + dPitch, -limite), limite)

        posicion = objetivo + radio * SIMD3<Float>(cos(pitch) * sin(yaw),
                                                   sin(pitch),
                                                   cos(pitch) * cos(yaw))
    }

    /// Acerca (magnificación > 0) o aleja (< 0) la cámara de `objetivo` sin
    /// cambiar la dirección de vista.
    ///
    /// El radio se multiplica por `exp(-magnificacion)`: así acercar y alejar
    /// la misma cantidad se cancelan, y nunca da un radio negativo.
    mutating func acercar(magnificacion: Float, radio limites: ClosedRange<Float>) {
        let offset = posicion - objetivo
        let radio = simd_length(offset)
        guard radio > 0 else { return }

        let nuevoRadio = min(max(radio * exp(-magnificacion), limites.lowerBound),
                             limites.upperBound)
        posicion = objetivo + offset * (nuevoRadio / radio)
    }

    /// Traslada cámara y objetivo juntos sobre el plano de la pantalla.
    ///
    /// Como ambos se mueven el mismo vector, ni la distancia ni la dirección
    /// de vista cambian: la profundidad queda igual. Los ejes son los mismos
    /// que arma el look-at, así que `derecha` es la derecha de la pantalla
    /// aunque se haya orbitado.
    mutating func desplazar(derecha: Float, arriba: Float) {
        let offset = objetivo - posicion
        guard simd_length(offset) > 0 else { return }

        let adelante = simd_normalize(offset)
        let ejeDerecha = simd_normalize(simd_cross(adelante, self.arriba))
        let ejeArriba = simd_cross(ejeDerecha, adelante)
        let delta = ejeDerecha * derecha + ejeArriba * arriba
        posicion += delta
        objetivo += delta
    }
}

// lp> ventana
/// Un rectángulo fijo en el mundo que hace de pantalla: el ojo mira a
/// través de él como por una ventana (R29).
///
/// Por qué: el efecto se ve mejor cuando la persona camina paralela a la
/// pieza, sin girar. Si la cámara siguiera mirando al centro (orbitar), la
/// imagen rotaría; con la ventana, el ojo se traslada y solo cambia qué
/// parte del mundo cae dentro del rectángulo (la proyección descentrada de
/// la "realidad virtual de pecera", *fish-tank VR*).
struct Ventana: Equatable {
    var centro: SIMD3<Float>
    /// Ejes de la ventana, unitarios y perpendiculares.
    var derecha: SIMD3<Float>
    var arriba: SIMD3<Float>
    /// Media altura del rectángulo; el ancho sale del aspecto del visor.
    var semiAlto: Float

    /// Hacia dónde está el ojo: la normal de la ventana que sale de ella.
    var normal: SIMD3<Float> { simd_cross(derecha, arriba) }

    /// La ventana perpendicular al eje de `camara`, centrada en `centro` y
    /// del tamaño que ve la cámara a `profundidad`: desde ahí, con el ojo
    /// centrado, la imagen es la misma que la de la cámara normal.
    static func frente(a camara: Camara, centro: SIMD3<Float>, profundidad: Float) -> Ventana {
        let adelante = simd_normalize(camara.objetivo - camara.posicion)
        let derecha = simd_normalize(simd_cross(adelante, camara.arriba))
        return Ventana(centro: centro, derecha: derecha, arriba: simd_cross(derecha, adelante),
                       semiAlto: profundidad * tan(camara.fovGrados * .pi / 360))
    }

    /// Los bordes de la imagen sobre el near plane, vistos desde `ojo`: los
    /// del rectángulo, corridos por la posición del ojo y escalados por
    /// semejanza de triángulos (near / distancia a la ventana).
    func bordes(desde ojo: SIMD3<Float>, aspect: Float, near: Float)
        -> (izquierda: Float, derecha: Float, abajo: Float, arriba: Float) {
        let r = ojo - centro
        let distancia = max(simd_dot(r, normal), 1e-3)
        let x = simd_dot(r, self.derecha), y = simd_dot(r, self.arriba)
        let k = near / distancia, semiAncho = semiAlto * aspect
        return ((-semiAncho - x) * k, (semiAncho - x) * k, (-semiAlto - y) * k, (semiAlto - y) * k)
    }
}
// lp< ventana
