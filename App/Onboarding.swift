import SwiftUI
import AuthenticationServices
import MyGymHelperCore

/// Prima installazione: prima il disclaimer, poi la richiesta di consenso (separata e facoltativa), poi l'accesso
/// (facoltativo dal 28 dicembre 2026: si puo' continuare senza account).
struct OnboardingFlow: View {
    @AppStorage(Disclaimer.acceptedDefaultsKey) private var disclaimerAccepted = false
    @AppStorage(ConsentStore.decidedKey) private var consentDecided = false
    @AppStorage(Disclaimer.acceptedVersionDefaultsKey) private var disclaimerVersion: String?
    @Environment(AccountService.self) private var account

    var body: some View {
        // Disclaimer mai accettato o accettato in una versione precedente (27 novembre 2026): si accetta di nuovo,
        // senza richiedere consenso e accesso se erano gia' stati dati.
        if Disclaimer.needsAcceptance(accepted: disclaimerAccepted, acceptedVersion: disclaimerVersion) {
            DisclaimerView {
                ConsentStore.recordDisclaimerAccepted()
                disclaimerAccepted = true
            }
        } else if !consentDecided {
            ConsentView { }
        } else if !account.sessionKnown {
            // Sessione salvata ancora in lettura: si aspetta prima di chiedere l'accesso
            ZStack { AppBackground(); ProgressView() }
        } else {
            LoginGateView()
        }
    }
}

/// Accesso dopo disclaimer e consenso: con Apple, con Google, con e-mail e password (account creati a mano) oppure
/// "Continua senza account". Il primo accesso con Apple o Google crea l'account; la sessione resta salvata.
struct LoginGateView: View {
    @Environment(AccountService.self) private var account
    /// Pulsante Apple bianco sui fondi scuri, nero su quello chiaro (come in AccountView).
    @Environment(\.colorScheme) private var colorScheme
    @State private var nonce = ""

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 20) {
                ScreenHeader(symbol: "person.crop.circle.fill", title: "gate.title", subtitle: "gate.subtitle")
                ScrollView {
                    VStack(spacing: 12) {
                        Text("gate.body").appType(.secondary).frame(maxWidth: .infinity, alignment: .leading).glassCard()
                        PasswordSignInView()
                        if let error = account.lastError { Text(error).appType(.caption).foregroundStyle(.orange) }
                    }
                }
                if account.isWorking { ProgressView() }
                SignInWithAppleButton(.signIn) { request in
                    nonce = AccountService.makeNonce()
                    request.requestedScopes = [.email]
                    request.nonce = AccountService.sha256(nonce)
                } onCompletion: { result in
                    guard case .success(let authorization) = result,
                          let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                          let tokenData = credential.identityToken,
                          let idToken = String(data: tokenData, encoding: .utf8) else { return }
                    let raw = nonce
                    Task { await account.signInWithApple(idToken: idToken, rawNonce: raw) }
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 50)
                .clipShape(Capsule())
                Button { Task { await account.signInWithGoogle() } } label: {
                    Label("account.google", systemImage: "globe").appType(.button).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                Button("gate.skip") { account.continueAsGuest() }
                    .appType(.button)
                    .padding(.vertical, 6)
            }
            .padding(20)
        }
    }
}

/// Accesso con e-mail e password, chiuso finche' non si tocca: serve a chi ha un account creato a mano (per esempio i
/// revisori di Apple). Dall'app non ci si registra con l'e-mail.
struct PasswordSignInView: View {
    @Environment(AccountService.self) private var account
    @State private var email = ""
    @State private var password = ""

    private var cleanEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    var body: some View {
        DisclosureGroup("account.password.title") {
            VStack(alignment: .leading, spacing: 10) {
                Text("account.password.note").appType(.caption).foregroundStyle(.secondary)
                TextField("account.emailField", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                SecureField("account.passwordField", text: $password)
                    .textContentType(.password)
                    .padding(12)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                Button("account.verify") {
                    Task {
                        if await account.signInWithPassword(email: cleanEmail, password: password) { password = "" }
                    }
                }
                .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                .disabled(!cleanEmail.contains("@") || password.isEmpty || account.isWorking)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        }
        .tint(Theme.accent)
        .glassCard(padding: 16)
    }
}

/// Consenso esplicito e separato per i dati sulla salute: casella NON preselezionata,
/// si puo' proseguire anche senza (le funzioni che non usano dati sanitari restano disponibili).
struct ConsentView: View {
    var onFinish: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var checked = false

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 20) {
                ScreenHeader(symbol: "heart.text.square.fill", title: "consent.title", subtitle: "consent.subtitle")
                ScrollView {
                    VStack(spacing: 16) {
                        LegalDocumentView(name: "consent", showsTitle: false).glassCard()
                        privacyDisclosure
                    }
                }
                Toggle(isOn: $checked) { Text("consent.check").appType(.secondary) }
                    .tint(Theme.accent)
                    .glassCard(padding: 16)
                Button {
                    ConsentStore.grant(); onFinish(); dismiss()
                } label: {
                    Text("consent.accept").appType(.cardTitle).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent).appType(.button).tint(Theme.accent)
                .disabled(!checked)
                Button("consent.later") { ConsentStore.decline(); onFinish(); dismiss() }
                    .buttonStyle(.glass).appType(.button)
            }
            .padding(20)
        }
        .interactiveDismissDisabled()
    }

    /// Collegamento all'informativa completa, leggibile prima di decidere.
    private var privacyDisclosure: some View {
        DisclosureGroup("info.privacy") {
            LegalDocumentView(name: "privacy", showsTitle: false).padding(.top, 8)
        }
        .tint(Theme.accent)
        .glassCard(padding: 16)
    }
}
