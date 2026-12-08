import SwiftUI
import LocalAuthentication
import EstadioCore

struct SettingsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingNewServer = false
    @State private var editingServer: XtreamServer?
    @State private var showingResetConfirm = false
    @State private var isUnlocked = false
    @State private var isAuthenticating = false

    var body: some View {
        Group {
            if store.requireAuthForSettings && !isUnlocked {
                lockedView
                    .task {
                        authenticateUser()
                    }
            } else {
                settingsList
            }
        }
        .background(EstadioTheme.background.ignoresSafeArea())
        .navigationTitle("Ajustes")
        .onAppear {
            if !store.requireAuthForSettings {
                isUnlocked = true
            }
        }
        .onDisappear {
            if store.requireAuthForSettings {
                isUnlocked = false
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active && store.requireAuthForSettings {
                isUnlocked = false
            }
        }
    }

    private var lockedView: some View {
        ContentUnavailableView {
            Label("Ajustes protegidos", systemImage: "lock.shield.fill")
        } description: {
            Text("Desbloquea con Face ID o el código del dispositivo para gestionar servidores y datos.")
        } actions: {
            Button("Desbloquear") {
                authenticateUser()
            }
            .buttonStyle(.borderedProminent)
            .tint(EstadioTheme.liveRed)
        }
    }

    private var settingsList: some View {
        List {
            Section("Servidores Xtream Codes") {
                if store.servers.isEmpty {
                    Text("No hay servidores configurados")
                        .foregroundStyle(EstadioTheme.textSecondary)
                } else {
                    ForEach(store.servers) { server in
                        HStack {
                            Button {
                                store.selectServer(id: server.id)
                                Task { await store.refreshActiveServer() }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: store.activeServer?.id == server.id ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(store.activeServer?.id == server.id ? EstadioTheme.liveRed : EstadioTheme.textSecondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(server.name)
                                            .font(.headline)
                                            .foregroundStyle(EstadioTheme.textPrimary)
                                        Text("\(server.username) • \(server.preferredFormat.displayName)")
                                            .font(.caption)
                                            .foregroundStyle(EstadioTheme.textSecondary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            Button {
                                editingServer = server
                            } label: {
                                Image(systemName: "pencil")
                                    .foregroundStyle(EstadioTheme.textSecondary)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Editar servidor")
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            let server = store.servers[index]
                            try? store.removeServer(id: server.id)
                        }
                    }
                }

                Button {
                    showingNewServer = true
                } label: {
                    Label("Añadir servidor Xtream", systemImage: "plus.circle.fill")
                        .foregroundStyle(EstadioTheme.liveRed)
                }
            }

            if let info = store.accountInfo {
                Section("Estado de la cuenta") {
                    LabeledContent("Estado", value: info.status ?? "Desconocido")
                    if let active = info.activeCons?.value, let max = info.maxConnections?.value {
                        LabeledContent("Conexiones", value: "\(active) / \(max)")
                    }
                    if let exp = info.expirationDate {
                        LabeledContent("Expira", value: exp.formatted(date: .abbreviated, time: .omitted))
                    }
                }
            }

            Section {
                @Bindable var bindableStore = store
                Picker("Buffer anti-cortes", selection: $bindableStore.bufferProfile) {
                    ForEach(BufferProfile.allCases) { profile in
                        Text(profile.displayName).tag(profile)
                    }
                }
                Toggle("Modo Anti-Spoiler (ocultar EPG)", isOn: $bindableStore.isAntiSpoilerEnabled)
                    .tint(EstadioTheme.liveRed)
            } header: {
                Text("Calidad y Estabilidad")
            } footer: {
                Text("Un buffer mayor evita microcortes en directo. El Modo Anti-Spoiler oculta títulos y descripciones de la programación.")
            }

            if !store.categories.isEmpty {
                Section("Categorías visibles") {
                    ForEach(store.categories) { category in
                        let isVisible = !store.hiddenCategoryIDs.contains(category.id)
                        Toggle(category.name, isOn: Binding(
                            get: { isVisible },
                            set: { _ in store.toggleCategoryVisibility(categoryID: category.id) }
                        ))
                        .tint(EstadioTheme.liveRed)
                    }
                }
            }

            Section {
                @Bindable var bindableStore = store
                Toggle("Proteger Ajustes con Face ID / Código", isOn: $bindableStore.requireAuthForSettings)
                    .tint(EstadioTheme.liveRed)
                Button("Borrar caché EPG") {
                    Task { await store.clearEPGCache() }
                }
                Button("Restablecer todos los datos", role: .destructive) {
                    showingResetConfirm = true
                }
            } header: {
                Text("Datos y Privacidad")
            } footer: {
                Text("Estadio TV es un reproductor técnico y no incluye ni distribuye canales ni contenido. Tus credenciales Xtream se almacenan localmente en el Llavero de iOS.")
            }
        }
        .scrollContentBackground(.hidden)
        .confirmationDialog(
            "¿Restablecer todos los datos locales?",
            isPresented: $showingResetConfirm,
            titleVisibility: .visible
        ) {
            Button("Eliminar servidores, favoritos y caché", role: .destructive) {
                Task { await store.resetAllLocalData() }
            }
            Button("Cancelar", role: .cancel) {}
        }
        .sheet(isPresented: $showingNewServer) {
            ServerFormSheet()
        }
        .sheet(item: $editingServer) { server in
            ServerFormSheet(existingServer: server)
        }
    }

    private func authenticateUser() {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            isAuthenticating = false
            isUnlocked = true
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Acceder a la configuración de servidores Xtream") { success, _ in
            Task { @MainActor in
                isAuthenticating = false
                if success {
                    isUnlocked = true
                }
            }
        }
    }
}
