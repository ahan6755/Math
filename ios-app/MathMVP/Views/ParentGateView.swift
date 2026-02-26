import SwiftUI

struct ParentGateView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var pin: String = ""
    @State private var errorText: String?

    let validate: (String) -> Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text(L10n.tr("parent.gate.title"))
                    .font(.title2.weight(.semibold))

                SecureField("Enter PIN", text: $pin)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)
                    .frame(maxWidth: 360)

                if let errorText {
                    Text(errorText)
                        .foregroundStyle(.red)
                }

                Button(L10n.tr("parent.gate.unlock")) {
                    if validate(pin) {
                        dismiss()
                    } else {
                        errorText = "Incorrect PIN"
                        pin = ""
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 8)

                Spacer()
            }
            .padding(.top, 40)
            .navigationTitle(L10n.tr("parent.gate.title"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.tr("parent.gate.cancel")) { dismiss() }
                }
            }
        }
    }
}
