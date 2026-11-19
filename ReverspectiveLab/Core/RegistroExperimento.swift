//  RegistroExperimento.swift — ReverspectiveLab
//  El formato de `respuestas.txt` (R27): lo que reporta una persona en el
//  experimento, al lado de lo que predice el medidor.
//
//  Texto plano, una fila por prueba, columnas separadas por tabuladores. Las
//  líneas que empiezan con `#` son comentarios. Se puede editar a mano: una
//  fila escrita a mano deja las predicciones con `-`, y la app las puede
//  completar después. Leer nunca pierde filas buenas por culpa de una mala:
//  las malas se reportan aparte, con su número de línea.

import Foundation

// lp> fila-experimento
/// Una prueba: dónde dijo la persona que se rompió la ilusión y qué
/// predecía el medidor.
struct FilaExperimento: Equatable {
    /// ISO 8601, hora local (`2026-11-20T10:31:05`).
    var fecha: String
    /// Un alias, nunca el nombre completo.
    var observador: String
    /// El caso de `CatalogoEscenas` (`pasillo`, `cubo`…).
    var escena: String
    /// `global`, `porObjeto` o `hibrida` (ver `Estrategia.clave`).
    var estrategia: String
    var s: Float
    /// `uno` o `dos`.
    var ojos: String
    /// `cabeza` (webcam), `orbita` (trackpad) o `manual`.
    var fuente: String
    /// Grados, con signo: dónde dijo la persona que se rompió.
    var thetaRuptura: Float
    /// El θ_max del medidor del mismo lado, en grados. `inf` si no se rompe
    /// dentro del barrido (±30°); `nil` (`-`) si no se calculó.
    var thetaMaxPredicho: Float?
    /// El error del medidor en `thetaRuptura`, en grados de ángulo visual.
    var errorPredicho: Float?
    /// El umbral con que se calculó `thetaMaxPredicho`, en grados.
    var umbral: Float?
    var notas: String
}
// lp< fila-experimento

extension Estrategia {
    /// El nombre corto, sin espacios ni tildes, que va en el archivo.
    var clave: String {
        switch self {
        case .global: "global"
        case .porObjeto: "porObjeto"
        case .hibrida: "hibrida"
        }
    }
}

enum RegistroExperimento {
    /// Los nombres de las columnas, en orden.
    static let columnas = ["fecha", "observador", "escena", "estrategia", "s", "ojos", "fuente",
                           "theta_ruptura", "theta_max_predicho", "error_predicho", "umbral", "notas"]

    /// El encabezado de un archivo nuevo: qué es y qué significa cada columna.
    static let encabezado = """
    # ReverspectiveLab — respuestas del experimento (R27)
    # Una fila por prueba. Columnas separadas por TABULADOR. Las líneas con # son comentarios.
    # theta_ruptura: grados con signo, donde la persona dijo que se rompió la ilusión.
    # theta_max_predicho, error_predicho, umbral: los pone la app (o "-" si la fila es a mano).
    # theta_max_predicho = inf: el medidor no predice ruptura dentro de ±30°.
    # \(columnas.joined(separator: "\t"))

    """

    // lp> escribir-fila
    /// Una fila como línea del archivo. Los tabuladores y saltos de línea
    /// de los textos libres se cambian por espacios, para no romper las
    /// columnas.
    static func linea(_ f: FilaExperimento) -> String {
        func texto(_ t: String) -> String {
            t.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
        }
        func numero(_ x: Float?, _ decimales: Int) -> String {
            guard let x else { return "-" }
            return x.isInfinite ? "inf" : String(format: "%.\(decimales)f", x)
        }
        return [texto(f.fecha), texto(f.observador), f.escena, f.estrategia, numero(f.s, 2), f.ojos, f.fuente,
                numero(f.thetaRuptura, 1), numero(f.thetaMaxPredicho, 1), numero(f.errorPredicho, 2),
                numero(f.umbral, 1), texto(f.notas)].joined(separator: "\t")
    }
    // lp< escribir-fila

    /// Una línea que no se pudo leer: su número (desde 1), el texto y por qué.
    struct LineaMala: Equatable {
        let numero: Int
        let texto: String
        let motivo: String
    }

    // lp> leer-registro
    /// Lee un archivo entero. Las filas buenas salen en orden; las malas,
    /// aparte, sin detener la lectura. Faltar la columna de notas está bien
    /// (un editor puede borrar el tabulador del final).
    static func leer(_ contenido: String) -> (filas: [FilaExperimento], malas: [LineaMala]) {
        var filas: [FilaExperimento] = [], malas: [LineaMala] = []
        for (k, cruda) in contenido.components(separatedBy: .newlines).enumerated() {
            let linea = cruda.trimmingCharacters(in: .whitespaces)
            if linea.isEmpty || linea.hasPrefix("#") { continue }
            let c = cruda.components(separatedBy: "\t")
            func mala(_ motivo: String) { malas.append(LineaMala(numero: k + 1, texto: cruda, motivo: motivo)) }
            guard c.count == columnas.count || c.count == columnas.count - 1 else {
                mala("tiene \(c.count) columnas y se esperaban \(columnas.count) (¿espacios en vez de tabuladores?)")
                continue
            }
            func opcional(_ t: String) -> Float?? {
                let t = t.trimmingCharacters(in: .whitespaces)
                if t == "-" || t.isEmpty { return .some(nil) }
                if t == "inf" { return .some(.infinity) }
                return Float(t.replacingOccurrences(of: ",", with: ".")).map { .some($0) }
            }
            guard let s = opcional(c[4]) ?? nil else { mala("s no es un número: \(c[4])"); continue }
            guard let theta = opcional(c[7]) ?? nil else { mala("theta_ruptura no es un número: \(c[7])"); continue }
            guard let thetaMax = opcional(c[8]), let error = opcional(c[9]), let umbral = opcional(c[10]) else {
                mala("una de las predicciones no es un número ni \"-\""); continue
            }
            filas.append(FilaExperimento(fecha: c[0], observador: c[1], escena: c[2], estrategia: c[3], s: s,
                                         ojos: c[5], fuente: c[6], thetaRuptura: theta,
                                         thetaMaxPredicho: thetaMax, errorPredicho: error, umbral: umbral,
                                         notas: c.count > 11 ? c[11] : ""))
        }
        return (filas, malas)
    }
    // lp< leer-registro

    /// El θ_max predicho del mismo lado que `theta`: el del lado positivo si
    /// θ > 0, el del negativo (con signo) si θ < 0. `inf` si ese lado no se
    /// rompe dentro del barrido.
    static func thetaMaxDelLado(_ theta: Float, negativo: Float?, positivo: Float?) -> Float {
        theta >= 0 ? (positivo ?? .infinity) : -(negativo ?? .infinity)
    }
}
