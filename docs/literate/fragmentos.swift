//  fragmentos.swift — ReverspectiveLab
//  Saca del código fuente los fragmentos que cita el documento literate.
//
//  Uso: swift fragmentos.swift <salida> <carpeta>...
//
//  En el código, un fragmento va entre dos comentarios:
//
//      // lp> nombre
//      …código…
//      // lp< nombre
//
//  Por cada fragmento escribe `<salida>/<nombre>.txt` y una línea en
//  `<salida>/indice.tex` con el lenguaje, el archivo y las líneas, que el
//  .tex usa para el título de cada listado.
//
//  Por qué un script y no `\lstinputlisting` con `rangebeginprefix`: con
//  XeLaTeX, `listings` no procesa los caracteres fuera de Latin-1 (θ, →, ·,
//  −…). Los saca en otro orden ("2θ" sale "θ2") y hasta imprime los de las
//  líneas que se salta. Este script envuelve cada tramo de esos caracteres
//  en un escape de `listings`, `(*@…@*)`, para que LaTeX los escriba tal
//  cual y en su lugar. Si el tramo está dentro de un comentario, va además
//  en `\lpcom{…}`, para que tenga el mismo estilo que el resto del
//  comentario. La regla sigue igual: el código se cita del archivo real,
//  nunca copiado a mano.

import Foundation

struct Fragmento {
    let nombre: String
    let archivo: String
    let lenguaje: String
    let primera: Int    // número de línea en el archivo (1 = la primera)
    let ultima: Int
    var lineas: [String]
}

func fallar(_ mensaje: String) -> Never {
    FileHandle.standardError.write(Data("fragmentos: \(mensaje)\n".utf8))
    exit(1)
}

let argumentos = CommandLine.arguments
guard argumentos.count >= 3 else { fallar("uso: swift fragmentos.swift <salida> <carpeta>...") }
let salida = URL(fileURLWithPath: argumentos[1])
let carpetas = argumentos.dropFirst(2).map { URL(fileURLWithPath: $0) }

let apertura = try! Regex(#"^\s*// lp> (\S+)\s*$"#)
let cierre = try! Regex(#"^\s*// lp< (\S+)\s*$"#)

/// Dónde empieza el comentario `//` de una línea, sin contar los `//` que
/// estén dentro de un texto entre comillas. `nil` si no hay comentario.
func inicioComentario(_ linea: [Character]) -> Int? {
    var enTexto = false
    var i = 0
    while i < linea.count {
        let c = linea[i]
        if enTexto {
            if c == "\\" { i += 2; continue }
            if c == "\"" { enTexto = false }
        } else if c == "\"" {
            enTexto = true
        } else if c == "/", i + 1 < linea.count, linea[i + 1] == "/" {
            return i
        }
        i += 1
    }
    return nil
}

/// Envuelve los tramos de caracteres no ASCII en escapes de `listings`.
func escapar(_ texto: String) -> String {
    let caracteres = Array(texto)
    let comentario = inicioComentario(caracteres) ?? caracteres.count
    var resultado = ""
    var tramo = ""
    var tramoEnComentario = false

    func cerrarTramo() {
        guard !tramo.isEmpty else { return }
        resultado += tramoEnComentario ? "(*@\\lpcom{\(tramo)}@*)" : "(*@\(tramo)@*)"
        tramo = ""
    }

    for (i, c) in caracteres.enumerated() {
        if c.isASCII {
            cerrarTramo()
            resultado.append(c)
        } else {
            if tramo.isEmpty { tramoEnComentario = i >= comentario }
            tramo.append(c)
        }
    }
    cerrarTramo()
    return resultado
}

/// Quita la sangría que comparten todas las líneas no vacías.
func quitarSangria(_ lineas: [String]) -> [String] {
    let sangrias = lineas.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                         .map { $0.prefix { $0 == " " }.count }
    let comun = sangrias.min() ?? 0
    return lineas.map { $0.count >= comun ? String($0.dropFirst(comun)) : "" }
}

var fragmentos: [String: Fragmento] = [:]

for carpeta in carpetas {
    let enumerador = FileManager.default.enumerator(at: carpeta, includingPropertiesForKeys: nil)!
    for case let url as URL in enumerador {
        let lenguaje: String
        switch url.pathExtension {
        case "swift": lenguaje = "Swift"
        case "metal": lenguaje = "Metal"
        default: continue
        }
        let ruta = url.path.replacingOccurrences(of: carpeta.deletingLastPathComponent().path + "/", with: "")
        let lineas = try! String(contentsOf: url, encoding: .utf8)
            .replacingOccurrences(of: "\t", with: "    ")
            .components(separatedBy: "\n")
        var abiertos: [(nombre: String, desde: Int)] = []

        for (k, linea) in lineas.enumerated() {
            if let m = linea.wholeMatch(of: apertura) {
                abiertos.append((String(m.output[1].substring!), k))
            } else if let m = linea.wholeMatch(of: cierre) {
                let nombre = String(m.output[1].substring!)
                guard let i = abiertos.lastIndex(where: { $0.nombre == nombre }) else {
                    fallar("\(ruta):\(k + 1): cierra \"\(nombre)\" sin abrirlo")
                }
                let desde = abiertos.remove(at: i).desde
                if let otro = fragmentos[nombre] {
                    fallar("\"\(nombre)\" está dos veces: \(otro.archivo) y \(ruta)")
                }
                // Las marcas de otros fragmentos anidados no se muestran.
                let cuerpo = lineas[(desde + 1)..<k].filter {
                    $0.wholeMatch(of: apertura) == nil && $0.wholeMatch(of: cierre) == nil
                }
                fragmentos[nombre] = Fragmento(nombre: nombre, archivo: ruta, lenguaje: lenguaje,
                                               primera: desde + 2, ultima: k,
                                               lineas: quitarSangria(cuerpo))
            }
        }
        if let pendiente = abiertos.first {
            fallar("\(ruta):\(pendiente.desde + 1): \"\(pendiente.nombre)\" no se cierra")
        }
    }
}

try! FileManager.default.createDirectory(at: salida, withIntermediateDirectories: true)
var indice = "% Generado por fragmentos.swift: no editar.\n"
for f in fragmentos.values.sorted(by: { $0.nombre < $1.nombre }) {
    let texto = f.lineas.map(escapar).joined(separator: "\n") + "\n"
    try! texto.write(to: salida.appendingPathComponent("\(f.nombre).txt"), atomically: true, encoding: .utf8)
    indice += "\\lpregistrar{\(f.nombre)}{\(f.lenguaje)}{\(f.archivo)}{\(f.primera)}{\(f.ultima)}\n"
}
try! indice.write(to: salida.appendingPathComponent("indice.tex"), atomically: true, encoding: .utf8)
print("fragmentos: \(fragmentos.count) extraídos")
