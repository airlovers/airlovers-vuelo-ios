//
//  DetectorVuelo.swift
//  AirloversVuelo
//
//  Decide cuándo empieza y cuándo termina un vuelo.
//
//  Es el PORT del FlightDetector.kt de Android, con las mismas reglas que se
//  ajustaron en campo durante diciembre de 2026. Cada bloque lleva la fecha y
//  el motivo por el que existe, porque cada regla salió de un fallo real:
//  si alguien las "simplifica" sin leer esto, vuelven los fantasmas.
//
//  RESUME DE LAS REGLAS
//  ───────────────────
//  DESPEGUE — basta con UNO de dos caminos:
//    A) velocidad > 12 km/h y rumbo entre 50° y 180°, sostenido 15 s.
//       El rumbo separa un despegue real del kiting y de las carreras de
//       Javi por el despegue (13 y 14/12/2026).
//    B) ganancia de 20 m de altura sobre el terreno en 15 s, aunque la
//       velocidad horizontal sea cero. Con viento fuerte el ala sube al
//       piloto sin avanzar, a veces en reversa (14/12/2026).
//
//  ATERRIZAJE — hace falta velocidad baja Y estar cerca del suelo:
//    · velocidad < 2 km/h durante 5 muestras seguidas, o
//    · velocidad < 2 km/h durante 10 s en el mismo sitio (radio 5 m),
//    · y en ambos casos la altura sobre el terreno tiene que ser menor que
//      el umbral (20 m) y ser un dato CREÍBLE.
//    Si no hay dato de terreno, NO se cierra: se sigue grabando el mismo
//    track. Un vuelo partido en dos pierde el tramo intermedio (13/12/2026).
//

import Foundation
import CoreLocation

/// Estado del detector.
enum EstadoVuelo {
    case enTierra
    case enVuelo
}

/// Lo que devuelve el detector cuando cambia el estado.
struct EventoVuelo {
    enum Tipo {
        case despegue
        case aterrizaje
    }
    let tipo: Tipo
    let hora: Date
    /// Texto con el motivo, para la bitácora y para el servidor.
    let detalle: String
}

/// Una muestra de GPS lista para evaluar.
///
/// Es una clase propia y no `CLLocation` para que el detector sea puro y se
/// pueda probar sin GPS.
struct Muestra {
    let lat: Double
    let lon: Double
    let altMsnm: Double
    let velHkmh: Double
    let velVms: Double
    let rumbo: Double
    let precisionM: Double
    let hora: Date
    /// Altura del terreno bajo el piloto, en msnm. nil si no hay DEM.
    let terrenoMsnm: Double?
    /// Error vertical de la lectura, en metros. Decide si la altura sirve.
    let errorVerticalM: Double?
}

final class DetectorVuelo {

    // MARK: Configuración (llega del servidor)

    private var config: ConfiguracionSitio

    init(config: ConfiguracionSitio) {
        self.config = config
    }

    func aplicarConfiguracion(_ c: ConfiguracionSitio) {
        config = c
    }

    // MARK: Estado

    private(set) var estado: EstadoVuelo = .enTierra
    private var horaDespegue: Date?

    /// Despegues conocidos del sitio. Sin ellos no se abre ningún vuelo: es
    /// lo que evita que la app empiece a grabar en el carro o caminando.
    private var geocercasDespegue: [Geocerca] = []

    /// Despegue recordado: el piloto estuvo dentro hace poco y luego aceleró.
    /// El parapente se despega cuesta abajo y a los 5-10 s ya salió del
    /// polígono, así que exigir las dos cosas a la vez hacía que no se
    /// detectara nunca (28/11/2026).
    private var despegueRecordado: Geocerca?
    private var despegueRecordadoHora: Date?
    private let ventanaDespegueSeg: TimeInterval = 60

    /// Muestras seguidas por encima del umbral de despegue.
    private var seguidasRapidas = 0
    /// Muestras seguidas por debajo del umbral de aterrizaje.
    private var seguidasLentas = 0

    /// Racha de velocidad y rumbo válidos, para exigir 15 s sostenidos.
    private var rachaDesde: Date?
    private var rachaHasta: Date?

    /// ¿Se vio el rumbo de despegue en algún momento de la racha?
    /// No se exige que se mantenga: basta con que aparezca una vez.
    private var rumboVistoEnRacha = false

    /// ¿El piloto venía del suelo?
    ///
    /// Un despegue empieza quieto o casi. Un aterrizaje viene de volar, con la
    /// velocidad ya alta y bajando. Sin esta comprobación, pasar por una
    /// geocerca de despegue mientras se aterriza abre un vuelo fantasma: el
    /// 20/12/2026 en Android se abrió un vuelo de 20 puntos cruzando el
    /// despegue intermedio a 18 km/h en plena bajada.
    private var veniaDelSuelo = false

    /// Ancla de la regla de quietud: dónde se paró y desde cuándo.
    private var anclaQuieto: CLLocationCoordinate2D?
    private var quietoDesde: Date?

    /// Últimas alturas, para medir la ganancia del despegue vertical.
    private var alturasRecientes: [(hora: Date, alt: Double)] = []

    /// Altura sobre el terreno de la última muestra, para pantalla y diagnóstico.
    private(set) var ultimaAglM: Double?

    // MARK: Geocercas

    func cargarGeocercasDespegue(_ todas: [Geocerca]) {
        geocercasDespegue = todas.filter { $0.tipo == "DESPEGUE" }
    }

    /// Despegue cuyo polígono o círculo contiene el punto.
    private func despegueEn(lat: Double, lon: Double) -> Geocerca? {
        geocercasDespegue.first { $0.contiene(lat: lat, lon: lon) }
    }

    // MARK: Evaluación

    /// Procesa una muestra. Devuelve un evento SOLO cuando cambia el estado.
    func procesar(_ m: Muestra) -> EventoVuelo? {
        // Lecturas imprecisas: ensucian los contadores y no aportan nada.
        if m.precisionM > 30 { return nil }

        // El AGL se calcula aquí una vez y se guarda: lo usan las dos reglas
        // y además se sube con el punto del track.
        let agl: Double? = {
            guard let terreno = m.terrenoMsnm else { return nil }
            let a = m.altMsnm - terreno
            return a < 0 ? 0 : a
        }()
        ultimaAglM = agl

        switch estado {
        case .enTierra:
            return evaluarDespegue(m, agl: agl)
        case .enVuelo:
            return evaluarAterrizaje(m, agl: agl)
        }
    }

    // MARK: Despegue

    private func evaluarDespegue(_ m: Muestra, agl: Double?) -> EventoVuelo? {
        // No se despega desde el aire (13/12/2026): un vuelo se cerró por
        // error a 3.118 m y la app lo reabrió como despegue nuevo al pasar
        // por el radio del despegue intermedio a 19 km/h.
        if let a = agl, a > config.agl_despegue_m {
            seguidasRapidas = 0
            reiniciarRacha()
            return nil
        }

        let dentroAhora = despegueEn(lat: m.lat, lon: m.lon)
        if let d = dentroAhora {
            despegueRecordado = d
            despegueRecordadoHora = m.hora
        }

        // ── Camino A: VELOCIDAD sostenida + rumbo visto ────────────────
        // REGLA DE JAVI (19/12/2026) — el filtro anterior rompía el despegue.
        //
        // Se exigía «rumbo 50-180 sostenido 15 s» para que el kiting y las
        // carreras no abrieran vuelos. En campo dejó de detectar despegues
        // reales: el piloto despegó del oficial a las 10:48 y la app no abrió
        // nada. Sus rumbos fueron 180°, 199°, 330°, 27°, 45° — solo uno en
        // rango. Un parapente que despega gira y se orienta.
        //
        // Ahora:
        //   · la VELOCIDAD sí tiene que sostenerse 15 s (una carrera se acaba)
        //   · el rumbo solo tiene que aparecer UNA VEZ en esos 15 s
        // El kiting va siempre al oeste-noroeste y nunca toca 50-180, así que
        // la protección contra los vuelos fantasma se mantiene.
        let rapido = m.velHkmh > config.velocidad_despegue_kmh
        let rumboEnRango = m.rumbo >= config.rumbo_min && m.rumbo <= config.rumbo_max

        // Se recuerda si venía lento: un despegue empieza desde el suelo.
        if !rapido { veniaDelSuelo = true }

        if rapido {
            if rachaDesde == nil { rachaDesde = m.hora }
            rachaHasta = m.hora
            seguidasRapidas += 1
            if rumboEnRango { rumboVistoEnRacha = true }
        } else {
            reiniciarRacha()
            seguidasRapidas = 0
            if dentroAhora == nil { despegueRecordado = nil }
        }

        // ── Camino B: despegue vertical (viento fuerte) ─────────────────
        let vertical = dentroAhora != nil && gananciaVertical(m)

        let rachaCumplida: Bool = {
            guard let ini = rachaDesde, let fin = rachaHasta else { return false }
            return fin.timeIntervalSince(ini) >= Double(config.segundos_despegue)
        }()

        let cumpleA = seguidasRapidas >= 2 && rachaCumplida && rumboVistoEnRacha && veniaDelSuelo
        let cumpleB = vertical

        guard cumpleA || cumpleB else { return nil }

        // ¿Sirve el despegue recordado? Solo si fue hace poco.
        let recordado = despegueRecordado
        let vigente: Bool = {
            guard let r = recordado, let h = despegueRecordadoHora else { return false }
            return m.hora.timeIntervalSince(h) <= ventanaDespegueSeg
        }()

        guard dentroAhora != nil || vigente else {
            seguidasRapidas = 0
            reiniciarRacha()
            return nil
        }

        let zona = dentroAhora ?? recordado
        let nombre: String
        if cumpleB, let z = zona {
            nombre = "Despegue vertical en \(z.nombre)"
        } else if let z = zona {
            nombre = "Despegue en \(z.nombre)"
        } else {
            nombre = "Despegue no reconocido"
        }

        estado = .enVuelo
        horaDespegue = m.hora
        seguidasRapidas = 0
        veniaDelSuelo = false
        seguidasLentas = 0
        reiniciarRacha()
        despegueRecordado = nil

        return EventoVuelo(tipo: .despegue, hora: m.hora, detalle: nombre)
    }

    // MARK: Aterrizaje

    private func evaluarAterrizaje(_ m: Muestra, agl: Double?) -> EventoVuelo? {
        let lento = m.velHkmh < config.velocidad_aterrizaje_kmh

        // ¿Se puede confiar en la altura vertical de esta lectura?
        let alturaFiable: Bool = {
            guard let err = m.errorVerticalM else { return false }
            return err < 25
        }()

        // Sin dato de altura NO se cierra (13/12/2026). Un vuelo que tarda en
        // cerrar es mejor que un vuelo partido en dos con un tramo perdido.
        let cercaDelSuelo = agl != nil && agl! < config.agl_aterrizaje_m
        let alturaConocida = agl != nil && alturaFiable

        // Camino A: muestras seguidas lentas y bajas.
        if lento && cercaDelSuelo && alturaConocida {
            seguidasLentas += 1
        } else {
            seguidasLentas = 0
        }

        // Camino B: quieto en el mismo sitio, dentro de un radio de 5 m.
        let segundosQuieto = seguirQuietud(m, quieto: lento && cercaDelSuelo && alturaConocida)

        let porMuestras = seguidasLentas >= 5
        let porQuietud = segundosQuieto >= Double(config.segundos_quieto)

        // Está quieto pero alto: no está aterrizando, está planeando clavado
        // o el GPS se congeló en vuelo. Se cancela la cuenta.
        if let a = agl, a >= config.agl_aterrizaje_m {
            olvidarAnclaQuieto()
        }

        guard porMuestras || porQuietud else { return nil }

        let detalle: String
        if porMuestras {
            detalle = "Velocidad por debajo de \(config.velocidad_aterrizaje_kmh) km/h en 5 reportes y \(Int(agl ?? 0)) m sobre el terreno"
        } else {
            detalle = "Quieto \(Int(segundosQuieto))s sin moverse más de 5 m y \(Int(agl ?? 0)) m sobre el terreno"
        }

        estado = .enTierra
        seguidasLentas = 0
        seguidasRapidas = 0
        olvidarAnclaQuieto()
        horaDespegue = nil

        return EventoVuelo(tipo: .aterrizaje, hora: m.hora, detalle: detalle)
    }

    // MARK: Ayudas

    private func reiniciarRacha() {
        rachaDesde = nil
        rachaHasta = nil
        rumboVistoEnRacha = false
    }

    /// Ganancia de altura sobre el terreno dentro de la ventana.
    ///
    /// Se compara contra la más baja de la ventana, no punto contra punto: el
    /// error vertical de un GPS de móvil es de 10-20 m y punto contra punto
    /// sería ruido puro.
    private func gananciaVertical(_ m: Muestra) -> Bool {
        alturasRecientes.append((m.hora, m.altMsnm))

        let corte = m.hora.addingTimeInterval(-Double(config.ventana_vertical_seg))
        alturasRecientes.removeAll { $0.hora < corte }

        guard let primera = alturasRecientes.first else { return false }
        let historia = m.hora.timeIntervalSince(primera.hora)
        if historia < 8 { return false }

        let masBaja = alturasRecientes.map(\.alt).min() ?? m.altMsnm
        return m.altMsnm - masBaja >= config.ganancia_vertical_m
    }

    /// Lleva la cuenta de cuánto tiempo lleva inmóvil. Devuelve los segundos.
    private func seguirQuietud(_ m: Muestra, quieto: Bool) -> Double {
        guard quieto else {
            olvidarAnclaQuieto()
            return 0
        }

        let aqui = CLLocationCoordinate2D(latitude: m.lat, longitude: m.lon)

        guard let ancla = anclaQuieto, let desde = quietoDesde else {
            anclaQuieto = aqui
            quietoDesde = m.hora
            return 0
        }

        let deriva = Geocerca.distanciaMetros(
            lat1: ancla.latitude, lon1: ancla.longitude,
            lat2: aqui.latitude, lon2: aqui.longitude
        )

        // Se movió más de 5 m: estaba caminando, no temblando el GPS.
        if deriva > 5 {
            anclaQuieto = aqui
            quietoDesde = m.hora
            return 0
        }

        return m.hora.timeIntervalSince(desde)
    }

    private func olvidarAnclaQuieto() {
        anclaQuieto = nil
        quietoDesde = nil
    }

    /// Vuelve al estado inicial. Se llama al cerrar un vuelo.
    func reiniciar() {
        estado = .enTierra
        seguidasRapidas = 0
        seguidasLentas = 0
        reiniciarRacha()
        olvidarAnclaQuieto()
        alturasRecientes.removeAll()
        horaDespegue = nil
        despegueRecordado = nil
        despegueRecordadoHora = nil
    }
}
