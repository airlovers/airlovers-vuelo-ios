//
//  ClienteSitio.swift
//  AirloversVuelo
//
//  Trae del servidor las geocercas y la configuración del sitio, y las guarda
//  en el teléfono para que la bitácora funcione sin red.
//
//  Es el port de GeocercasPorDefecto.kt y ConfiguracionVuelo.kt, unidos porque
//  hacen lo mismo: pedir una vez al arrancar, guardar en disco, usar lo
//  guardado si no hay red.
//
//  El error que esto evita, que ya pasó en Android: llamar a la red desde el
//  hilo principal. Lanza una excepción y la descarga falla EN SILENCIO: el
//  archivo se queda con la plantilla vacía y la app no tiene ninguna zona.
//  Por eso todo aquí es `async` y se llama desde una tarea, nunca desde la UI.
//

import Foundation

enum ClienteSitio {

    private static let prefs = UserDefaults.standard
    private static let claveGeocercas = "geocercas_json"
    private static let claveConfig = "configuracion_json"

    // MARK: - Geocercas

    /// Últimas geocercas guardadas. Vacío si nunca se descargaron.
    static func geocercasGuardadas() -> [Geocerca] {
        guard let crudo = prefs.string(forKey: claveGeocercas),
              let datos = crudo.data(using: .utf8),
              let resp = try? JSONDecoder().decode(RespuestaGeocercas.self, from: datos)
        else { return [] }
        return resp.geocercas
    }

    /// Descarga las geocercas y las guarda. Devuelve las nuevas.
    ///
    /// Si la descarga falla o devuelve lista vacía, se devuelven las guardadas:
    /// una respuesta vacía nunca debe borrar las zonas que ya había.
    @discardableResult
    static func sincronizarGeocercas() async -> [Geocerca] {
        let anteriores = geocercasGuardadas()

        do {
            let datos = try await Servidor.get("/vuelos/api/geocercas", timeout: 15)
            let resp = try JSONDecoder().decode(RespuestaGeocercas.self, from: datos)

            guard resp.ok, !resp.geocercas.isEmpty else {
                return anteriores
            }

            if let texto = String(data: datos, encoding: .utf8) {
                prefs.set(texto, forKey: claveGeocercas)
            }
            return resp.geocercas
        } catch {
            return anteriores
        }
    }

    // MARK: - Configuración

    /// Configuración vigente: la guardada o la de por defecto.
    static func configuracionGuardada() -> ConfiguracionSitio {
        guard let crudo = prefs.string(forKey: claveConfig),
              let datos = crudo.data(using: .utf8),
              let resp = try? JSONDecoder().decode(RespuestaConfiguracion.self, from: datos)
        else { return .porDefecto }
        return resp.configuracion
    }

    /// Descarga la configuración y la guarda.
    ///
    /// Si el servidor devuelve una dirección nueva (`servidor`), se guarda:
    /// así el club puede mudarse de dominio sin publicar app nueva.
    @discardableResult
    static func sincronizarConfiguracion() async -> ConfiguracionSitio {
        let anterior = configuracionGuardada()

        do {
            let datos = try await Servidor.get("/vuelos/api/configuracion", timeout: 10)
            let resp = try JSONDecoder().decode(RespuestaConfiguracion.self, from: datos)

            guard resp.ok else { return anterior }

            // ¿El servidor dice que vive en otra dirección?
            if let nuevo = resp.configuracion.servidor, !nuevo.isEmpty {
                Servidor.base = nuevo
            }

            if let texto = String(data: datos, encoding: .utf8) {
                prefs.set(texto, forKey: claveConfig)
            }

            // El servidor puede decir que vive en otra dirección (cambio de
            // dominio). Se guarda para todas las llamadas siguientes.
            if let nueva = resp.configuracion.servidor, !nueva.isEmpty,
               nueva != Servidor.base {
                Servidor.base = nueva
            }

            return resp.configuracion
        } catch {
            return anterior
        }
    }

    /// Trae todo lo que la bitácora necesita antes de empezar.
    ///
    /// Devuelve las geocercas y la configuración ya listas. Se llama al pulsar
    /// «Iniciar bitácora», no al abrir la app: así no gasta red ni batería si
    /// el piloto solo estaba mirando.
    static func preparar() async -> (geocercas: [Geocerca], config: ConfiguracionSitio) {
        // Antes de nada: comprobar que el dominio guardado responde. Si el
        // club cambió de dominio, esto se pasa al bueno y todo lo demás sigue.
        await Servidor.verificar()

        // La configuración primero: puede traer la dirección nueva del
        // servidor, y las geocercas tienen que pedirse a la dirección buena.
        let config = await sincronizarConfiguracion()
        let geocercas = await sincronizarGeocercas()
        return (geocercas, config)
    }
}
