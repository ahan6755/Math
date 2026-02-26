import SwiftUI

private enum ParentDestination {
    case config
    case profiles
    case dashboard
}

struct RootView: View {
    @StateObject var viewModel: AppViewModel

    @State private var showParentGate = false
    @State private var showConfig = false
    @State private var showProfilesManager = false
    @State private var showParentDashboard = false
    @State private var parentDestination: ParentDestination = .config

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.selectedProfile != nil {
                    TabView {
                        KidHomeView(viewModel: viewModel)
                            .tabItem {
                                Label("Learn", systemImage: "book.fill")
                            }

                        QuestView(viewModel: viewModel)
                            .tabItem {
                                Label("Quest", systemImage: "flag.checkered")
                            }

                        MiniGamesView(viewModel: viewModel)
                            .tabItem {
                                Label("Mini Games", systemImage: "gamecontroller.fill")
                            }

                        RewardsView(viewModel: viewModel)
                            .tabItem {
                                Label("Rewards", systemImage: "sparkles")
                            }
                    }
                } else {
                    ProfilesView(viewModel: viewModel, selectionOnly: false)
                }
            }
            .navigationTitle(viewModel.selectedProfile?.name ?? "Math MVP")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        parentDestination = .profiles
                        showParentGate = true
                    } label: {
                        Label("Profiles", systemImage: "person.2.fill")
                    }

                    Button {
                        parentDestination = .config
                        showParentGate = true
                    } label: {
                        Label("Parent", systemImage: "lock.fill")
                    }

                    Button {
                        parentDestination = .dashboard
                        showParentGate = true
                    } label: {
                        Label("Dashboard", systemImage: "chart.bar.fill")
                    }
                }
            }
            .overlay {
                if viewModel.isLoading {
                    ProgressView("Loading...")
                        .padding(24)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .sheet(isPresented: $showParentGate) {
            ParentGateView { pin in
                let unlocked = viewModel.verifyParentPIN(pin)
                if unlocked {
                    if parentDestination == .config {
                        showConfig = true
                    } else if parentDestination == .profiles {
                        showProfilesManager = true
                    } else {
                        showParentDashboard = true
                    }
                }
                return unlocked
            }
        }
        .sheet(isPresented: $showConfig) {
            ConfigView(viewModel: viewModel)
        }
        .sheet(isPresented: $showProfilesManager) {
            ProfilesView(viewModel: viewModel, selectionOnly: false)
        }
        .sheet(isPresented: $showParentDashboard) {
            ParentDashboardView(viewModel: viewModel)
        }
        .task {
            await viewModel.bootstrapIfNeeded()
        }
    }
}
