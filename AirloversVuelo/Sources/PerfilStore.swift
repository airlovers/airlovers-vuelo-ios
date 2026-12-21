//
//  PerfilStore.swift
//  AirloversVuelo
//
//  Guarda en el teléfono la cédula y el nombre del piloto.
//
//  Sin ellos el servidor no sabe de quién es el vuelo. En Android el perfil se
//  pregunta una vez al instalar y se queda; aquí igual.
//

import Foundation

enum PerfilStore {

    private static let prefs = UserDefaults.standard
    private static let claveCedula = "perfil_cedula"
    private static let claveNombre = "perfil_nombre"

    /// Perfil guardado. Vacío si el piloto aún no lo ha escrito.
    static func leer() -> PerfilPiloto {
        PerfilPiloto(
            cedula: prefs.string(forKey: claveCedula) ?? "",
            nombre: prefs.string(forKey: claveNombre) ?? ""
        )
    }

    /// Guarda el perfil.
    static func guardar(_ perfil: PerfilPiloto) {
        prefs.set(perfil.cedula, forKey: claveCedula)
        prefs.set(perfil.nombre, forKey: claveNombre)
    }
}
