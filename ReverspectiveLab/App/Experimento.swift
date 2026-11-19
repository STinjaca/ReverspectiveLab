//  Experimento.swift — ReverspectiveLab
//  El experimento con personas (R27): registrar dónde dice alguien que se
//  rompe la ilusión, al lado de lo que predice el medidor, en un archivo de
//  texto que Santiago puede leer y editar (`respuestas.txt`).
//
//  El formato está en el núcleo (`RegistroExperimento`); aquí está el
//  archivo en disco, la ventana y el comando "Registrar ruptura" (⌘R), que
//  funciona desde cualquier ventana: mientras se hace la prueba, al frente
//  está el visor, no esta ventana.

import AppKit
import SwiftUI

// lp> archivo-respuestas
/// `respuestas.txt` en la carpeta de documentos de la app. Con el sandbox,
/// esa carpeta está dentro del contenedor de la app
/// (`~/Library/Containers/…/Data/Documents`); la ventana muestra la ruta
/// completa para poder copiarla.
@Observable
final class ArchivoRespuestas {
    let url: URL
    /// Las últimas filas leídas del archivo (las más nuevas al final).
    private(set) var ultimas: [FilaExperimento] = []
    /// Cuántas filas tiene y cuántas líneas no se pudieron leer.
    private(set) var total = 0
    private(set) var malas: [RegistroExperimento.LineaMala] = []
    /// Lo último que pasó, para mostrarlo en la ventana.
    private(set) var aviso = ""

    init() {
        let documentos = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        url = documentos.appendingPathComponent("ReverspectiveLab/respuestas.txt")
        recargar()
    }

    /// Lee el archivo de nuevo (Santiago lo puede haber editado a mano).
    func recargar() {
        guard let texto = try? String(contentsOf: url, encoding: .utf8) else {
            (ultimas, total, malas) = ([], 0, [])
            return
        }
        let (filas, malas) = RegistroExperimento.leer(texto)
        self.ultimas = Array(filas.suffix(5))
        self.total = filas.count
        self.malas = malas
    }

    /// Agrega una fila al final. Si el archivo no existe, lo crea con el
    /// encabezado que explica las columnas.
    func registrar(_ fila: FilaExperimento) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: url.path) {
                try RegistroExperimento.encabezado.write(to: url, atomically: true, encoding: .utf8)
            }
            let manejador = try FileHandle(forWritingTo: url)
            defer { try? manejador.close() }
            try manejador.seekToEnd()
            try manejador.write(contentsOf: Data((RegistroExperimento.linea(fila) + "\n").utf8))
            aviso = String(format: "Registrado: θ = %.1f°", fila.thetaRuptura)
        } catch {
            aviso = "No se pudo escribir el archivo: \(error.localizedDescription)"
        }
        recargar()
    }

    // lp> completar-predicciones
    /// Llena las predicciones que faltan (`-`) en las filas de esta escena,
    /// estrategia y `s`, con `predecir`. Las demás filas y los comentarios
    /// quedan tal cual, línea por línea. Devuelve cuántas completó.
    func completar(escena: String, estrategia: String, s: Float,
                   predecir: (Float) -> (thetaMax: Float?, error: Float?, umbral: Float)) -> Int {
        guard let texto = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
        var completadas = 0
        let lineas = texto.components(separatedBy: "\n").map { linea -> String in
            guard var f = RegistroExperimento.leer(linea).filas.first,
                  f.thetaMaxPredicho == nil, f.escena == escena, f.estrategia == estrategia,
                  abs(f.s - s) < 0.005 else { return linea }
            let p = predecir(f.thetaRuptura)
            f.thetaMaxPredicho = p.thetaMax
            f.errorPredicho = p.error
            f.umbral = p.umbral
            completadas += 1
            return RegistroExperimento.linea(f)
        }
        try? lineas.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        aviso = "Completadas \(completadas) filas de \(escena), \(estrategia), s = \(String(format: "%.2f", s))"
        recargar()
        return completadas
    }
    // lp< completar-predicciones
}
// lp< archivo-respuestas

// lp> fila-actual
extension EstadoVisor {
    /// La fila que se registraría ahora: dónde está el visor y qué predice
    /// el medidor (θ_max del mismo lado, con el umbral actual, y el error en
    /// este punto). `nil` si todavía no hay escena.
    func filaActual(observador: String, ojos: String, notas: String) -> FilaExperimento? {
        guard let theta = thetaConSigno else { return nil }
        let p = prediccion(en: theta)
        let formato = DateFormatter()
        formato.locale = Locale(identifier: "en_US_POSIX")   // fijo: no depende del idioma del Mac
        formato.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"          // ISO 8601, hora local
        return FilaExperimento(fecha: formato.string(from: .now), observador: observador, escena: escena.rawValue,
                               estrategia: parametros.estrategia.clave, s: parametros.s, ojos: ojos,
                               fuente: seguirCabeza ? "cabeza" : "orbita", thetaRuptura: theta,
                               thetaMaxPredicho: p.thetaMax, errorPredicho: p.error, umbral: p.umbral, notas: notas)
    }

    /// Lo que predice el medidor para una ruptura en `theta`, con la curva
    /// y el umbral actuales: θ_max del mismo lado y el error en el punto
    /// más cercano de la curva. `nil` mientras la curva se calcula.
    func prediccion(en theta: Float) -> (thetaMax: Float?, error: Float?, umbral: Float) {
        guard !curvaIlusion.isEmpty else { return (nil, nil, umbralIlusion) }
        let (neg, pos) = MedidorIlusion.thetaMax(curvaIlusion, umbral: umbralIlusion)
        let cercano = curvaIlusion.min { abs($0.theta - theta) < abs($1.theta - theta) }
        return (RegistroExperimento.thetaMaxDelLado(theta, negativo: neg, positivo: pos),
                abs(theta) <= 30.5 ? cercano?.errorGrados : nil, umbralIlusion)
    }
}
// lp< fila-actual

/// Registra una ruptura con lo que diga `estado` en este momento.
///
/// El alias, los ojos y las notas los escribe la ventana con `@AppStorage`,
/// que los guarda en `UserDefaults`; el comando de menú (⌘R) los lee de ahí,
/// porque puede llegar sin que la ventana esté abierta.
@MainActor
func registrarRuptura(estado: EstadoVisor, archivo: ArchivoRespuestas) {
    let d = UserDefaults.standard
    let alias = d.string(forKey: "experimento.observador") ?? ""
    guard let fila = estado.filaActual(observador: alias.isEmpty ? "anonimo" : alias,
                                       ojos: d.string(forKey: "experimento.ojos") ?? "dos",
                                       notas: d.string(forKey: "experimento.notas") ?? "") else { return }
    archivo.registrar(fila)
}

// lp> ventana-experimento
/// La ventana Experimento (⌘E). Va aparte del inspector: se abre para la
/// prueba y se cierra después.
struct VentanaExperimento: View {
    static let id = "experimento"
    @Bindable var estado: EstadoVisor
    let archivo: ArchivoRespuestas

    @AppStorage("experimento.observador") private var observador = ""
    @AppStorage("experimento.ojos") private var ojos = "dos"
    @AppStorage("experimento.notas") private var notas = ""

    var body: some View {
        Form {
            Section {
                TextField("Observador (alias)", text: $observador, prompt: Text("p. ej. obs01"))
                Picker("Ojos", selection: $ojos) {
                    Text("Uno").tag("uno")
                    Text("Dos").tag("dos")
                }
                .pickerStyle(.segmented)
                TextField("Notas", text: $notas, prompt: Text("lo que la persona comentó"))
            } header: {
                Text("Quién mira")
            } footer: {
                Text("Usa un alias, nunca el nombre completo.")
            }

            Section {
                LabeledContent("Escena", value: "\(estado.escena.nombre) · \(estado.parametros.estrategia.rawValue)")
                FilaDato(titulo: "s", valor: estado.parametros.s)
                FilaDato(titulo: "θ ahora", valor: estado.thetaConSigno, decimales: 1, unidad: "°")
                FilaDato(titulo: "θ_max predicho (este lado)",
                         valor: estado.thetaConSigno.flatMap { estado.prediccion(en: $0).thetaMax }.flatMap { $0.isInfinite ? nil : $0 },
                         decimales: 0, unidad: "°")
                LabeledContent("Fuente", value: estado.seguirCabeza ? "cabeza (webcam)" : "órbita (trackpad)")
                Button {
                    registrarRuptura(estado: estado, archivo: archivo)
                } label: {
                    Label("Registrar ruptura", systemImage: "hand.raised.fill").frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .disabled(estado.modo == .escena)
                if !archivo.aviso.isEmpty {
                    Text(archivo.aviso).font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("Ahora")
            } footer: {
                Text("Muévete (o mueve la cabeza) hasta que la ilusión se rompa y registra con ⌘R, aunque esta ventana no esté al frente.")
            }

            Section {
                ForEach(Array(archivo.ultimas.enumerated().reversed()), id: \.offset) { _, f in
                    HStack {
                        Text("\(f.escena) · \(f.estrategia)").lineLimit(1)
                        Spacer()
                        Text(String(format: "θ %.1f°  pred. %@", f.thetaRuptura,
                                    f.thetaMaxPredicho.map { $0.isInfinite ? ">30°" : String(format: "%.0f°", $0) } ?? "–"))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
                if !archivo.malas.isEmpty {
                    Text("\(archivo.malas.count) líneas no se pudieron leer (la primera: línea \(archivo.malas[0].numero), \(archivo.malas[0].motivo)).")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Text(archivo.url.path)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Abrir en el editor") { NSWorkspace.shared.open(archivo.url) }
                        .disabled(archivo.total == 0)
                    Button("Mostrar en Finder") { NSWorkspace.shared.activateFileViewerSelecting([archivo.url]) }
                        .disabled(archivo.total == 0)
                    Spacer()
                    Button("Recargar") { archivo.recargar() }
                }
                Button("Completar predicciones de esta escena") {
                    _ = archivo.completar(escena: estado.escena.rawValue, estrategia: estado.parametros.estrategia.clave,
                                          s: estado.parametros.s, predecir: estado.prediccion(en:))
                }
                .disabled(estado.curvaIlusion.isEmpty)
                .help("Llena las predicciones (\"-\") de las filas escritas a mano que sean de esta escena, estrategia y s.")
            } header: {
                Text("respuestas.txt · \(archivo.total) filas")
            }
        }
        .formStyle(.grouped)
        .onAppear { archivo.recargar() }
    }
}
// lp< ventana-experimento
