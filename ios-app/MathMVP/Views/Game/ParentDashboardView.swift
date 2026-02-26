import SwiftUI

struct ParentDashboardView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        NavigationStack {
            List {
                Section("Provider Status") {
                    dashboardMetric(label: "Active provider", value: viewModel.providerStatus.activeProvider)
                    dashboardMetric(label: "Last switch reason", value: viewModel.providerStatus.lastSwitchReason)
                    dashboardMetric(
                        label: "Last switch at",
                        value: DateFormatter.localizedString(
                            from: viewModel.providerStatus.lastSwitchAt,
                            dateStyle: .short,
                            timeStyle: .short
                        )
                    )
                    ForEach(viewModel.providerStatus.providers) { provider in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(provider.id)
                                Spacer()
                                Text(provider.status)
                                    .foregroundStyle(provider.status == "healthy" ? .green : .orange)
                            }
                            if let lastError = provider.lastError, !lastError.isEmpty {
                                Text(lastError)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("Overview") {
                    dashboardMetric(label: "Total XP", value: "\(viewModel.currentState.totalXP)")
                    dashboardMetric(label: "Today's XP", value: "\(viewModel.xpToday)")
                    dashboardMetric(label: "Time spent today", value: "\(viewModel.currentState.secondsSpentToday / 60) min")
                    dashboardMetric(label: "Pending sync attempts", value: "\(viewModel.pendingAttemptCount)")
                }

                Section("Performance Budgets") {
                    dashboardMetric(
                        label: "Startup",
                        value: "\(viewModel.performance.startupMilliseconds) ms (\(viewModel.performance.startupWithinBudget ? "ok" : "over"))"
                    )
                    dashboardMetric(
                        label: "Memory",
                        value: "\(viewModel.performance.memoryMB) MB (\(viewModel.performance.memoryWithinBudget ? "ok" : "over"))"
                    )
                    dashboardMetric(
                        label: "FPS",
                        value: "\(viewModel.performance.averageFPS) (\(viewModel.performance.fpsWithinBudget ? "ok" : "low"))"
                    )
                }

                Section("Mastery") {
                    ForEach(viewModel.currentState.mastery.keys.sorted(), id: \.self) { skill in
                        let value = viewModel.currentState.mastery[skill] ?? 0
                        HStack {
                            Text(skill)
                                .font(.subheadline)
                            Spacer()
                            Text("\(Int(value * 100))%")
                                .foregroundStyle(.secondary)
                        }
                    }
                    if viewModel.currentState.mastery.isEmpty {
                        Text("No mastery entries yet")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Quest Lines") {
                    ForEach(viewModel.currentState.questLines, id: \.id) { line in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(line.title)
                                .font(.headline)
                            ProgressView(value: Double(line.completedStages), total: Double(max(line.totalStages, 1)))
                            Text("\(line.completedStages)/\(line.totalStages) stages")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Collectibles") {
                    if viewModel.currentState.collectibles.isEmpty {
                        Text("No collectibles unlocked")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(viewModel.currentState.collectibles) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.headline)
                                Text(item.description)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("Mini-Game Activity") {
                    if viewModel.currentState.miniGamePlays.isEmpty {
                        Text("No mini-game sessions yet")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(viewModel.currentState.miniGamePlays.keys.sorted(by: { $0.rawValue < $1.rawValue }), id: \.self) { game in
                            HStack {
                                Text(game.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
                                Spacer()
                                Text("\(viewModel.currentState.miniGamePlays[game] ?? 0)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("Local Analytics") {
                    Button("Export local analytics JSON") {
                        Task { await viewModel.exportLocalAnalytics() }
                    }
                }
            }
            .navigationTitle("Parent Dashboard")
        }
    }

    private func dashboardMetric(label: String, value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
