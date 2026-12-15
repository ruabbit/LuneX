#if os(macOS)
import SwiftUI

struct MacOSDiagnosticsWindow: View {
    @State private var isVisible = false

    var body: some View {
        NavigationStack {
            ZStack {
                if isVisible {
                    DiagnosticsView()
                }
            }
            .navigationTitle("Diagnostics")
        }
        .frame(minWidth: 680, minHeight: 520)
        .background(DiagnosticsWindowObserver(isVisible: $isVisible))
    }
}

private struct DiagnosticsWindowObserver: NSViewRepresentable {
    @Binding var isVisible: Bool

    func makeNSView(context: Context) -> DiagnosticsWindowVisibilityView {
        DiagnosticsWindowVisibilityView()
    }

    func updateNSView(_ view: DiagnosticsWindowVisibilityView, context: Context) {
        view.onVisibilityChange = { isVisible = $0 }
    }

    static func dismantleNSView(_ view: DiagnosticsWindowVisibilityView, coordinator: ()) {
        view.onVisibilityChange = nil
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
