//
//  Avisos.swift
//  AirloversVuelo
//
//  Lo que la app dice en voz alta.
//
//  Es el port de FlightAnnouncer.kt. En Android se usa el sintetizador del
//  sistema en español; aquí igual: `AVSpeechSynthesizer`. Javi pidió
//  expresamente que NO sea colombiana (16/12/2026): la del sistema, la que
//  suene más natural.
//
//  REGLA DE ORO
//  Nunca se habla encima de algo importante. Si el teléfono está reproduciendo
//  otra cosa o el piloto está en una llamada, se espera. Un aviso de vuelo no
//  vale una llamada perdida del cliente.
//
//  CÓMO SE ENCADENAN LOS MENSAJES
//  El sintetizador avisa por delegado cuando empieza y cuando termina una
//  frase; la cola avanza en el callback de «terminó». Antes se ponía
//  `hablando = false` justo después de `speak()`, así que la cola avanzaba
//  mientras la frase seguía sonando y dos avisos se pisaban (corregido el
//  18/12/2026).
//

import AVFoundation

final class Avisos: NSObject {

    private let sintetizador = AVSpeechSynthesizer()

    /// Cola de mensajes: se encolan para no pisarse unos a otros.
    private var cola: [String] = []
    private var hablando = false

    override init() {
        super.init()
        sintetizador.delegate = self
    }

    // MARK: - Voz

    /// La mejor voz en español instalada en el teléfono.
    ///
    /// Se prueba primero es-ES (la más neutra del sistema), luego es-MX y por
    /// último cualquier español. Apple mejora esas voces con cada versión de
    /// iOS, así que no se fija un nombre: se busca la mejor por idioma.
    private lazy var voz: AVSpeechSynthesisVoice? = {
        let preferencias = ["es-ES", "es-MX", "es-US", "es-AR", "es-CO"]
        for codigo in preferencias {
            if let v = AVSpeechSynthesisVoice(language: codigo) {
                return v
            }
        }
        return AVSpeechSynthesisVoice(language: "es")
    }()

    /// Habla un texto, encolándolo si ya se está hablando.
    ///
    /// - Parameter urgente: si es `true`, se corta lo que esté sonando. Se usa
    ///   solo para el aterrizaje, que el piloto necesita saber ya.
    func decir(_ texto: String, urgente: Bool = false) {
        guard !texto.isEmpty else { return }

        // El sintetizador se toca siempre en el hilo principal: hablarlo desde
        // una tarea de fondo provoca cortes en el audio.
        DispatchQueue.main.async {
            if urgente && self.sintetizador.isSpeaking {
                self.sintetizador.stopSpeaking(at: .immediate)
                self.cola.removeAll()
                self.hablando = false
            }

            self.cola.append(texto)
            self.hablarSiguiente()
        }
    }

    private func hablarSiguiente() {
        guard !hablando, !cola.isEmpty else { return }

        // Si hay una llamada o el audio está en otro sitio, se espera: un
        // aviso encima de una llamada es peor que un aviso tarde.
        let sesion = AVAudioSession.sharedInstance()
        if sesion.isOtherAudioPlaying {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                self?.hablarSiguiente()
            }
            return
        }

        let texto = cola.removeFirst()

        let frase = AVSpeechUtterance(string: texto)
        frase.voice = voz
        // Un poco más lento que el defecto: en el cerro, con viento, se
        // entiende mejor despacio.
        frase.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        frase.pitchMultiplier = 1.0
        frase.volume = 1.0

        hablando = true
        sintetizador.speak(frase)
    }

    // MARK: - Mensajes del vuelo

    /// Aviso al despegar: nombre del pasajero y, si se sabe, de dónde sale.
    func anunciarDespegue(zona: String?, pasajero: PasajeroAsignado?) {
        var partes: [String] = ["Inicio de vuelo"]

        if let p = pasajero, !p.nombre.isEmpty {
            partes.append("con \(p.nombre)")
        }

        decir(partes.joined(separator: " ") + ".")
    }

    /// Aviso al aterrizar: dónde, cuánto duró y cuánto se recorrió.
    func anunciarAterrizaje(zona: String?, duracionSeg: Int, distanciaM: Double) {
        let minutos = max(1, Int((Double(duracionSeg) / 60).rounded()))
        var texto = "Aterrizaje"
        texto += ". \(minutos) minutos de vuelo."

        let km = distanciaM / 1000
        if km >= 1 {
            texto += String(format: "%.1f kilómetros recorridos.", km)
        }

        // Urgente: es el momento en que el piloto tiene que volver a estar
        // atento al suelo, a la vela y al pasajero.
        decir(texto, urgente: true)
    }

    /// Cuando el asignador cambia el pasajero en pleno vuelo.
    func anunciarCambioPasajero(_ pasajero: PasajeroAsignado) {
        decir("Pasajero actualizado: \(pasajero.nombre).")
    }

    /// Si el vuelo lleva mucho y sigue sin aterrizar (cierre por hora).
    func avisarCierrePorHora(_ texto: String) {
        decir(texto, urgente: true)
    }

    /// Al empezar a grabar antes de despegar: solo confirma que hay GPS.
    func anunciarBitacoraLista(conGeocercas: Int) {
        if conGeocercas == 0 {
            decir("Bitácora iniciada. Sin zonas cargadas: no se detectará el despegue.",
                  urgente: true)
        } else {
            decir("Bitácora iniciada. \(conGeocercas) zonas de despegue cargadas.")
        }
    }
}

// MARK: - Delegado del sintetizador

extension Avisos: AVSpeechSynthesizerDelegate {

    /// La frase terminó: ahora sí se puede pasar a la siguiente.
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           didFinish utterance: AVSpeechUtterance) {
        hablando = false
        hablarSiguiente()
    }

    /// La frase se canceló (por urgencia o porque el piloto colgó).
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           didCancel utterance: AVSpeechUtterance) {
        hablando = false
        hablarSiguiente()
    }
}
