//  CatalogoEscenas.swift — ReverspectiveLab
//  Las escenas que la app sabe crear y lo que la autoprueba espera de cada
//  una. Es una tabla: una escena nueva es un caso más, no un `if`.

import Metal

// lp> chequeos-esperados
/// Valores conocidos de antemano por cómo está armada una escena, para la
/// autoprueba de arranque (`Autoprueba.revisarFotos`).
struct ChequeosEsperados {
    /// Distancia radial de C al punto del píxel central (N/2, N/2), ±0.01.
    let distanciaCentro: Float
    /// ID del objeto en el píxel central, y qué es (para el mensaje).
    let idCentro: UInt16
    let queHayEnElCentro: String
    /// ID que tiene que aparecer en la última fila (la de abajo): el piso.
    let idPiso: UInt16
    /// `true`: la esquina superior izquierda es fondo (ID 0). `false`: la
    /// escena llena la foto y no puede haber **ningún** píxel de fondo.
    let hayFondo: Bool
}
// lp< chequeos-esperados

// lp> catalogo
/// Las escenas disponibles. `CaseIterable` da la lista completa
/// (`CatalogoEscenas.allCases`), que usa el lector de argumentos.
enum CatalogoEscenas: String, CaseIterable {
    case prueba
    case pasillo
    // v0.4: las geometrías nuevas.
    case cubo
    case calle
    case esfera
    case cara

    // lp> desde-argumentos
    /// La escena que se pidió al lanzar la app: `--escena prueba`,
    /// `--escena cubo`, etc. (cualquier caso del enum). Sin el argumento, el
    /// pasillo.
    ///
    /// `ProcessInfo.processInfo.arguments` trae el ejecutable y todo lo que
    /// se pasó al lanzarlo (en Xcode: Edit Scheme → Run → Arguments; en la
    /// terminal: `open ReverspectiveLab.app --args --escena prueba`). Xcode
    /// agrega argumentos propios, así que se busca la pareja y se ignora el
    /// resto.
    static func desdeArgumentos(_ argumentos: [String]) -> CatalogoEscenas {
        guard let i = argumentos.firstIndex(of: "--escena"), i + 1 < argumentos.count else {
            return .pasillo
        }
        guard let pedida = CatalogoEscenas(rawValue: argumentos[i + 1]) else {
            let opciones = allCases.map(\.rawValue).joined(separator: ", ")
            print("Escena \"\(argumentos[i + 1])\" desconocida (hay: \(opciones)); se usa el pasillo")
            return .pasillo
        }
        return pedida
    }
    // lp< desde-argumentos

    /// El nombre para la interfaz (el selector de la barra de herramientas).
    var nombre: String {
        switch self {
        case .pasillo: "Pasillo"
        case .cubo:    "Cubo de esquina"
        case .calle:   "Calle"
        case .esfera:  "Esfera"
        case .cara:    "Cara"
        case .prueba:  "Prueba (v0.2)"
        }
    }

    /// El orden del selector: primero el pasillo y las geometrías de v0.4,
    /// al final la escena de prueba de v0.2.
    static let ordenMenu: [CatalogoEscenas] = [.pasillo, .cubo, .calle, .esfera, .cara, .prueba]

    /// Arma la escena: mallas en la GPU, materiales, cámara C y luz.
    func crear(device: MTLDevice) throws -> Escena {
        switch self {
        case .prueba:  try EscenaPrueba.crear(device: device)
        case .pasillo: try EscenaPasillo.crear(device: device)
        case .cubo:    try EscenaCubo.crear(device: device)
        case .calle:   try EscenaCalle.crear(device: device)
        case .esfera:  try EscenaEsfera.crear(device: device)
        case .cara:    try EscenaCara.crear(device: device)
        }
    }

    /// Lo que la autoprueba espera de las fotos de esta escena. Los porqués
    /// de cada número están en el encabezado de cada archivo de escena.
    var chequeosEsperados: ChequeosEsperados {
        switch self {
        case .prueba:
            ChequeosEsperados(distanciaCentro: 4, idCentro: 1, queHayEnElCentro: "esfera",
                              idPiso: 3, hayFondo: true)
        case .pasillo:
            ChequeosEsperados(distanciaCentro: EscenaPasillo.distanciaAlFondo,
                              idCentro: EscenaPasillo.id, queHayEnElCentro: "fondo del pasillo",
                              idPiso: EscenaPasillo.id, hayFondo: false)
        case .cubo:   EscenaCubo.chequeos
        case .calle:  EscenaCalle.chequeos
        case .esfera: EscenaEsfera.chequeos
        case .cara:   EscenaCara.chequeos
        }
    }
}
// lp< catalogo
