//
//  ServicioUbicacion.swift
//  AirloversVuelo
//
//  El corazón de la app: mantiene el GPS encendido en segundo plano y decide
//  cuándo empieza y termina un vuelo.
//
//  ES EL PORT DE FlightLogService.kt, PERO iOS ES OTRO MUNDO
//  ────────────────────────────────────────────────────────
//  Android deja un servicio corriendo indefinidamente. iOS NO: si la app no
//  está haciendo algo que el sistema considere legítimo, la suspende. Lo que
//  permite mantener el GPS vivo es:
//
//    · `allowsBackgroundLocationUpdates = true`
//    · `pausesLocationUpdatesAutomatically = false`
//    · el modo "location" declarado en Info.plist
//    · y un indicador azul visible, que el piloto verá mientras vuela
//
//  Si falta cualquiera de los cuatro, iOS apaga el GPS a los pocos minutos y
//  el vuelo se pierde. Por eso están los cuatro y por eso se explica aquí:
//  es lo primero que se rompe si alguien toca el Info.plist sin saber.
//

import Foundation
import CoreLocation
import UIKit

/// Lo que la pantalla necesita saber para dibujarse.
struct EstadoVisible {
    var grabando = false
    var fase = "En tierra"
    var lat: Double = 0
    var lon: Double = 0
    var altitud: Double = 0
    var agl: Double?
    var velocidad: Double = 0
    var puntos = 0
    var minutos = 0
    var pasajero: PasajeroAsignado?
    var geocercasCargadas = 0
    var sinTerreno = false
}

final class ServicioUbicacion: NSObject, ObservableObject {

    static let compartido = ServicioUbicacion()

    // MARK: - Publicado a la interfaz

    @Published private(set) var estado = EstadoVisible()

    // MARK: - Piezas

    private let manager = CLLocationManager()
    private let detector: DetectorVuelo
    private let terreno = Terreno()
    private let escritor = EscritorTrack()
    private let avisos = Avisos()

    /// Presencia en tierra para el máster, el asignador y el restaurante.
    private let presencia = TransmisorPresencia()

    private var config: ConfiguracionSitio
    private var geocercas: [Geocerca] = []

    private var vueloEnCurso = false
    private var horaArranque: Date?
    private var horaDespegue: Date?
    private var despegueNombre: String?
    private var pasajeroActual: PasajeroAsignado?

    /// Última consulta del pasajero, para no pedirla cada segundo.
    private var ultimaConsultaPasajero: Date = .distantPast
    private var consultandoPasajero = false

    /// Se avisa una sola vez si el terreno no está resolviéndose.
    private var avisadoSinTerreno = false

    /// Altitud y hora de la lectura anterior, para calcular la velocidad
    /// vertical (CoreLocation no la da).
    private var ultimaAltura: Double?
    private var ultimaAlturaHora: Date?

    // MARK: - Ciclo de vida

    override private init() {
        config = ClienteSitio.configuracionGuardada()
        detector = DetectorVuelo(config: ClienteSitio.configuracionGuardada())
        super.init()

        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 1        // un punto por metro, como Android
        manager.activityType = .otherNavigation
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.requestAlwaysAuthorization()
    }

    // MARK: - Arrancar y parar

    /// Enciende la bitácora. Pide geocercas y configuración antes de empezar.
    func iniciar() async {
        let preparado = await ClienteSitio.preparar()
        geocercas = preparado.geocercas
        config = preparado.config
        detector.aplicarConfiguracion(config)
        detector.cargarGeocercasDespegue(geocercas)
        detector.reiniciar()

        horaArranque = Date()

        await MainActor.run {
            estado.grabando = true
            estado.fase = "En tierra"
            estado.geocercasCargadas = geocercas.filter { $0.tipo == "DESPEGUE" }.count
        }

        manager.startUpdatingLocation()
        avisos.anunciarBitacoraLista(
            conGeocercas: geocercas.filter { $0.tipo == "DESPEGUE" }.count
        )
    }

    /// Cierra la bitácora si lleva demasiado abierta sin volar, o un vuelo
    /// si lleva demasiadas horas en el aire.
    ///
    /// Pasa de verdad: el piloto aterriza, se va a almorzar y el teléfono se
    /// queda grabando hasta la noche. Sin esto se acaba la batería y el
    /// servidor recibe un track de 8 horas de una persona sentada.
    private func revisarCierrePorHora() {
        guard let inicio = horaDespegue else {
            // Sin vuelo, pero grabando: se apaga a las 6 horas de bitácora.
            if let arranque = horaArranque,
               Date().timeIntervalSince(arranque) > 6 * 3600 {
                avisos.avisarCierrePorHora("Bitácora cerrada automáticamente.")
                detener()
            }
            return
        }

        // Un parapente no está 3 horas en el aire. Si pasa, algo se quedó
        // abierto: se cierra y se sube lo grabado.
        if Date().timeIntervalSince(inicio) > 3 * 3600 {
            avisos.avisarCierrePorHora("Vuelo cerrado automáticamente por duración.")
            cerrarVuelo(motivo: "Cierre automático por duración")
            detener()
        }
    }

    /// Apaga la bitácora. Si hay un vuelo abierto se cierra y se sube.
    func detener() {
        manager.stopUpdatingLocation()

        if vueloEnCurso {
            cerrarVuelo(motivo: "Bitácora detenida a mano")
        }

        DispatchQueue.main.async {
            self.estado.grabando = false
            self.estado.fase = "Detenida"
        }
    }

    // MARK: - Vuelo

    private func abrirVuelo(motivo: String) {
        vueloEnCurso = true
        horaDespegue = Date()

        // El despegue validado lo decide el detector; aquí solo se nombra.
        despegueNombre = motivo

        escritor.iniciar(despegue: motivo)

        DispatchQueue.main.async {
            self.estado.fase = "En vuelo"
            self.estado.puntos = 0
        }

        // Pasajero: se consulta en segundo plano y no frena la grabación.
        consultarPasajero(anunciar: true)
        avisos.anunciarDespegue(zona: motivo, pasajero: pasajeroActual)
    }

    private func cerrarVuelo(motivo: String) {
        guard vueloEnCurso else { return }

        let duracion = horaDespegue.map { Int(Date().timeIntervalSince($0)) } ?? 0

        if let meta = escritor.cerrar(aterrizaje: motivo, pasajero: pasajeroActual) {
            Task.detached(priority: .utility) {
                await Subidor.subir(meta: meta)
            }
        }

        vueloEnCurso = false
        horaDespegue = nil
        despegueNombre = nil
        detector.reiniciar()

        // REGLA DE JAVI (19/12/2026) — al aterrizar, el pasajero YA VOLÓ.
        //
        // El vuelo terminó: ese cliente se bajó. Si el piloto vuelve a
        // despegar, lleva a otro. Sin esto el nombre se quedaba pegado y el
        // segundo vuelo heredaba al primero; pasó el 19/12 en Android y el
        // segundo vuelo salió con el pasajero equivocado.
        pasajeroActual = nil

        DispatchQueue.main.async {
            self.estado.fase = "En tierra"
            self.estado.puntos = 0
            self.estado.minutos = 0
            self.estado.pasajero = nil
        }

        avisos.anunciarAterrizaje(
            zona: motivo,
            duracionSeg: duracion,
            distanciaM: escritor.distanciaM
        )
    }

    // MARK: - Pasajero

    private func consultarPasajero(anunciar: Bool) {
        guard !consultandoPasajero else { return }
        consultandoPasajero = true
        ultimaConsultaPasajero = Date()

        let cedula = PerfilStore.leer().cedula
        guard !cedula.isEmpty else {
            consultandoPasajero = false
            return
        }

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            defer { self.consultandoPasajero = false }

            do {
                let datos = try await Servidor.get(
                    "/vuelos/api/mi-pasajero?piloto=\(cedula)",
                    timeout: 8
                )
                let resp = try JSONDecoder().decode(RespuestaPasajero.self, from: datos)
                guard let nuevo = resp.pasajero else { return }

                await MainActor.run {
                    let cambió = nuevo.nombre != self.pasajeroActual?.nombre
                    self.pasajeroActual = nuevo
                    self.estado.pasajero = nuevo

                    // Solo se avisa si el vuelo sigue en curso: una respuesta
                    // que llega tarde, con el vuelo ya cerrado, no debe
                    // anunciar un cambio de pasajero que ya no existe.
                    if cambió && anunciar && self.vueloEnCurso {
                        self.avisos.anunciarCambioPasajero(nuevo)
                    }
                }

            } catch {
                // Sin red en el cerro: se mantiene el pasajero que ya se sabía.
            }
        }
    }
}

// MARK: - Core Location

extension ServicioUbicacion: CLLocationManagerDelegate {

    func locationManager(_ manager: CLLocationManager,
                         didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy <= 30 else { return }

        let terrenoM = terreno.altura(lat: loc.coordinate.latitude,
                                      lon: loc.coordinate.longitude)
        if terrenoM == nil {
            terreno.pedirSiHaceFalta(lat: loc.coordinate.latitude,
                                     lon: loc.coordinate.longitude)
            if !avisadoSinTerreno && vueloEnCurso {
                avisadoSinTerreno = true
            }
        }

        // Velocidad vertical: CoreLocation NO la da. Se calcula con la altura
        // de esta lectura y la anterior.
        //
        // Antes se pasaba `loc.verticalAccuracy`, que es el ERROR en metros,
        // no la velocidad: con un error de 5 m el detector creía que el piloto
        // subía a 5 m/s (corregido el 18/12/2026). Y si el punto anterior es
        // muy lejano o no existe, se deja 0: mejor no inventar una subida.
        let velV: Double = {
            guard let previa = ultimaAltura, let previaHora = ultimaAlturaHora else { return 0 }
            let dt = loc.timestamp.timeIntervalSince(previaHora)
            guard dt > 0.1, dt < 30 else { return 0 }
            return (loc.altitude - previa) / dt
        }()
        ultimaAltura = loc.altitude
        ultimaAlturaHora = loc.timestamp

        let muestra = Muestra(
            lat: loc.coordinate.latitude,
            lon: loc.coordinate.longitude,
            altMsnm: loc.altitude,
            velHkmh: max(0, loc.speed) * 3.6,
            velVms: velV,
            rumbo: loc.course >= 0 ? loc.course : 0,
            precisionM: loc.horizontalAccuracy,
            hora: loc.timestamp,
            terrenoMsnm: terrenoM,
            errorVerticalM: loc.verticalAccuracy > 0 ? loc.verticalAccuracy : nil
        )

        let evento = detector.procesar(muestra)

        // ── Presencia en tierra ─────────────────────────────────────────
        // Mientras no hay vuelo se manda la posición cada 5 s: sin esto el
        // piloto no aparece en el mapa en vivo, el asignador lo ve ausente y
        // el restaurante no sabe que está esperando. Un solo filtro de
        // tiempo, dentro del transmisor (igual que Android).
        if !vueloEnCurso {
            let perfil = PerfilStore.leer()
            if !perfil.cedula.isEmpty {
                let zona = geocercas.first {
                    $0.contiene(lat: muestra.lat, lon: muestra.lon)
                }
                presencia.ofrecer(
                    cedula: perfil.cedula,
                    nombre: perfil.nombre,
                    lat: muestra.lat,
                    lon: muestra.lon,
                    altMsnm: muestra.altMsnm,
                    velKmh: muestra.velHkmh,
                    rumbo: muestra.rumbo,
                    geocercaNombre: zona?.nombre,
                    geocercaTipo: zona?.tipo,
                    aglM: detector.ultimaAglM,
                    terrenoMsnm: terrenoM
                )
            }
        } else {
            presencia.reiniciar()
        }

        switch evento?.tipo {
        case .despegue:
            abrirVuelo(motivo: evento?.detalle ?? "Despegue")
        case .aterrizaje:
            cerrarVuelo(motivo: evento?.detalle ?? "Aterrizaje")
        case .none:
            break
        }

        // Punto del track, solo si hay vuelo en curso.
        if vueloEnCurso {
            escritor.agregar(
                lat: muestra.lat, lon: muestra.lon,
                alt: muestra.altMsnm,
                agl: detector.ultimaAglM,
                vh: muestra.velHkmh, vv: velV,
                rumbo: muestra.rumbo,
                precision: muestra.precisionM,
                hora: muestra.hora
            )
        }

        // Cierre automático si lleva demasiado.
        revisarCierrePorHora()

        // Consulta del pasajero cada 45 s, como Android.
        if Date().timeIntervalSince(ultimaConsultaPasajero) >= 45 {
            consultarPasajero(anunciar: true)
        }

        let agl = detector.ultimaAglM
        let puntos = escritor.puntos.count
        let minutos = horaDespegue.map { Int(Date().timeIntervalSince($0) / 60) } ?? 0

        DispatchQueue.main.async {
            self.estado.lat = muestra.lat
            self.estado.lon = muestra.lon
            self.estado.altitud = muestra.altMsnm
            self.estado.agl = agl
            self.estado.velocidad = muestra.velHkmh
            self.estado.puntos = puntos
            self.estado.minutos = minutos
            self.estado.sinTerreno = agl == nil
        }
    }

    func locationManager(_ manager: CLLocationManager,
                         didFailWithError error: Error) {
        // Sin GPS no hay nada que hacer salvo esperar. No se avisa por voz:
        // un pitido de error en pleno vuelo distrae más de lo que ayuda.
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedAlways:
            if estado.grabando { manager.startUpdatingLocation() }
        case .denied, .restricted:
            DispatchQueue.main.async {
                self.estado.fase = "Sin permiso de ubicación"
                self.estado.grabando = false
            }
        default:
            break
        }
    }
}
