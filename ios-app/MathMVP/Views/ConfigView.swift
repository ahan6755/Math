import SwiftUI

struct ConfigView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: AppViewModel

    @State private var draft: ParentConfig

    init(viewModel: AppViewModel) {
        self.viewModel = viewModel
        _draft = State(initialValue: viewModel.config)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Backend") {
                    TextField("Base URL (NAS IP)", text: $draft.backendBaseURL)

                    Toggle("Use mock backend", isOn: $draft.useMockBackend)
                    Text("If enabled, all curriculum selection runs local deterministic only.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Learning Controls") {
                    Toggle("Enable curated videos", isOn: $draft.videosEnabled)
                    Toggle("Reduced motion", isOn: $draft.reducedMotion)

                    Stepper(value: $draft.dailyTimeLimitMinutes, in: 5...180, step: 5) {
                        Text("Daily time limit: \(draft.dailyTimeLimitMinutes) minutes")
                    }

                    TextField("Preferred theme", text: $draft.preferredTheme)

                    if !viewModel.themePacks.isEmpty {
                        Picker("Theme pack", selection: $draft.preferredTheme) {
                            ForEach(viewModel.themePacks) { theme in
                                Text(theme.displayName).tag(theme.id)
                            }
                        }
                    }
                }

                Section("Parent Gate") {
                    SecureField("Parent PIN", text: $draft.parentPIN)
                }
            }
            .navigationTitle(L10n.tr("config.title"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.tr("config.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("config.save")) {
                        viewModel.updateConfig(draft)
                        dismiss()
                    }
                }
            }
        }
    }
}
