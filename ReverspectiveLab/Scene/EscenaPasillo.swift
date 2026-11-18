//  EscenaPasillo.swift — ReverspectiveLab
//  El pasillo texturizado: la escena de las reverspectivas clásicas de
//  Hughes. Al invertirlo sale una pirámide truncada que sobresale hacia el
//  observador, con el fondo del pasillo en la punta.
//
//  Mundo: Y hacia arriba, 1 unidad = 1 m. C está en el origen, a media
//  altura y centrada, mirando hacia −Z por el eje del pasillo.
//
//  Medidas (ver `distanciaAlFondo` y las constantes de abajo):
//    sección 2.4 × 2.4 m; boca a 2 m de C; fondo a 5 m de C (largo 3 m).
//  Todo es un solo objeto (ID 1) con cinco materiales: piso, techo, dos
//  paredes y fondo. Normales hacia adentro.
//
//  Por qué estas medidas (restricción de R13.3). En el espacio 1/z con
//  estrategia global y s = 1, todo punto con z < D/2 se va al infinito o
//  detrás de C. Por eso lo más cercano que se ve tiene que estar más lejos
//  que D/2, con margen: z_min > 0.6·D. En un pasillo, z_min no depende del
//  largo sino de la sección: es donde el borde del campo de visión (45°,
//  tan 22.5° = 0.414) toca las paredes, z_min = 1.2 / 0.414 = 2.90 m. La
//  boca a 2 m queda fuera de cuadro (la foto se llena: no hay fondo vacío).
//  Con un pasillo muy largo D crece y la razón baja hacia ~0.64; con el
//  fondo a 5 m queda en ~0.71, y el fondo ocupa un tercio de la foto.
//
//  Medido en la app (N = 1024; z = d·dot(r, adelante_C) por píxel):
//    distancia en (512, 512) = 5.000 (el fondo, sobre el eje de C)
//    z_min = 2.900, D = 4.092 (mediana de z), z_min / D = 0.709
//    píxeles de fondo vacío (ID 0): 0 de 1 048 576
//    lo más lejano: z = 5.000 (el fondo); d máxima 5.28, en sus esquinas.
//    El far plane de C es 20.

import MetalKit
import ModelIO
import simd

enum EscenaPasillo {

    /// El ID del único objeto: todo el pasillo se invierte junto.
    static let id: UInt16 = 1

    // Medidas en metros.
    static let ancho: Float = 2.4
    static let alto: Float = 2.4
    /// De C a la boca del pasillo, sobre el eje.
    static let distanciaABoca: Float = 2
    /// De C al fondo, sobre el eje: el píxel central cae ahí.
    static let distanciaAlFondo: Float = 5

    // lp> pasillo-crear
    static func crear(device: MTLDevice) throws -> Escena {
        let allocator = MTKMeshBufferAllocator(device: device)
        let texturas = Texturas(device: device)
        let largo = distanciaAlFondo - distanciaABoca
        let zCentro = -(distanciaABoca + largo / 2)     // el pasillo va hacia −Z

        /// Un plano de `medida.x` × `medida.y` metros. ModelIO lo crea
        /// en XZ con la normal hacia +Y; `cara` lo lleva a su lugar.
        func plano(_ medida: SIMD2<Float>) throws -> MTKMesh {
            let mdl = MDLMesh(planeWithExtent: [medida.x, 0, medida.y], segments: [1, 1],
                              geometryType: .triangles, allocator: allocator)
            return try VertexLayout.aMetal(mdl, device: device)
        }

        /// Material con la textura `t` repetida según el tamaño real de la
        /// cara: así los ladrillos miden lo mismo en todas las caras.
        func material(_ t: Textura, cara: SIMD2<Float>) throws -> Material {
            Material(textura: try texturas.textura(t), uvEscala: cara / t.ladoMetros)
        }

        let piso = SIMD2<Float>(ancho, largo)
        let pared = SIMD2<Float>(largo, alto)
        let fondo = SIMD2<Float>(ancho, alto)

        let superficies = [
            // Piso: normal hacia arriba; u a lo ancho, v a lo largo.
            Superficie(malla: try plano(piso),
                       modelo: cara(u: [1, 0, 0], normal: [0, 1, 0], v: [0, 0, 1],
                                    centro: [0, -alto / 2, zCentro]),
                       material: try material(.baldosa, cara: piso)),
            // Techo: normal hacia abajo.
            Superficie(malla: try plano(piso),
                       modelo: cara(u: [1, 0, 0], normal: [0, -1, 0], v: [0, 0, -1],
                                    centro: [0, alto / 2, zCentro]),
                       material: try material(.techo, cara: piso)),
            // Paredes: u a lo largo, v hacia abajo (la fila 0 de la imagen
            // queda arriba y las hiladas de ladrillo, horizontales).
            Superficie(malla: try plano(pared),
                       modelo: cara(u: [0, 0, -1], normal: [1, 0, 0], v: [0, -1, 0],
                                    centro: [-ancho / 2, 0, zCentro]),
                       material: try material(.ladrillo, cara: pared)),
            Superficie(malla: try plano(pared),
                       modelo: cara(u: [0, 0, 1], normal: [-1, 0, 0], v: [0, -1, 0],
                                    centro: [ancho / 2, 0, zCentro]),
                       material: try material(.ladrillo, cara: pared)),
            // Fondo: mira hacia C. Una sola puerta que llena la cara (la
            // textura mide 2 m y la cara 2.4: se estira un 20 %, no se nota).
            Superficie(malla: try plano(fondo),
                       modelo: cara(u: [1, 0, 0], normal: [0, 0, 1], v: [0, -1, 0],
                                    centro: [0, 0, -distanciaAlFondo]),
                       material: Material(textura: try texturas.textura(.puertaGaraje))),
        ]

        let camaraC = Camara(posicion: [0, 0, 0], objetivo: [0, 0, -1], fovGrados: 45)
        // La luz dentro del pasillo, cerca del techo y a la mitad del largo:
        // ilumina las cuatro caras y el fondo, y oscurece un poco hacia la boca.
        return Escena(objetos: [ObjetoEscena(nombre: "pasillo", id: id, superficies: superficies)],
                      camaraC: camaraC, luz: [0, alto / 2 - 0.2, zCentro],
                      guias: guias())
    }
    // lp< pasillo-crear

    // lp> pasillo-guias
    /// Las aristas del pasillo para el modo debug: las cuatro esquinas a lo
    /// largo, el marco del fondo y tres juntas del piso. Todas paralelas a
    /// los ejes, así que las familias son las de los ejes: la de "hacia el
    /// fondo" tiene la fuga en el centro de la foto, y en G1 se vuelve la
    /// punta de la pirámide.
    static func guias() -> GuiasEscena {
        let x = ancho / 2, y = alto / 2, boca = -distanciaABoca, fondo = -distanciaAlFondo
        var aristas: [(SIMD3<Float>, SIMD3<Float>)] = []
        for (sx, sy) in [(-x, -y), (x, -y), (-x, y), (x, y)] {
            aristas.append(([sx, sy, boca], [sx, sy, fondo]))
        }
        aristas += GuiasEscena.contorno([[-x, -y, fondo], [x, -y, fondo], [x, y, fondo], [-x, y, fondo]])
        for xj in [-x / 2, 0, x / 2] {
            aristas.append(([xj, -y, boca], [xj, -y, fondo]))
        }
        return GuiasEscena(aristas: aristas, familias: GuiasEscena.familiasEjes)
    }
    // lp< pasillo-guias

    // lp> pasillo-cara
    /// La matriz que lleva un plano de ModelIO a una cara del pasillo.
    ///
    /// El plano nace en XZ con la normal en +Y: su eje X local es la u de
    /// la textura, el Z local es la v y el Y local es la normal. Una matriz
    /// cuyas columnas son (u, normal, v, centro) manda cada eje local a ese
    /// vector del mundo y el origen al centro. Con los tres ejes unitarios y
    /// perpendiculares, la misma matriz gira bien las normales.
    static func cara(u: SIMD3<Float>, normal: SIMD3<Float>, v: SIMD3<Float>,
                     centro: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4<Float>(u, 0), SIMD4<Float>(normal, 0),
                                SIMD4<Float>(v, 0), SIMD4<Float>(centro, 1)))
    }
    // lp< pasillo-cara
}
