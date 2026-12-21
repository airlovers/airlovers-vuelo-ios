//
//  Diagnosticador.swift
//  AirloversVuelo
//
//  Cuenta al servidor qué está pasando en el teléfono.
//
//  Es el port de Diagnostico.kt. Sin esto no hay forma de saber por qué un
//  vuelo no se grabó: en Android hubo casos de «no guardó ningún vuelo» que
//  solo se resolvieron mirando estos partes.
//
//  Se manda:
//    · al arrancar la bitácora,   motivo = "inicio"
//    · al pararla,                motivo = "fin"
//    · si falla una subida,       motivo = "subida_fallida"
//
//  NUNCA se manda la cédula: el servidor identifica al piloto por el mismo
//  campo que las otras llamadas, y la pantalla pública del restaurante no
//  debe verla (Ley 1581).
//

import Foundation
import UIKit

enum Diagnosticador {

    /// Último parte enviado, para no repetir el mismo cada segundo.
    private static var ultimoEnvio: Date = .distantPast

    /// Manda un parte de diagnóstico.
    ///
    /// - Parameters:
    ///   - motivo: inicio | fin | subida_fallida | error
    ///   - extra: campos adicionales (uid del vuelo, texto del error...)
    static func reportar(motivo: String, extra: [String: Any] = [:]) async {
        let perfil = PerfilStore.leer()

        var cuerpo: [String: Any] = [
            "cedula": perfil.cedula,
            "version": versionApp,
            "dispositivo": dispositivo,
            "motivo_reporte": motivo,
            "bitacora_activa": motivo == "inicio" ? 1 : 0,
            "memoria_mb": memoriaMB,
            "creado_en": ISO8601DateFormatter().string(from: Date())
        ]

        for (k, v) in extra { cuerpo[k] = v }

        do {
            _ = try await Servidor.post("/vuelos/api/diagnostico", cuerpo: cuerpo, timeout: 15)
            ultimoEnvio = Date()
        } catch {
            // Si el diagnóstico no se puede mandar, no pasa nada: se reintenta
            // en el siguiente parte. Nunca debe romper la bitácora.
        }
    }

    /// Versión de la app, leída del Info.plist.
    static var versionApp: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    /// Modelo del teléfono. Sin datos personales: solo el modelo.
    static var dispositivo: String {
        var sistema = utsname()
        uname(&sistema)
        let modelo = withUnsafePointer(to: &sistema.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(cString: $0)
            }
        }
        return "\(modelo) · iOS \(UIDevice.current.systemVersion)"
    }

    /// Memoria usada por la app, en MB.
    static var memoriaMB: Int {
        var info = task_vm_info_data_t()
        var cuenta = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )
        let resultado = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(cuenta)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &cuenta)
            }
        }
        guard resultado == KERN_SUCCESS else { return 0 }
        return Int(info.phys_footprint / 1024 / 1024)
    }
}
