//
//  VistaPrincipal.swift
//  AirloversVuelo
//
//  La pantalla que el piloto ve en el teléfono.
//
//  Es deliberadamente simple y legible de pie, con viento y con el pasajero
//  esperando. La regla que Javi repite: el piloto no tiene tiempo de leer
//  mientras vuela (13/12/2026). Así que la pantalla muestra, en grande:
//
//    · si está grabando o no           (lo primero)
//    · el pasajero que lleva            (lo que necesita decirle)
//    · su altura sobre el terreno       (lo que necesita saber)
//    · y el botón de empezar/parar      (lo único que tiene que tocar)
//

import SwiftUI

struct VistaPrincipal: View {

    @ObservedObject private var servicio = ServicioUbicacion.compartido
    @State private var perfil = PerfilStore.leer()
    @State private var mostrandoPerfil = false
    @State private var trabajando = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {

                    // ── Cabecera: estado de la bitácora ──────────────────
                    tarjetaEstado

                    // ── Pasajero ────────────────────────────────────────
                    if let p = servicio.estado.pasajero {
                        tarjetaPasajero(p)
                    } else if servicio.estado.grabando {
                        tarjetaSinPasajero
                    }

                    // ── Datos de vuelo ──────────────────────────────────
                    if servicio.estado.grabando {
                        tarjetaDatos
                    }

                    // ── Botón ───────────────────────────────────────────
                    botonPrincipal

                    if perfil.cedula.isEmpty {
                        avisoPerfil
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Airlovers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        mostrandoPerfil = true
                    } label: {
                        Image(systemName: "person.crop.circle")
                    }
                }
            }
            .sheet(isPresented: $mostrandoPerfil) {
                VistaPerfil(perfil: $perfil)
            }
        }
    }

    // MARK: - Piezas

    private var tarjetaEstado: some View {
        VStack(spacing: 6) {
            Image(systemName: servicio.estado.grabando
                  ? "dot.radiowaves.left.and.right"
                  : "pause.circle")
                .font(.system(size: 40))
                .foregroundStyle(servicio.estado.grabando ? .green : .secondary)

            Text(servicio.estado.grabando ? servicio.estado.fase : "Bitácora detenida")
                .font(.title2.bold())

            if servicio.estado.grabando {
                Text("\(servicio.estado.geocercasCargadas) zonas de despegue · \(servicio.estado.puntos) puntos")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func tarjetaPasajero(_ p: PasajeroAsignado) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PASAJERO")
                .font(.caption.bold())
                .foregroundStyle(.secondary)

            Text(p.nombre)
                .font(.title.bold())
                .fixedSize(horizontal: false, vertical: true)

            if !p.servicios.isEmpty {
                Text(p.serviciosTexto)
                    .font(.subheadline)
                    .foregroundStyle(.blue)
            }

            if let ag = p.agencia, !ag.isEmpty {
                Text(ag)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var tarjetaSinPasajero: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.fill.questionmark")
                .foregroundStyle(.secondary)
            Text("Sin pasajero asignado")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var tarjetaDatos: some View {
        HStack(spacing: 0) {
            dato(titulo: "DEL SUELO",
                 valor: servicio.estado.agl.map { "\(Int($0))" } ?? "—",
                 unidad: "m",
                 alerta: servicio.estado.agl == nil)

            Divider().frame(height: 44)

            dato(titulo: "ALTURA",
                 valor: "\(Int(servicio.estado.altitud))",
                 unidad: "m",
                 alerta: false)

            Divider().frame(height: 44)

            dato(titulo: "VELOCIDAD",
                 valor: "\(Int(servicio.estado.velocidad))",
                 unidad: "km/h",
                 alerta: false)

            Divider().frame(height: 44)

            dato(titulo: "EN VUELO",
                 valor: "\(servicio.estado.minutos)",
                 unidad: "min",
                 alerta: false)
        }
        .padding(.vertical, 14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func dato(titulo: String, valor: String, unidad: String, alerta: Bool) -> some View {
        VStack(spacing: 3) {
            Text(valor)
                .font(.title3.bold())
                .foregroundStyle(alerta ? .orange : .primary)
                .monospacedDigit()
            Text(unidad)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(titulo)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var botonPrincipal: some View {
        Button {
            Task {
                trabajando = true
                if servicio.estado.grabando {
                    servicio.detener()
                } else {
                    await servicio.iniciar()
                }
                trabajando = false
            }
        } label: {
            HStack {
                if trabajando {
                    ProgressView().tint(.white)
                }
                Text(servicio.estado.grabando ? "Detener bitácora" : "Iniciar bitácora")
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(servicio.estado.grabando ? Color.red : Color.green)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .disabled(trabajando || perfil.cedula.isEmpty)
    }

    private var avisoPerfil: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("Escribe tu cédula y tu nombre antes de empezar.")
                .font(.footnote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
