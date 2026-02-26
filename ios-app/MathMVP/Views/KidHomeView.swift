import SwiftUI

struct KidHomeView: View {
    @ObservedObject var viewModel: AppViewModel

    @State private var animatePulse = false
    @State private var loadedAnimationName: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if let profile = viewModel.selectedProfile {
                    HStack(spacing: 12) {
                        Text(profile.avatar)
                            .font(.system(size: 40))
                        VStack(alignment: .leading) {
                            Text(profile.name)
                                .font(.title2.weight(.bold))
                            Text("XP: \(viewModel.currentState.totalXP)")
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.horizontal)
                }

                if viewModel.timeLimitReached {
                    VStack(spacing: 10) {
                        Image(systemName: "timer")
                            .font(.largeTitle)
                            .foregroundStyle(.orange)
                        Text(L10n.tr("home.time_limit_reached"))
                            .font(.title3.weight(.semibold))
                        Text(L10n.tr("home.time_limit_hint"))
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)
                } else if let activity = viewModel.currentActivity {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(activity.theme.capitalized + " Quest")
                            .font(.headline)
                            .foregroundStyle(.secondary)

                        Text(activity.prompt)
                            .font(.title3.weight(.semibold))
                            .minimumScaleFactor(0.85)

                        activityView(for: activity)
                            .scaleEffect(animatePulse ? 1.01 : 0.99)
                            .animation(
                                viewModel.config.reducedMotion ? nil : .easeInOut(duration: 1.2).repeatForever(autoreverses: true),
                                value: animatePulse
                            )
                    }
                    .padding()
                    .frame(maxWidth: 800)
                    .background(
                        LinearGradient(
                            colors: [Color.blue.opacity(0.12), Color.green.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 20)
                    )
                    .padding(.horizontal)
                }

                if let statusMessage = viewModel.statusMessage {
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let loadedAnimationName {
                    Text("Animation cache: \(loadedAnimationName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical)
        }
        .onAppear {
            animatePulse = true
            PerformanceMonitor.shared.startFPSTracking()
            let animationName = viewModel.config.reducedMotion
                ? AssetCatalog.Lottie.progressGlow
                : AssetCatalog.Lottie.celebrationBurst
            LottieAnimationCache.shared.loadAnimation(named: animationName) { payload in
                loadedAnimationName = payload?.name
                viewModel.refreshPerformanceSnapshot()
            }
        }
        .onDisappear {
            PerformanceMonitor.shared.stopFPSTracking()
            viewModel.refreshPerformanceSnapshot()
        }
    }

    @ViewBuilder
    private func activityView(for activity: CurriculumActivity) -> some View {
        switch activity.activityType {
        case .tenFrame:
            TenFrameView(activity: activity) { result in
                Task { await viewModel.submitActivityResult(result) }
            }
        case .numberLine:
            NumberLineView(activity: activity) { result in
                Task { await viewModel.submitActivityResult(result) }
            }
        case .baseTenBlocks:
            BaseTenBlocksView(activity: activity) { result in
                Task { await viewModel.submitActivityResult(result) }
            }
        case .arrays:
            ArraysView(activity: activity) { result in
                Task { await viewModel.submitActivityResult(result) }
            }
        }
    }
}
