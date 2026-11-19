//  IndicadorVisor.swift — ReverspectiveLab
//  Lo que hay que ver mientras se orbita, encima del visor y no en el
//  panel: θ (dónde está el visor), θ′ (dónde "cree" estar) y si la ilusión
//  se sostiene. Es chico, va en una esquina y no recibe clics: la ilusión
//  está en el centro y los gestos tienen que seguir llegando a la vista
//  Metal.

import SwiftUI

// lp> indicador-visor
struct IndicadorVisor: View {
    let estado: EstadoVisor

    var body: some View {
        let esPieza = estado.modo != .escena
        let medicion = esPieza ? estado.medicion : nil
        HStack(spacing: 14) {
            dato("θ", estado.thetaConSigno)
            dato("θ′", medicion?.thetaAparente)
                .opacity(esPieza ? 1 : 0.4)
            PildoraIlusion(estado: EstadoIlusion(medicion: medicion, s: estado.parametros.s,
                                                 umbral: estado.umbralIlusion, aplica: esPieza))
            if estado.modo == .pieza {
                // La pieza de la foto pegada (v0.3) solo se abre con
                // `--vista foto`; se avisa para no confundirla con la malla.
                Text("foto pegada (v0.3)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.regularMaterial, in: .rect(cornerRadius: 10))
        .allowsHitTesting(false)
    }

    /// Un símbolo y su valor en grados, con ancho fijo para que la píldora
    /// de la derecha no se mueva mientras cambia el número.
    private func dato(_ simbolo: String, _ valor: Float?) -> some View {
        HStack(spacing: 4) {
            Text(simbolo).foregroundStyle(.secondary)
            ValorNumerico(valor: valor, decimales: 1, unidad: "°", ancho: 54)
        }
        .font(.callout)
    }
}
// lp< indicador-visor
