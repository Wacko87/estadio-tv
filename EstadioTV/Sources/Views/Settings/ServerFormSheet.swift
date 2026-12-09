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

    private var identityChanged: Bool {
        guard let existingServer else { return true }
        let normalizedInput = XtreamServer.normalizedBaseURL(baseURL)
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalizedInput != existingServer.baseURL || trimmedUser != existingServer.username
    }

    private var canSave: Bool {
        let hasURL = !baseURL.trimmingCharacters(in: .whitespaces).isEmpty
        let hasUser = !username.trimmingCharacters(in: .whitespaces).isEmpty
        let hasPass = !password.isEmpty || !identityChanged
        return hasURL && hasUser && hasPass
    }

    private var isInsecureExternalHTTP: Bool {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmed.hasPrefix("http://"),
              let host = URL(string: trimmed)?.host?.lowercased() else {
            return false
        }
        if host == "localhost" || host.hasSuffix(".local") || host.hasPrefix("127.") || host.hasPrefix("192.168.") || host.hasPrefix("10.") {
            return false
        }
        if host.hasPrefix("172.") {
            let parts = host.split(separator: ".")
            if parts.count >= 2, let second = Int(parts[1]), (16...31).contains(second) {
                return false
            }
        }
        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Datos del servidor Xtream Codes") {
                    TextField("Nombre (ej. Servidor Principal)", text: $name)
                        .textInputAutocapitalization(.words)
                    TextField("URL (ej. https://servidor:8443)", text: $baseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if isInsecureExternalHTTP {
                        Label(
                            "Conexión HTTP sin cifrar: tus credenciales viajarán en texto plano fuera de tu red local. Se recomienda https://.",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(EstadioTheme.gold)
                    }
                    TextField("Usuario", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField(
                        existingServer == nil || identityChanged
                            ? "Contraseña"
                            : "Contraseña (dejar vacío para mantener)",
                        text: $password
                    )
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
                        .disabled(!canSave)
                }
            }
            .onAppear {
                if let existingServer {
                    name = existingServer.name
                    baseURL = existingServer.baseURL
                    username = existingServer.username
                    preferredFormat = existingServer.preferredFormat
                    password = ""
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

        let resolvedPassword: String
        if !password.isEmpty {
            resolvedPassword = password
        } else if let existingServer, !identityChanged, let stored = store.password(for: existingServer) {
            resolvedPassword = stored
        } else {
            errorMessage = "Por seguridad, vuelve a introducir la contraseña al cambiar la URL o el usuario."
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
            try store.addOrUpdateServer(server, password: resolvedPassword)
            store.selectServer(id: server.id)
            Task { await store.refreshActiveServer() }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
