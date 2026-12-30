import SwiftUI
import UniformTypeIdentifiers

struct RepoSettingsView: View {
    @ObservedObject private var repositories = RepoService.shared
    @ObservedObject private var tmdb = TMDBService.shared

    @State private var sourceName = ""
    @State private var sourceURL = ""
    @State private var sourceSeason = "1"
    @State private var sourceKind: RepositoryKind = .manifest
    @State private var showingImporter = false
    @State private var errorMessage: String?
    @State private var showingError = false
    @State private var isAddingSource = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Catálogo TMDB") {
                    SecureField("Clave API de TMDB", text: $tmdb.apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("Idioma del catálogo", selection: $tmdb.language) {
                        ForEach(TMDBLanguage.allCases) { language in
                            Text(language.label).tag(language)
                        }
                    }
                    Text("TMDB aporta películas, series y metadatos. Configura tu clave API para activarlo.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Añadir repositorio remoto") {
                    Text("AniList y TMDB aportan información, no video. Para reproducir necesitas una fuente autorizada que entregue enlaces de video.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Picker("Formato", selection: $sourceKind) {
                        ForEach(RepositoryKind.allCases) { kind in
                            Text(kind.label).tag(kind)
                        }
                    }
                    TextField("Nombre (opcional)", text: $sourceName)
                    TextField(
                        sourceKind == .manifest ? "URL de repo.json" : "URL base del addon",
                        text: $sourceURL
                    )
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    if sourceKind == .stremio {
                        TextField("Temporada", text: $sourceSeason)
                            .keyboardType(.numberPad)
                    }
                    Button("Añadir URL") {
                        Task { await addRemoteSource() }
                    }
                    .disabled(isAddingSource || sourceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section("Importar archivo") {
                    Button {
                        showingImporter = true
                    } label: {
                        Label("Importar repo.json", systemImage: "doc.badge.plus")
                    }
                    Text("El archivo debe contener una propiedad streams con entradas animeID, episode y streams. Para películas, usa episode: 1.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Repositorios configurados") {
                    if repositories.sources.isEmpty {
                        Text("Todavía no hay repositorios añadidos.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(repositories.sources) { source in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(source.name)
                                Text(source.url?.absoluteString ?? "Archivo local · \(source.kind.label)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                if source.kind == .stremio, source.supportsStreams == false {
                                    Text("Solo catálogo · no se consultan streams")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .swipeActions {
                                Button("Eliminar", systemImage: "trash", role: .destructive) {
                                    repositories.remove(source)
                                }
                            }
                        }
                    }
                }

                Section("Formato de repositorio") {
                    Text(
                        #"{"streams":[{"animeID":"16498","episode":1,"streams":[{"title":"Servidor 1080p","url":"https://media.example/episode.m3u8","quality":"1080p","language":"es-419","subtitleURL":"https://media.example/subs.vtt"}]}]}"#
                    )
                    .font(.system(.caption2, design: .monospaced))
                    .textSelection(.enabled)
                }
            }
            .navigationTitle("Repositorios")
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false,
                onCompletion: importFile
            )
            .alert("No se pudo añadir el repositorio", isPresented: $showingError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "Error desconocido.")
            }
        }
    }

    private func addRemoteSource() async {
        isAddingSource = true
        defer { isAddingSource = false }
        guard let url = URL(string: sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            showError("La URL no es válida.")
            return
        }
        do {
            let season: Int?
            if sourceKind == .stremio {
                guard let parsedSeason = Int(sourceSeason), parsedSeason > 0 else {
                    showError("La temporada debe ser un número mayor que cero.")
                    return
                }
                season = parsedSeason
            } else {
                season = nil
            }
            try await repositories.addRemoteSource(
                name: sourceName,
                url: url,
                kind: sourceKind,
                season: season
            )
            sourceName = ""
            sourceURL = ""
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func importFile(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer {
                if hasAccess { url.stopAccessingSecurityScopedResource() }
            }
            let data = try Data(contentsOf: url)
            try repositories.importManifest(data: data, name: url.deletingPathExtension().lastPathComponent)
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func showError(_ message: String) {
        errorMessage = message
        showingError = true
    }
}
