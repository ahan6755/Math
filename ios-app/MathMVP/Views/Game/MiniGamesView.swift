import SwiftUI

struct MiniGamesView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        NavigationStack {
            if let game = viewModel.activeMiniGame,
               let task = viewModel.activeMiniGameTask {
                VStack(spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(game.title)
                                .font(.title2.weight(.bold))
                            Text(task.prompt)
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.horizontal)

                    miniGameTaskView(task: task)

                    Button("Back to game list") {
                        viewModel.clearMiniGameSelection()
                    }
                    .buttonStyle(.bordered)
                    .padding(.bottom, 16)
                }
                .navigationTitle("Mini Games")
            } else {
                List {
                    Section("Unlocked") {
                        ForEach(viewModel.availableMiniGames) { game in
                            Button {
                                viewModel.startMiniGame(game)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(game.title)
                                        .font(.headline)
                                    Text(game.description)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Section("Locked by mastery") {
                        let unlockedIDs = Set(viewModel.availableMiniGames.map(\ .id))
                        ForEach(MiniGameEngine.catalog.filter { !unlockedIDs.contains($0.id) }) { game in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(game.title)
                                        .font(.headline)
                                    Spacer()
                                    Image(systemName: "lock.fill")
                                        .foregroundStyle(.secondary)
                                }
                                Text("Reach mastery \(Int(game.requiredMastery * 100))% in \(game.skill).")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                .navigationTitle("Mini Games")
            }
        }
    }

    @ViewBuilder
    private func miniGameTaskView(task: CurriculumActivity) -> some View {
        switch task.activityType {
        case .tenFrame:
            TenFrameView(activity: task) { result in
                Task { await viewModel.submitMiniGameResult(result) }
            }
        case .numberLine:
            NumberLineView(activity: task) { result in
                Task { await viewModel.submitMiniGameResult(result) }
            }
        case .baseTenBlocks:
            BaseTenBlocksView(activity: task) { result in
                Task { await viewModel.submitMiniGameResult(result) }
            }
        case .arrays:
            ArraysView(activity: task) { result in
                Task { await viewModel.submitMiniGameResult(result) }
            }
        }
    }
}
