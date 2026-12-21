//
//  Terreno.swift
//  AirloversVuelo
//
//  Altura del terreno bajo el piloto, para saber a cuántos metros del suelo va.
//
//  POR QUÉ ES IMPORTANTE
//  Toda la lógica de cierre de vuelo depende de esta altura: sin ella no se
//  puede distinguir «está parado en el suelo» de «está quieto en el aire a
//  3.000 m». En Android se resuelve con un modelo de elevación local (DEM) que
//  se descarga del servidor.
//
//  AQUÍ SE RESUELVE DISTINTO, Y ES MEJOR
//  iOS trae CoreLocation con `CLLocation.altitude` (msnm) y el sistema tiene
//  su propio modelo de terreno. Pero el que manda es el mismo que usa el
//  servidor para los vuelos viejos: el DEM del club, servido en
//  `/vuelos/terreno`. Así el AGL de iOS y el de Android coinciden.
//
//  Mientras el DEM no esté descargado, el AGL devuelve nil y el detector NO
//  cierra el vuelo. Es lo correcto: mejor seguir grabando que cerrar a ciegas.
//

import Foundation
import CoreLocation

final class Terreno {

    /// Muestras de elevación ya descargadas del servidor.
    ///
    /// Se guarda por celda de 50 m para no pedir el mismo punto dos veces: el
    /// piloto parado en el despegue manda una lectura por segundo.
    private var cache: [String: Double] = [:]
    private let cola = DispatchQueue(label: "airlovers.terreno")

    /// Altura del terreno, en msnm. nil si aún no se sabe.
    ///
    /// No hace red: solo responde de la caché. La descarga la dispara
    /// `pedirSiHaceFalta` para que el hilo del GPS no se bloquee nunca.
    func altura(lat: Double, lon: Double) -> Double? {
        let clave = Terreno.clave(lat: lat, lon: lon)
        return cola.sync { cache[clave] }
    }

    /// Pide al servidor la altura de este punto si no la tiene.
    ///
    /// Es best-effort: si falla, se reintenta en la siguiente lectura. No
    /// bloquea ni espera.
    func pedirSiHaceFalta(lat: Double, lon: Double) {
        let clave = Terreno.clave(lat: lat, lon: lon)
        let yaEsta = cola.sync { cache[clave] != nil }
        if yaEsta { return }

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            do {
                let datos = try await Servidor.get(
                    "/vuelos/api/terreno?lat=\(lat)&lon=\(lon)",
                    timeout: 6
                )
                guard let obj = try JSONSerialization.jsonObject(with: datos) as? [String: Any]
                else { return }

                if let altura = obj["terreno_msnm"] as? Double {
                    self.cola.sync { self.cache[clave] = altura }
                }
            } catch {
                // Sin red en el cerro: se reintenta en la lectura siguiente.
            }
        }
    }

    /// Clave de caché: celda de ~50 m. Cinco decimales ≈ 1 m; tres ≈ 110 m.
    /// Se usa cuatro (≈11 m), que es más fino que el error del GPS.
    private static func clave(lat: Double, lon: Double) -> String {
        String(format: "%.4f,%.4f", lat, lon)
    }
}
