//
//  VistaPerfil.swift
//  AirloversVuelo
//
//  Cédula y nombre del piloto.
//
//  Sin cédula el servidor no sabe de quién es el vuelo, y sin nombre la
//  pantalla del restaurante no puede decirle a la familia a quién están
//  viendo. Se pide una vez al instalar y no se vuelve a preguntar.
//

import SwiftUI

struct VistaPerfil: View {

    @Binding var perfil: PerfilPiloto
    @Environment(\.dismiss) private var cerrar

    @State private var cedula = ""
    @State private var nombre = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Cédula", text: $cedula)
                        .keyboardType(.numberPad)
                        .textContentType(.none)

                    TextField("Nombre completo", text: $nombre)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                } header: {
                    Text("Identificación")
                } footer: {
                    Text("Con estos datos el servidor sabe de quién es cada vuelo " +
                         "y la pantalla del restaurante muestra el nombre del piloto " +
                         "junto al del pasajero.")
                }

                Section {
                    Button("Guardar") {
                        perfil = PerfilPiloto(
                            cedula: cedula.trimmingCharacters(in: .whitespaces),
                            nombre: nombre.trimmingCharacters(in: .whitespaces)
                        )
                        PerfilStore.guardar(perfil)
                        cerrar()
                    }
                    .disabled(cedula.isEmpty || nombre.isEmpty)
                }
            }
            .navigationTitle("Mi perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancelar") { cerrar() }
                }
            }
            .onAppear {
                cedula = perfil.cedula
                nombre = perfil.nombre
            }
        }
    }
}
