import AuthenticationServices
import SwiftUI

struct ProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var session = UserSessionManager.shared
    @ObservedObject private var progress = ProgressStore.shared

    var body: some View {
        NavigationStack {
            Form {
                Section("Cuenta") {
                    if session.isSignedIn {
                        LabeledContent("Usuario", value: session.displayName ?? "Invitado")
                        LabeledContent(
                            "Sesión",
                            value: session.provider == .apple ? "Apple" : "Local"
                        )
                        Button("Cerrar sesión", role: .destructive) {
                            session.signOut()
                        }
                    } else {
                        Text("Inicia sesión con Apple o continúa en modo local. Tu progreso y Mi Lista se guardan en este dispositivo.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        SignInWithAppleButton(.signIn) { request in
                            request.requestedScopes = [.fullName, .email]
                        } onCompletion: { result in
                            session.handleAppleSignIn(result)
                        }
                        .signInWithAppleButtonStyle(.white)
                        .frame(height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                        Button {
                            session.continueLocally()
                        } label: {
                            Label("Continuar sin cuenta (Local)", systemImage: "person.crop.circle")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)

                        Label("Google Sign-In estará disponible al configurar el cliente OAuth de la app.", systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Preferencia de audio") {
                    Picker("Idioma preferido", selection: $progress.preferredAudioLanguage) {
                        ForEach(AudioLanguage.allCases) { language in
                            Text(language.label).tag(language)
                        }
                    }
                }

                Section("Datos") {
                    LabeledContent("Continuar viendo", value: "\(progress.continueWatching.count)")
                    LabeledContent("Mi Lista", value: "\(progress.favoriteIDs.count)")
                    LabeledContent("Episodios vistos", value: "\(progress.watchedEpisodes.count)")
                    if !progress.favoriteItems.isEmpty {
                        ForEach(progress.favoriteItems) { anime in
                            Label(anime.displayTitle, systemImage: "heart.fill")
                                .lineLimit(1)
                        }
                    }
                    Text("La sincronización en la nube requiere conectar un servicio y una cuenta de backend; por ahora, los datos permanecen localmente.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .alert("No se pudo iniciar sesión", isPresented: Binding(
            get: { session.errorMessage != nil },
            set: { if !$0 { session.clearError() } }
        )) {
            Button("OK", role: .cancel) { session.clearError() }
        } message: {
            Text(session.errorMessage ?? "Inténtalo de nuevo.")
        }
    }
}
