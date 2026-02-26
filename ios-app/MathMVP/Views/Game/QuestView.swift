import SwiftUI

struct QuestView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        let progress = min(1.0, Double(viewModel.xpToday) / Double(max(1, viewModel.currentState.quest.dailyGoal)))

        VStack(spacing: 20) {
            Text(L10n.tr("quest.title"))
                .font(.largeTitle.weight(.bold))

            Text("Earn \(viewModel.currentState.quest.dailyGoal) XP today")
                .font(.title3)

            ProgressView(value: progress)
                .progressViewStyle(.linear)
                .frame(maxWidth: 420)
                .padding(.horizontal)

            Text("\(viewModel.xpToday) / \(viewModel.currentState.quest.dailyGoal) XP")
                .font(.headline)

            Text("Streak: \(viewModel.currentState.quest.streakDays) days")
                .font(.title3)

            if viewModel.currentState.quest.isComplete {
                Label("Quest complete", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(.green)
            }

            Spacer()
        }
        .padding(.top, 32)
        .padding(.horizontal)
    }
}
