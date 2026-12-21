//
//  Servidor.swift
//  AirloversVuelo
//
//  Dirección del servidor del club.
//
//  POR QUÉ EXISTE ESTE ARCHIVO
//  En Android el dominio estaba escrito a mano en 14 sitios: geocercas,
//  configuración, pasajero, transmisión, subida, diagnóstico, panel. Cuando el
//  club pase a su propio dominio habría que tocar los 14 y publicar versión
//  nueva. Aquí nace centralizado desde el primer día: **este archivo es el
//  único sitio del proyecto donde aparece un dominio**.
//
//  Y no basta con cambiar la constante: una app ya instalada sigue apuntando
//  a donde apuntaba. Por eso el flujo es:
//
//    1. La app arranca con la dirección por defecto de aquí.
//    2. Pide al servidor `/vuelos/api/configuracion`, que devuelve también
//       `servidor` si el club se mudó de dominio.
//    3. Guarda la nueva y la usa para todo lo demás.
//
//  Así un cambio de dominio se resuelve cambiando una fila en la base del
//  servidor, sin publicar app nueva. La constante solo sirve para el primer
//  arranque de un teléfono recién instalado.
//

import Foundation

/// Dirección del servidor del club y utilidades para hablar con él.
enum Servidor {

    /// Dirección por defecto. Solo se usa en el primer arranque de un teléfono
    /// nuevo y cuando el servidor no contesta con una dirección propia.
    ///
    /// ⚠️ ÚNICO sitio del proyecto donde aparece un dominio.
    ///
    /// Dominio propio del club desde el 18/12/2026, con su certificado SSL
    /// emitido. airlovers.org sigue sirviendo la misma API como respaldo.
    static let porDefecto = "https://clubalasdoradas.org"

    /// Token de la API. Va en todas las peticiones.
    static let token = "airlovers-vuelos-2026"

    private static let prefs = UserDefaults.standard
    private static let claveBase = "servidor_base"

    /// Dirección vigente: la que devolvió el servidor, o la de por defecto.
    static var base: String {
        get {
            let guardada = prefs.string(forKey: claveBase) ?? ""
            return guardada.isEmpty ? porDefecto : guardada
        }
        set {
            // Se normaliza: sin barra final, para que las rutas se armen bien.
            var limpia = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            while limpia.hasSuffix("/") { limpia.removeLast() }
            if limpia.isEmpty { return }
            prefs.set(limpia, forKey: claveBase)
        }
    }

    /// Comprueba que la dirección guardada sigue viva y, si no, se pasa a la
    /// de por defecto.
    ///
    /// Mismo caso que en Android el 19/12/2026: un teléfono con el dominio
    /// viejo guardado se quedaba atascado en «Unable to resolve host» sin
    /// forma de recuperarse. Aquí se prueba el guardado y, si no responde,
    /// el de por defecto.
    ///
    /// No se llama en cada petición: solo al arrancar la bitácora y antes de
    /// reintentar subidas pendientes.
    static func verificar() async -> String {
        let actual = base
        if actual == porDefecto { return actual }

        if await responde(actual) { return actual }
        if await responde(porDefecto) {
            base = porDefecto
            return porDefecto
        }
        return actual
    }

    /// ¿Responde el servidor en esa dirección? Petición mínima, 4 s.
    private static func responde(_ direccion: String) async -> Bool {
        guard let url = URL(string: "\(direccion)/vuelos/api/configuracion") else {
            return false
        }
        var peticion = URLRequest(url: url)
        peticion.httpMethod = "GET"
        peticion.timeoutInterval = 4
        peticion.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        do {
            let (_, respuesta) = try await URLSession.shared.data(for: peticion)
            guard let http = respuesta as? HTTPURLResponse else { return false }
            return (200...299).contains(http.statusCode)
        } catch {
            return false
        }
    }

    /// Arma una URL absoluta para una ruta del servidor de vuelos.
    ///
    /// - Parameter ruta: ruta empezando por `/`, por ejemplo `/vuelos/api/geocercas`
    static func url(_ ruta: String) -> URL? {
        let camino = ruta.hasPrefix("/") ? ruta : "/" + ruta
        return URL(string: base + camino)
    }

    /// Petición GET autenticada a una ruta del servidor.
    ///
    /// Es `async` y usa `URLSession` compartida. Los tiempos son cortos a
    /// propósito: en el cerro la red es mala y esperar 30 s bloquea la
    /// bitácora sin necesidad.
    static func get(_ ruta: String, timeout: TimeInterval = 10) async throws -> Data {
        guard let url = url(ruta) else {
            throw ErrorServidor.urlInvalida(ruta)
        }

        var peticion = URLRequest(url: url)
        peticion.httpMethod = "GET"
        peticion.timeoutInterval = timeout
        peticion.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (datos, respuesta) = try await URLSession.shared.data(for: peticion)

        guard let http = respuesta as? HTTPURLResponse else {
            throw ErrorServidor.respuestaInvalida
        }
        guard (200...299).contains(http.statusCode) else {
            throw ErrorServidor.http(http.statusCode, String(data: datos, encoding: .utf8))
        }
        return datos
    }

    /// Petición POST con cuerpo JSON.
    static func post(
        _ ruta: String,
        cuerpo: [String: Any],
        timeout: TimeInterval = 20
    ) async throws -> Data {
        guard let url = url(ruta) else {
            throw ErrorServidor.urlInvalida(ruta)
        }

        var peticion = URLRequest(url: url)
        peticion.httpMethod = "POST"
        peticion.timeoutInterval = timeout
        peticion.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        peticion.setValue("application/json", forHTTPHeaderField: "Content-Type")

        peticion.httpBody = try JSONSerialization.data(
            withJSONObject: cuerpo,
            options: []
        )

        let (datos, respuesta) = try await URLSession.shared.data(for: peticion)

        guard let http = respuesta as? HTTPURLResponse else {
            throw ErrorServidor.respuestaInvalida
        }
        guard (200...299).contains(http.statusCode) else {
            throw ErrorServidor.http(http.statusCode, String(data: datos, encoding: .utf8))
        }
        return datos
    }

    enum ErrorServidor: LocalizedError {
        case urlInvalida(String)
        case respuestaInvalida
        case http(Int, String?)

        var errorDescription: String? {
            switch self {
            case .urlInvalida(let r):
                return "Dirección inválida: \(r)"
            case .respuestaInvalida:
                return "El servidor no devolvió una respuesta válida"
            case .http(let codigo, let cuerpo):
                return "El servidor respondió \(codigo)\(cuerpo.map { ": \($0.prefix(120))" } ?? "")"
            }
        }
    }
}
