//
//  EscritorTrack.swift
//  AirloversVuelo
//
//  Va acumulando los puntos de un vuelo y arma el JSON que espera el servidor.
//
//  En Android esto es TrackWriter.kt. Aquí se guarda también el AGL de cada
//  punto, que allí faltaba y hubo que recalcular después (16/12/2026).
//

import Foundation

final class EscritorTrack {

    private(set) var puntos: [PuntoTrack] = []
    private(set) var inicio: Date?
    private(set) var despegueNombre: String?
    private(set) var distanciaM: Double = 0
    private(set) var altMax: Double = 0
    private(set) var altMin: Double = .greatestFiniteMagnitude

    private var ultimoPunto: PuntoTrack?

    /// Empieza un vuelo nuevo.
    func iniciar(despegue: String?) {
        puntos = []
        inicio = Date()
        despegueNombre = despegue
        distanciaM = 0
        altMax = 0
        altMin = .greatestFiniteMagnitude
        ultimoPunto = nil
    }

    /// Añade un punto al vuelo en curso.
    func agregar(lat: Double, lon: Double, alt: Double,
                 agl: Double?, vh: Double, vv: Double,
                 rumbo: Double, precision: Double, hora: Date) {

        let punto = PuntoTrack(
            t: Int64(hora.timeIntervalSince1970 * 1000),
            lat: lat, lon: lon, alt: alt, agl: agl,
            vh: vh, vv: vv, rumbo: rumbo, prec: precision
        )

        // Distancia acumulada, solo si hay un punto anterior.
        if let previo = ultimoPunto {
            distanciaM += Geocerca.distanciaMetros(
                lat1: previo.lat, lon1: previo.lon,
                lat2: lat, lon2: lon
            )
        }

        if alt > altMax { altMax = alt }
        if alt < altMin { altMin = alt }

        puntos.append(punto)
        ultimoPunto = punto
    }

    /// Cierra el vuelo y devuelve los datos listos para enviar.
    func cerrar(aterrizaje: String?, pasajero: PasajeroAsignado?) -> [String: Any]? {
        guard let inicio = inicio, !puntos.isEmpty else { return nil }

        let fin = Date()
        let duracion = Int(fin.timeIntervalSince(inicio))
        let altMinFinal = altMin == .greatestFiniteMagnitude ? 0 : altMin

        var meta: [String: Any] = [
            "uid": identificador(inicio: inicio),
            "inicio_ms": Int64(inicio.timeIntervalSince1970 * 1000),
            "fin_ms": Int64(fin.timeIntervalSince1970 * 1000),
            "duracion_seg": duracion,
            "distancia_m": distanciaM,
            "alt_max_msnm": altMax,
            "alt_min_msnm": altMinFinal,
            "desnivel_m": max(0, altMax - altMinFinal),
            "despegue_nombre": despegueNombre ?? NSNull(),
            "aterrizaje_nombre": aterrizaje ?? NSNull(),
            "imprevisto": aterrizaje == nil ? 1 : 0,
            "track": puntos.map { punto -> [String: Any] in
                var d: [String: Any] = [
                    "t": punto.t,
                    "lat": punto.lat,
                    "lon": punto.lon,
                    "alt": punto.alt,
                    "vh": punto.vh,
                    "vv": punto.vv,
                    "rumbo": punto.rumbo,
                    "prec": punto.prec
                ]
                // El AGL solo se escribe si existe: no ensuciar los vuelos
                // donde el terreno no se pudo resolver.
                if let a = punto.agl { d["agl"] = a }
                return d
            }
        ]

        if let p = pasajero {
            meta["pasajero"] = p.nombre
            meta["pasajero_servicios"] = p.servicios
        }

        return meta
    }

    /// Identificador del vuelo: cédula + fecha y hora de inicio.
    ///
    /// El formato es el mismo que usa Android para que el servidor no tenga
    /// que distinguir de dónde viene: `79734529_vuelo_20261213_102336`.
    private func identificador(inicio: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd_HHmmss"
        f.timeZone = TimeZone(identifier: "America/Bogota")
        let cedula = PerfilStore.leer().cedula
        return "\(cedula)_vuelo_\(f.string(from: inicio))"
    }
}
