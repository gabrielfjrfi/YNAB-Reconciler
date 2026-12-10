import SwiftUI

@MainActor
struct ContentView: View {
    private enum AppTab: Hashable {
        case reconcile
        case settings
    }

    @State private var model: ReconcileViewModel
    @State private var selectedTab: AppTab = .reconcile
    /// The step setup opens on, or nil while the tabs are shown. Decided at launch and by
    /// "Run setup again", not re-read live: `needsSetup` turns false before the last steps.
    @State private var setupStartStep: SetupStep?
    /// Whether setup offers Close: only when reopened from Settings with setup complete.
    /// Decided when it opens, so first-time setup never gains one part-way through.
    @State private var setupIsClosable = false
    /// The "Try with sample data" model while sample mode is on. Kept apart from `model`,
    /// so exiting discards it and the real model is untouched.
    @State private var sampleModel: ReconcileViewModel?

    @MainActor
    init() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-FixtureData") {
            // Fixture launches never show setup.
            _model = State(initialValue: .fixtureLaunch(
                refreshFails: arguments.contains("-FixtureRefreshFails"),
                sessionExpired: arguments.contains("-FixtureSessionExpired"),
                sessionExpiredEmpty: arguments.contains("-FixtureSessionExpiredEmpty"),
                fakeExpiredYNABSession: arguments.contains("-FakeExpiredYNABSession")
            ))
            return
        }
        if arguments.contains("-FakeSetupData") {
            let model = ReconcileViewModel.fakeSetupLaunch(reset: arguments.contains("-ResetFakeSetup"))
            _model = State(initialValue: model)
            _setupStartStep = State(initialValue: model.showsSetupAtLaunch ? model.setupResumeStep : nil)
            return
        }
        #endif
        let model = ReconcileViewModel()
        _model = State(initialValue: model)
        _setupStartStep = State(initialValue: model.showsSetupAtLaunch ? model.setupResumeStep : nil)
    }

    @MainActor
    init(model: ReconcileViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        if let sampleModel {
            tabs(for: sampleModel)
        } else if let setupStartStep {
            SetupView(
                model: model,
                startStep: setupStartStep,
                onFinish: {
                    self.setupStartStep = nil
                    selectedTab = .reconcile
                    Task { await model.refresh() }
                },
                onClose: setupIsClosable ? { self.setupStartStep = nil } : nil,
                onTrySampleData: {
                    selectedTab = .reconcile
                    sampleModel = .sampleMode()
                }
            )
            .preferredColorScheme(.light)
        } else {
            tabs(for: model)
        }
    }

    private func tabs(for model: ReconcileViewModel) -> some View {
        TabView(selection: $selectedTab) {
            Tab("Reconcile", systemImage: "checklist", value: .reconcile) {
                // Exit returns to Welcome, which is where sample mode is entered.
                ReconcileView(model: model, exitSampleMode: { sampleModel = nil })
            }
            Tab("Settings", systemImage: "gearshape", value: .settings) {
                SettingsView(
                    model: model,
                    didSave: { selectedTab = .reconcile },
                    runSetup: {
                        setupIsClosable = !model.needsSetup
                        setupStartStep = .welcome
                    }
                )
            }
        }
        .tint(AppTheme.accent)
        .toolbarColorScheme(.dark, for: .tabBar)
        .toolbarBackground(.hidden, for: .tabBar)
        .preferredColorScheme(.light)
    }
}

#if DEBUG
#Preview("Fixture app") {
    ContentView(model: .fixturePreview())
}
#endif
