//  RegistroExperimentoTests.swift — pruebas del formato de respuestas.txt (R27).

import Testing
@testable import ReverspectiveCore

let filaEjemplo = FilaExperimento(fecha: "2026-11-20T10:31:05", observador: "santi", escena: "pasillo",
                                  estrategia: "global", s: 1, ojos: "uno", fuente: "orbita",
                                  thetaRuptura: 9.5, thetaMaxPredicho: 7, errorPredicho: 1.31, umbral: 1,
                                  notas: "se notó la pared")

/// Escribir y volver a leer da la misma fila.
@Test func idaYVuelta() {
    let texto = RegistroExperimento.encabezado + RegistroExperimento.linea(filaEjemplo) + "\n"
    let (filas, malas) = RegistroExperimento.leer(texto)
    #expect(malas.isEmpty)
    #expect(filas == [filaEjemplo])
}

/// Una fila escrita a mano: predicciones con "-", coma decimal, sin notas.
@Test func filaAManoConGuiones() throws {
    let linea = ["2026-11-20T11:00:00", "ana", "cubo", "porObjeto", "0,8", "dos", "manual", "-12", "-", "-", "-"]
        .joined(separator: "\t")
    let (filas, malas) = RegistroExperimento.leer("# comentario\n\n" + linea)
    #expect(malas.isEmpty)
    let f = try #require(filas.first)
    #expect(f.s == 0.8 && f.thetaRuptura == -12)
    #expect(f.thetaMaxPredicho == nil && f.errorPredicho == nil && f.umbral == nil)
    #expect(f.notas == "")
}

/// "inf" sobrevive la ida y vuelta (el medidor no predice ruptura en ±30°).
@Test func infinitoSeLeeYSeEscribe() throws {
    var f = filaEjemplo
    f.thetaMaxPredicho = .infinity
    let linea = RegistroExperimento.linea(f)
    #expect(linea.contains("\tinf\t"))
    let leida = try #require(RegistroExperimento.leer(linea).filas.first)
    #expect(leida.thetaMaxPredicho == .infinity)
}

/// Las filas malas se reportan con su número de línea y no se pierden las
/// buenas que vienen después.
@Test func lasMalasNoTumbanLasBuenas() {
    let buena = RegistroExperimento.linea(filaEjemplo)
    let texto = [buena, "esto no tiene tabuladores", buena.replacingOccurrences(of: "\t9.5\t", with: "\tnueve\t"), buena]
        .joined(separator: "\n")
    let (filas, malas) = RegistroExperimento.leer(texto)
    #expect(filas.count == 2)
    #expect(malas.map(\.numero) == [2, 3])
}

/// Un tabulador en las notas no rompe las columnas.
@Test func lasNotasNoRompenLasColumnas() throws {
    var f = filaEjemplo
    f.notas = "uno\tdos\ntres"
    let leida = try #require(RegistroExperimento.leer(RegistroExperimento.linea(f)).filas.first)
    #expect(leida.notas == "uno dos tres")
}

/// θ_max del mismo lado que la ruptura, con signo.
@Test func thetaMaxDelMismoLado() {
    #expect(RegistroExperimento.thetaMaxDelLado(9, negativo: 6, positivo: 7) == 7)
    #expect(RegistroExperimento.thetaMaxDelLado(-9, negativo: 6, positivo: 7) == -6)
    #expect(RegistroExperimento.thetaMaxDelLado(4, negativo: 6, positivo: nil) == .infinity)
}
