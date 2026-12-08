import SwiftUI
import EstadioCore

struct ServerFormSheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existingServer: XtreamServer?

    @State private var name = ""
    @State private var baseURL = ""
    @State private var username = ""
    @State private var password = ""
    @State private var preferredFormat: StreamFormat = .hls
    @State private var errorMessage: String?

    init(existingServer: XtreamServer? = nil) {
        self.existingServer = existingServer
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Datos del servidor Xtream Codes") {
                    TextField("Nombre (ej. Servidor Principal)", text: $name)
                        .textInputAutocapitalization(.words)
                    TextField("URL (ej. http://servidor:8080)", text: $baseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Usuario", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Contraseña", text: $password)
                }

                Section("Reproducción") {
                    Picker("Formato de stream", selection: $preferredFormat) {
                        ForEach(StreamFormat.allCases) { format in
                            Text(format.displayName).tag(format)
                        }
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(EstadioTheme.liveRed)
                    }
                }
            }
            .navigationTitle(existingServer == nil ? "Añadir servidor" : "Editar servidor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { saveServer() }
                        .disabled(baseURL.trimmingCharacters(in: .whitespaces).isEmpty || username.isEmpty || password.isEmpty)
                }
            }
            .onAppear {
                if let existingServer {
                    name = existingServer.name
                    baseURL = existingServer.baseURL
                    username = existingServer.username
                    preferredFormat = existingServer.preferredFormat
                    password = store.password(for: existingServer) ?? ""
                }
            }
        }
    }

    private func saveServer() {
        let trimmedURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard XtreamServer.isValidBaseURL(trimmedURL) else {
            errorMessage = "La URL del servidor no es válida. Usa un dominio o IP con http:// o https://."
            return
        }

        let serverName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = serverName.isEmpty ? "Servidor Xtream" : serverName
        let server = XtreamServer(
            id: existingServer?.id ?? UUID(),
            name: finalName,
            baseURL: trimmedURL,
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            preferredFormat: preferredFormat,
            createdAt: existingServer?.createdAt ?? .now
        )

        do {
            try store.addOrUpdateServer(server, password: password)
            store.selectServer(id: server.id)
            Task { await store.refreshActiveServer() }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
