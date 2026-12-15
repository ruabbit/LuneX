#if os(macOS)
import SwiftUI

struct MacOSDiagnosticsWindow: View {
    var body: some View {
        NavigationStack {
            DiagnosticsView()
                .navigationTitle("Diagnostics")
        }
        .frame(minWidth: 680, minHeight: 520)
    }
}

struct MacOSAppCommands: Commands {
    @FocusedValue(\.productWorkspaceReference) private var workspace
    let appModel: AppModel

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            let visible = workspace.map { appModel.streamOverlayVisibility(in: $0) == .visible } ?? false
            Button(visible ? "Hide Stream Controls" : "Show Stream Controls") {
                guard let workspace, appModel.stopStreamConfirmationSessionID(in: workspace) == nil else { return }
                appModel.setStreamOverlayVisibility(visible ? .hidden : .visible, in: workspace)
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            .disabled(workspace.map { !appModel.ownsStreamPresentation(in: $0)
                || appModel.stopStreamConfirmationSessionID(in: $0) != nil } ?? true)
        }
        CommandGroup(after: .newItem) {
            Button("Add Host...") {
                guard let workspace else { return }
                _ = appModel.presentAddHostSheet(in: workspace)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(workspace == nil)
        }
    }
}

private struct ProductWorkspaceFocusedValueKey: FocusedValueKey {
    typealias Value = ProductWorkspaceReference
}

extension FocusedValues {
    var productWorkspaceReference: ProductWorkspaceReference? {
        get { self[ProductWorkspaceFocusedValueKey.self] }
        set { self[ProductWorkspaceFocusedValueKey.self] = newValue }
    }
}
#endif
