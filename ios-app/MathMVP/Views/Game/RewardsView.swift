import SwiftUI

struct RewardsView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        List {
            Section("Total XP") {
                Text("\(viewModel.currentState.totalXP)")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
            }

            Section("Badges") {
                if viewModel.badges.isEmpty {
                    Text("No badges yet")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.badges) { badge in
                        HStack {
                            Image(systemName: "rosette")
                                .foregroundStyle(.orange)
                            Text(badge.code.replacingOccurrences(of: "_", with: " ").capitalized)
                            Spacer()
                            Text("x\(badge.amount)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("Cosmetics (earned only)") {
                if viewModel.cosmetics.isEmpty {
                    Text("No cosmetics unlocked")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.cosmetics) { cosmetic in
                        HStack {
                            Image(systemName: "sparkles")
                                .foregroundStyle(.blue)
                            Text(cosmetic.code.replacingOccurrences(of: "_", with: " ").capitalized)
                        }
                    }
                }
            }
        }
    }
}
