//
//  Modelos.swift
//  AirloversVuelo
//
//  Los datos que viajan entre el teléfono y el servidor.
//
//  Se replican los nombres de campo del servidor TAL CUAL (snake_case) para
//  que el JSON se lea sin traducciones y sin sorpresas: si mañana el servidor
//  añade un campo, aquí se ignora y no rompe nada.
//

import Foundation
import CoreLocation

// MARK: - Geocercas

/// Una zona del sitio: despegue, aterrizaje, emergencia o zona de vuelo.
struct Geocerca: Codable, Identifiable {
    let id: Int
    let nombre: String
    /// DESPEGUE | ATERRIZAJE | EMERGENCIA | ZONA_VUELO
    let tipo: String
    let lat: Double
    let lon: Double
    let radio_m: Double?
    /// Polígono en formato [[lat, lon], ...]. Sin él, se usa el círculo.
    let poligono_json: String?

    enum CodingKeys: String, CodingKey {
        case id, nombre, tipo, lat, lon, radio_m, poligono_json
    }

    /// Vértices del polígono, si la zona tiene forma propia.
    var vertices: [[Double]]? {
        guard let crudo = poligono_json,
              let datos = crudo.data(using: .utf8),
              let lista = try? JSONSerialization.jsonObject(with: datos) as? [[Double]]
        else { return nil }
        return lista
    }

    /// ¿Está este punto dentro de la zona?
    ///
    /// Se usa el polígono si existe (es la forma real) y, si no, el círculo.
    /// Es la misma regla que la app de Android: una zona con vértices manda
    /// sobre el radio, porque el radio es solo un resumen para pantallas.
    func contiene(lat: Double, lon: Double) -> Bool {
        if let v = vertices, v.count >= 3 {
            return Geocerca.puntoDentro(poligono: v, lat: lat, lon: lon)
        }
        guard let r = radio_m else { return false }
        return Geocerca.distanciaMetros(
            lat1: self.lat, lon1: self.lon, lat2: lat, lon2: lon
        ) <= r
    }

    // MARK: Geometría

    /// Distancia entre dos puntos, en metros (haversine).
    static func distanciaMetros(
        lat1: Double, lon1: Double,
        lat2: Double, lon2: Double
    ) -> Double {
        let radioTierra = 6_371_000.0
        let rad = Double.pi / 180

        let dLat = (lat2 - lat1) * rad
        let dLon = (lon2 - lon1) * rad
        let a = sin(dLat / 2) * sin(dLat / 2) +
                cos(lat1 * rad) * cos(lat2 * rad) *
                sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return radioTierra * c
    }

    /// Algoritmo del rayo: cuenta cuántas aristas cruza la semirrecta hacia el
    /// este desde el punto. Impar = dentro.
    static func puntoDentro(poligono: [[Double]], lat: Double, lon: Double) -> Bool {
        guard poligono.count >= 3 else { return false }
        var dentro = false
        var j = poligono.count - 1

        for i in 0..<poligono.count {
            let yi = poligono[i][0], xi = poligono[i][1]
            let yj = poligono[j][0], xj = poligono[j][1]

            let cruza = ((yi > lat) != (yj > lat)) &&
                (lon < (xj - xi) * (lat - yi) / (yj - yi) + xi)
            if cruza { dentro.toggle() }
            j = i
        }
        return dentro
    }
}

/// Respuesta de `/vuelos/api/geocercas`.
struct RespuestaGeocercas: Codable {
    let ok: Bool
    let geocercas: [Geocerca]
}

// MARK: - Configuración del sitio

/// Configuración que manda el servidor: umbrales, rumbo y nombre del sitio.
///
/// Regla del 15/12/2026: nada geográfico vive en la app. Estos números se
/// piden al arrancar y se guardan; si cambian en el servidor, el teléfono los
/// toma en el siguiente arranque de la bitácora.
struct ConfiguracionSitio: Codable {
    let rumbo_min: Double
    let rumbo_max: Double
    let agl_aterrizaje_m: Double
    let agl_despegue_m: Double
    let segundos_quieto: Int
    let ganancia_vertical_m: Double
    let ventana_vertical_seg: Int
    let segundos_despegue: Int
    let velocidad_despegue_kmh: Double
    let velocidad_aterrizaje_kmh: Double
    let sitio: String
    /// Dirección del servidor, si el club se mudó de dominio.
    let servidor: String?

    /// Valores de El Dorado, para cuando el teléfono arranca sin red.
    static let porDefecto = ConfiguracionSitio(
        rumbo_min: 50, rumbo_max: 180,
        agl_aterrizaje_m: 20, agl_despegue_m: 30,
        segundos_quieto: 10,
        ganancia_vertical_m: 20, ventana_vertical_seg: 15,
        segundos_despegue: 15,
        velocidad_despegue_kmh: 12, velocidad_aterrizaje_kmh: 2,
        sitio: "El Dorado", servidor: nil
    )
}

struct RespuestaConfiguracion: Codable {
    let ok: Bool
    let configuracion: ConfiguracionSitio
}

// MARK: - Pasajero asignado

/// El pasajero que el asignador le dio a este piloto.
struct PasajeroAsignado: Codable {
    let nombre: String
    let servicios: [String]
    let agencia: String?
    let estado: String

    /// Texto legible de los servicios, igual que en Android.
    var serviciosTexto: String {
        servicios.map { PasajeroAsignado.nombres[$0] ?? $0 }.joined(separator: ", ")
    }

    static let nombres: [String: String] = [
        "zona_blanca": "Zona blanca",
        "zona_normal": "Zona normal",
        "gopro": "Cámara GoPro",
        "camara_360": "Cámara 360",
        "dron": "Dron",
        "vuelo_pro": "Vuelo pro",
        "vuelo_clasico": "Vuelo clásico"
    ]
}

struct RespuestaPasajero: Codable {
    let ok: Bool
    let pasajero: PasajeroAsignado?
}

// MARK: - Perfil del piloto

/// Datos del piloto que se guardan en el teléfono.
struct PerfilPiloto: Codable {
    var cedula: String
    var nombre: String

    var valido: Bool { !cedula.isEmpty && !nombre.isEmpty }
}

// MARK: - Punto del track

/// Un punto del track, con la hora, la posición, la altitud y la altura sobre
/// el terreno.
///
/// El AGL se guarda desde el primer día: en Android no se guardaba y hubo que
/// recalcularlo después en el servidor para cada vista (16/12/2026).
struct PuntoTrack: Codable {
    let t: Int64          // epoch ms
    let lat: Double
    let lon: Double
    let alt: Double       // msnm
    let agl: Double?      // metros sobre el terreno
    let vh: Double        // velocidad horizontal km/h
    let vv: Double        // velocidad vertical m/s
    let rumbo: Double     // grados
    let prec: Double      // precisión horizontal m
}
