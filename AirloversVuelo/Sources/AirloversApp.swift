//
//  AirloversApp.swift
//  AirloversVuelo
//
//  Punto de entrada de la app.
//

import SwiftUI

@main
struct AirloversApp: App {

    @Environment(\.scenePhase) private var faseEscena

    var body: some Scene {
        WindowGroup {
            VistaPrincipal()
                .onChange(of: faseEscena) { _, nueva in
                    // Al volver del segundo plano se reintenta el pasajero:
                    // pudo cambiar mientras el teléfono estaba guardado.
                    if nueva == .active {
                        Task {
                            await Diagnosticador.reportar(motivo: "vuelta_primer_plano")
                        }
                    }
                }
        }
    }
}
