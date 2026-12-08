import SwiftUI
import EstadioCore

struct SettingsView: View {
    @Environment(LibraryStore.self) private var store
    @State private var showingNewServer = false
    @State private var editingServer: XtreamServer?
    @State private var showingResetConfirm = false

    var body: some View {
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
            } header: {
                Text("Calidad y Estabilidad")
            } footer: {
                Text("Un buffer mayor evita microcortes en directo; baja latencia reduce el retardo respecto a la emisión real.")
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
        .background(EstadioTheme.background.ignoresSafeArea())
        .navigationTitle("Ajustes")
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
}
