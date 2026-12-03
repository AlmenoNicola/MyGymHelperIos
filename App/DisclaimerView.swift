import SwiftUI
import MyGymHelperCore

/// Mostrato alla prima installazione, con conferma esplicita.
/// Lo stesso testo va in Informazioni e nella descrizione su App Store.
struct DisclaimerView: View {
    var onAccept: () -> Void
    @State private var understood = false

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 20) {
                ScreenHeader(symbol: "cross.case.fill",
                             title: "disclaimer.title",
                             subtitle: "disclaimer.subtitle")
                ScrollView {
                    LegalDocumentView(name: "disclaimer").glassCard()
                }
                // Testo dell'accettazione lungo (27 novembre 2026): va su piu' righe, senza rimpicciolirsi.
                Toggle(isOn: $understood) {
                    Text("disclaimer.check").appType(.secondary)
                        .lineLimit(nil).minimumScaleFactor(1).fixedSize(horizontal: false, vertical: true)
                }
                    .tint(Theme.accent)
                    .glassCard(padding: 16)
                Button(action: onAccept) {
                    Text("disclaimer.accept").appType(.cardTitle).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent).appType(.button)
                .tint(Theme.accent)
                .disabled(!understood)
            }
            .padding(20)
        }
        .interactiveDismissDisabled()
    }
}
