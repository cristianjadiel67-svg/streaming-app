import AuthenticationServices
import Combine
import Foundation

@MainActor
final class UserSessionManager: ObservableObject {
    static let shared = UserSessionManager()

    @Published private(set) var displayName: String?
    @Published private(set) var provider: Provider?
    @Published private(set) var errorMessage: String?

    private let defaults: UserDefaults

    enum Provider: String, Equatable {
        case local
        case apple
    }

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        displayName = defaults.string(forKey: "streamvault.account.name")
        provider = defaults.string(forKey: "streamvault.account.provider").flatMap(Provider.init(rawValue:))
    }

    var isSignedIn: Bool { provider != nil }

    func continueLocally() {
        save(provider: .local, name: "Invitado")
    }

    func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case let .success(authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                errorMessage = "Apple no devolvió una credencial válida."
                return
            }
            let formatter = PersonNameComponentsFormatter()
            let name = credential.fullName.map { formatter.string(from: $0) } ?? displayName ?? "Apple"
            save(provider: .apple, name: name)
            defaults.set(credential.user, forKey: "streamvault.account.apple-id")
            errorMessage = nil
        case let .failure(error):
            if let authorizationError = error as? ASAuthorizationError,
               authorizationError.code == .canceled {
                errorMessage = nil
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    func signOut() {
        defaults.removeObject(forKey: "streamvault.account.name")
        defaults.removeObject(forKey: "streamvault.account.provider")
        defaults.removeObject(forKey: "streamvault.account.apple-id")
        displayName = nil
        provider = nil
    }

    func clearError() {
        errorMessage = nil
    }

    private func save(provider: Provider, name: String) {
        defaults.set(provider.rawValue, forKey: "streamvault.account.provider")
        defaults.set(name, forKey: "streamvault.account.name")
        self.provider = provider
        displayName = name
    }
}
