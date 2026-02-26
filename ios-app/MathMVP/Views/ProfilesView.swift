import SwiftUI

struct ProfilesView: View {
    @ObservedObject var viewModel: AppViewModel
    let selectionOnly: Bool

    @State private var newName: String = ""
    @State private var selectedAvatar: String = "🦊"

    var body: some View {
        NavigationStack {
            List {
                Section("Kids") {
                    ForEach(viewModel.profiles) { profile in
                        Button {
                            viewModel.selectProfile(profile)
                        } label: {
                            HStack(spacing: 16) {
                                Text(profile.avatar)
                                    .font(.system(size: 34))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(profile.name)
                                        .font(.headline)
                                    Text(profile.id.uuidString.prefix(8))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if profile.id == viewModel.selectedProfileID {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !selectionOnly {
                    Section(L10n.tr("profiles.add")) {
                        TextField("Kid name", text: $newName)
                            .textFieldStyle(.roundedBorder)
                            .font(.title3)

                        AvatarPickerView(selectedAvatar: $selectedAvatar)
                            .frame(height: 84)

                        Button(L10n.tr("profiles.create")) {
                            viewModel.addProfile(name: newName, avatar: selectedAvatar)
                            newName = ""
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }
            }
            .navigationTitle(L10n.tr("profiles.title"))
        }
    }
}
