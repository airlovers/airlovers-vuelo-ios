import Foundation
import CoreLocation

/// Transmisor de presencia: manda la posición al servidor mientras el piloto
/// está en tierra, para que el máster, el asignador y el restaurante lo vean.
///
/// POR QUÉ EXISTE
/// La app de iOS, en su primera escritura, solo subía el vuelo al terminar.
/// El servidor no sabía nada del piloto hasta que aterrizaba: no aparecía en
/// el mapa en vivo, el asignador no lo veía presente y el restaurante tampoco.
/// Android lleva este mismo transmisor desde el principio (`TransmisorVivo.kt`).
///
/// CADENCIA
/// Una señal cada 5 s como máximo mientras está en tierra. En vuelo NO se
/// manda presencia: el vuelo se sube al aterrizar y las señales en vivo se
/// mandan aparte. Un solo filtro de tiempo, aquí, nunca en dos sitios: en
/// Android los dos filtros encadenados dejaban huecos de 10 s y el detector
/// no podía medir la racha de despegue (20/12/2026).
final class TransmisorPresencia {

    /// Endpoint del servidor. El de Android, para que ambos escriban en la
    /// misma tabla `en_vivo`.
    private static let ruta = "/vuelos/api/vivo"

    /// Mínimo entre señales. Un solo filtro: el del servidor también descarta.
    private static let intervalo: TimeInterval = 5

    private var ultimoEnvioMs: Int64 = 0
    private var enviando = false
    private let cola = DispatchQueue(label: "org.airlovers.vuelo.presencia")

    init() {}

    /// Ofrece un punto al servidor. Descarta si aún no toca o si hay un envío
    /// en curso (mejor perder un punto que acumular peticiones atrasadas).
    func ofrecer(
        cedula: String,
        nombre: String,
        lat: Double,
        lon: Double,
        altMsnm: Double,
        velKmh: Double,
        rumbo: Double,
        geocercaNombre: String?,
        geocercaTipo: String?,
        aglM: Double?,
        terrenoMsnm: Double?
    ) {
        let ahora = Int64(Date().timeIntervalSince1970 * 1000)
        let ultimo = ultimoEnvioMs

        cola.async { [weak self] in
            guard let self = self else { return }
            guard !self.enviando else { return }
            // El intervalo se mide contra el reloj del sistema, igual que en
            // Android: es el que manda de verdad.
            guard ahora - ultimo >= Int64(Self.intervalo * 1000) else { return }
            self.ultimoEnvioMs = ahora
            self.enviando = true

            // UID de presencia: prefijo "presencia" y la cédula. El servidor
            // distingue estas señales de las de un vuelo en curso.
            let uid = "presencia_\(cedula)"

            var cuerpo: [String: Any] = [
                "uid": uid,
                "piloto_cedula": cedula,
                "piloto_nombre": nombre,
                "lat": lat,
                "lon": lon,
                "alt": altMsnm,
                "vel_kmh": velKmh,
                "rumbo": rumbo,
                "ts_ms": ahora
            ]
            cuerpo["geocerca_nombre"] = geocercaNombre ?? NSNull()
            cuerpo["geocerca_tipo"] = geocercaTipo ?? NSNull()
            cuerpo["agl_m"] = aglM ?? NSNull()
            cuerpo["terreno_msnm"] = terrenoMsnm ?? NSNull()

            Task {
                defer {
                    self.cola.async { self.enviando = false }
                }
                do {
                    _ = try await Servidor.post(Self.ruta, cuerpo: cuerpo, timeout: 10)
                } catch {
                    // Nunca interrumpir nada por un fallo de red: la presencia
                    // es informativa, el vuelo es lo que importa.
                }
            }
        }
    }

    /// Al empezar un vuelo se deja de mandar presencia y se olvida el
    /// contador: al aterrizar vuelve a mandar de inmediato.
    func reiniciar() {
        cola.async { [weak self] in
            self?.ultimoEnvioMs = 0
        }
    }
}
