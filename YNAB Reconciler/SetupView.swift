import SwiftUI
import TransactionKit

/// The guided setup (plan 006): Up token, YNAB sign-in, then the plan and accounts from lists.
/// Each step saves its result as it completes, so a relaunch resumes at the first unsaved step.
struct SetupView: View {
    @Bindable var model: ReconcileViewModel
    /// "Run first reconcile".
    let onFinish: () -> Void
    /// Set when setup was reopened from Settings, so it can be left without finishing.
    let onClose: (() -> Void)?
    /// "Try with sample data" on the Welcome step.
    let onTrySampleData: () -> Void

    @State private var step: SetupStep

    init(
        model: ReconcileViewModel,
        startStep: SetupStep,
        onFinish: @escaping () -> Void,
        onClose: (() -> Void)? = nil,
        onTrySampleData: @escaping () -> Void = {}
    ) {
        self.model = model
        self.onFinish = onFinish
        self.onClose = onClose
        self.onTrySampleData = onTrySampleData
        _step = State(initialValue: startStep)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .welcome:
                    WelcomeStep(
                        onSetUp: {
                            model.completeSetupWelcome()
                            step = .up
                        },
                        onTrySampleData: onTrySampleData
                    )
                case .up:
                    UpTokenStep(model: model) { step = .ynab }
                case .ynab:
                    YNABSignInStep(model: model) { step = .ynabPlan }
                case .ynabPlan:
                    PickerStep(
                        model: model,
                        kind: .ynabPlan,
                        title: "YNAB plan",
                        explanation: "Pick the YNAB plan that holds your Up spending."
                    ) { step = .ynabAccount }
                case .ynabAccount:
                    PickerStep(
                        model: model,
                        kind: .ynabAccount,
                        title: "YNAB account",
                        explanation: "Pick the YNAB account you enter your Up spending into."
                    ) { step = .upAccount }
                case .upAccount:
                    PickerStep(
                        model: model,
                        kind: .upAccount,
                        title: "Up account",
                        explanation: "Pick the Up account to compare, or use all of them."
                    ) { step = .done }
                case .done:
                    DoneStep(onFinish: onFinish)
                }
            }
            .appListSurface()
            .navigationTitle("Set up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if step != .welcome {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back") {
                            if let previous = SetupStep(rawValue: step.rawValue - 1) {
                                step = previous
                            }
                        }
                    }
                }
                if let onClose {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Close", action: onClose)
                    }
                }
            }
        }
    }
}

// MARK: - Steps

private struct WelcomeStep: View {
    let onSetUp: () -> Void
    let onTrySampleData: () -> Void

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Welcome to Reconciler")
                        .font(.title2)
                        .fontWeight(.semibold)
                    Text("Reconciler compares your Up transactions with the YNAB account you keep by hand, shows what is missing or different, and enters the missing ones into YNAB for you.")
                }
                .padding(.vertical, 4)
            }
            .appCardRows()

            Section {
                SetupPrimaryButton("Set up", action: onSetUp)
                Button("Try with sample data", action: onTrySampleData)
                    .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
        }
    }
}

private struct UpTokenStep: View {
    @Bindable var model: ReconcileViewModel
    let onContinue: () -> Void

    @State private var token: String
    @State private var error: SetupError?
    @State private var isChecking = false

    init(model: ReconcileViewModel, onContinue: @escaping () -> Void) {
        self.model = model
        self.onContinue = onContinue
        _token = State(initialValue: model.upToken)
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Up personal access token")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    SecureField("Enter Up API token", text: $token)
                        .textContentType(.password)
                        .accessibilityLabel("Up API token")
                }
                Link("How do I get one?", destination: URL(string: "https://api.up.com.au/getting_started")!)
            } header: {
                Text("Up")
            } footer: {
                Text("Your token is stored only in this iPhone's Keychain and is read-only in Up.")
            }
            .appCardRows()

            if let error {
                SetupErrorSection(error: error) { Task { await check() } }
            }

            Section {
                SetupPrimaryButton("Continue", isWorking: isChecking) {
                    Task { await check() }
                }
                .disabled(token.isEmpty || isChecking)
            }
            .listRowBackground(Color.clear)
        }
    }

    private func check() async {
        isChecking = true
        defer { isChecking = false }
        do {
            try await model.verifyAndSaveUpToken(token)
            error = nil
            onContinue()
        } catch {
            self.error = error
        }
    }
}

private struct YNABSignInStep: View {
    @Bindable var model: ReconcileViewModel
    let onContinue: () -> Void

    private var isSignedIn: Bool {
        if case .signedIn = model.ynabSignInState { return true }
        return false
    }

    var body: some View {
        Form {
            Section {
                if isSignedIn {
                    Label("Signed in to YNAB", systemImage: "checkmark.circle.fill")
                } else {
                    Text("Sign in so Reconciler can read your YNAB plan and add the transactions you approve.")
                    if model.ynabSignInState == .expired {
                        Text("Your YNAB session has expired.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("YNAB")
            }
            .appCardRows()

            if !isSignedIn, let message = model.statusMessage {
                Section {
                    Label(message, systemImage: "info.circle")
                        .foregroundStyle(.secondary)
                }
                .appCardRows()
            }

            Section {
                if isSignedIn {
                    SetupPrimaryButton("Continue", action: onContinue)
                } else {
                    SetupPrimaryButton("Sign in with YNAB") {
                        Task { await model.signInToYNAB() }
                    }
                }
            }
            .listRowBackground(Color.clear)
        }
    }
}

private struct PickerStep: View {
    @Bindable var model: ReconcileViewModel
    let kind: AccountPickerKind
    let title: String
    let explanation: String
    let onContinue: () -> Void

    @State private var options: [PickerOption] = []
    @State private var selectionID: String?

    var body: some View {
        Form {
            Section {
                Text(explanation)
            } header: {
                Text(title)
            }
            .appCardRows()

            AccountOptionsSection(model: model, kind: kind, selectionID: $selectionID) { loaded in
                options = loaded
                if selectionID == nil {
                    selectionID = model.preselectedOptionID(for: kind, in: loaded)
                }
            }

            Section {
                SetupPrimaryButton("Continue") {
                    guard let option = options.first(where: { $0.id == selectionID }) else { return }
                    model.select(option, for: kind)
                    onContinue()
                }
                .disabled(selectionID == nil)
            }
            .listRowBackground(Color.clear)
        }
    }
}

private struct DoneStep: View {
    let onFinish: () -> Void

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Label("You're all set", systemImage: "checkmark.seal.fill")
                        .font(.title3)
                        .fontWeight(.semibold)
                    Text("You can change any of these choices later in Settings.")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            .appCardRows()

            Section {
                SetupPrimaryButton("Run first reconcile", action: onFinish)
            }
            .listRowBackground(Color.clear)
        }
    }
}

// MARK: - Shared pieces

/// The rows of a plan or account list, with a checkmark on the selected one. Used by
/// setup and by the Settings pickers.
struct AccountOptionsSection: View {
    let model: ReconcileViewModel
    let kind: AccountPickerKind
    @Binding var selectionID: String?
    var didLoad: ([PickerOption]) -> Void = { _ in }
    var didTap: (PickerOption) -> Void = { _ in }

    @State private var options: [PickerOption]?
    @State private var error: SetupError?
    @State private var isLoading = false

    var body: some View {
        Group {
            if let error {
                SetupErrorSection(error: error) { Task { await load() } }
            } else if let options {
                Section {
                    if options.isEmpty {
                        Text("Nothing to choose from.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(options) { option in
                        Button {
                            selectionID = option.id
                            didTap(option)
                        } label: {
                            HStack {
                                Text(option.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if let cents = option.balanceCents {
                                    Text(Money(cents: cents).dollars)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                Image(systemName: "checkmark")
                                    .foregroundStyle(AppTheme.accent)
                                    .opacity(option.id == selectionID ? 1 : 0)
                                    .accessibilityHidden(true)
                            }
                        }
                        // Keep names readable rather than drawn in the button tint.
                        .tint(.primary)
                        .accessibilityAddTraits(option.id == selectionID ? .isSelected : [])
                    }
                }
                .appCardRows()
            } else {
                Section {
                    HStack {
                        ProgressView()
                        Text("Loading…")
                            .foregroundStyle(.secondary)
                    }
                }
                .appCardRows()
            }
        }
        // Inside a Form the task is attached to every row of whichever branch is showing,
        // so it fires again each time the branches swap. Load only once; Retry reloads.
        .task {
            guard options == nil, error == nil else { return }
            await load()
        }
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        error = nil
        options = nil
        do {
            let loaded = try await model.pickerOptions(for: kind)
            options = loaded
            didLoad(loaded)
        } catch {
            self.error = error
        }
    }
}

/// The Settings screen for one list: tapping a row saves it and goes back.
struct AccountPickerScreen: View {
    let model: ReconcileViewModel
    let kind: AccountPickerKind
    let title: String

    @Environment(\.dismiss) private var dismiss
    @State private var selectionID: String?

    var body: some View {
        Form {
            AccountOptionsSection(
                model: model,
                kind: kind,
                selectionID: $selectionID,
                // Settings already shows "All accounts" when no Up account is stored; tick it.
                didLoad: { _ in
                    selectionID = model.selectedOptionID(for: kind)
                        ?? (kind == .upAccount ? PickerOption.allUpAccountsID : nil)
                },
                didTap: { option in
                    model.select(option, for: kind)
                    dismiss()
                }
            )
        }
        .appListSurface()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SetupErrorSection: View {
    let error: SetupError
    let retry: () -> Void

    var body: some View {
        Section {
            Label(error.message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
            if error.isRetryable {
                Button("Retry", action: retry)
            }
        }
        .appCardRows()
    }
}

private struct SetupPrimaryButton: View {
    let title: String
    var isWorking = false
    let action: () -> Void

    init(_ title: String, isWorking: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isWorking = isWorking
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack {
                if isWorking {
                    ProgressView()
                        .tint(.white)
                }
                Text(title)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(AppTheme.standout)
        .foregroundStyle(.white)
    }
}

#if DEBUG
#Preview("Setup · Welcome") {
    SetupView(model: .fixturePreview(), startStep: .welcome, onFinish: {})
}
#endif
