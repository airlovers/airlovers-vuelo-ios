//
//  Subidor.swift
//  AirloversVuelo
//
//  Sube el vuelo al servidor.
//
//  Es el port de SubidorVuelos.kt. La diferencia importante con Android: aquí
//  NO se guarda una cola en disco para reintentar. Razón: un vuelo subido a
//  medias es peor que uno sin subir, porque el servidor lo cuenta como válido
//  y el track queda incompleto. Si falla, se reintenta en la misma sesión con
//  espera creciente, y si no hay red se avisa al piloto para que acerque el
//  teléfono al restaurante y la bitácora lo reintente.
//

import Foundation

enum Subidor {

    /// Sube un vuelo. Reintenta si la red falla, con espera creciente.
    ///
    /// - Parameter meta: el diccionario que arma `EscritorTrack.cerrar`
    static func subir(meta: [String: Any], intentos: Int = 3) async {
        // El dominio guardado puede haber muerto (el club se mudó de
        // dominio). Se comprueba una vez antes de gastar los reintentos.
        await Servidor.verificar()

        for intento in 1...intentos {
            do {
                _ = try await Servidor.post("/vuelos/api/vuelo", cuerpo: meta, timeout: 45)
                return
            } catch {
                if intento == intentos {
                    // Último intento fallido: queda constancia en el
                    // diagnóstico, que es donde se mira cuando algo no cuadra.
                    await Diagnosticador.reportar(
                        motivo: "subida_fallida",
                        extra: ["uid": meta["uid"] ?? "?", "error": error.localizedDescription]
                    )
                    return
                }
                // 2 s, 4 s, 8 s... esperando a que vuelva la señal.
                let espera = UInt64(pow(2.0, Double(intento))) * 1_000_000_000
                try? await Task.sleep(nanoseconds: espera)
            }
        }
    }
}
