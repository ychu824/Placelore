import SwiftUI
import SwiftData

/// What was asked of a place, with the text its dialogs show copied out:
/// a dialog is still on screen while it closes, and by then a deleted place
/// can no longer be read.
struct PlaceEditRequest: Identifiable {
    enum Kind {
        case rename
        case recategorize
        case delete
    }

    let id = UUID()
    let kind: Kind
    let place: Place
    let displayName: String
    let originalName: String
    let hasNickname: Bool
    let deleteMessage: String

    init(_ kind: Kind, _ place: Place) {
        self.kind = kind
        self.place = place
        displayName = place.displayName
        originalName = place.name
        hasNickname = place.nickname != nil
        let summary = PlaceSummary(place)
        deleteMessage = PlaceEditing.deleteMessage(
            name: place.displayName,
            visitCount: summary.visitCount,
            noteCount: summary.entryCount,
            photoCount: summary.photoCount
        )
    }
}

private struct PlaceEditDialogs: ViewModifier {
    @Environment(\.modelContext) private var modelContext
    @Binding var request: PlaceEditRequest?
    let onDelete: () -> Void

    /// Nil until the person types, so the field opens on the current name
    /// without an `onChange` racing the alert to fill it in.
    @State private var typedName: String?

    private var renaming: PlaceEditRequest? { request?.kind == .rename ? request : nil }
    private var deleting: PlaceEditRequest? { request?.kind == .delete ? request : nil }

    private var name: Binding<String> {
        Binding(
            get: { typedName ?? renaming?.displayName ?? "" },
            set: { typedName = $0 }
        )
    }

    private var categoryPlace: Binding<Place?> {
        Binding(
            get: { request?.kind == .recategorize ? request?.place : nil },
            set: { if $0 == nil { request = nil } }
        )
    }

    private func isShowing(_ kind: PlaceEditRequest.Kind) -> Binding<Bool> {
        Binding(
            get: { request?.kind == kind },
            set: { if !$0 { request = nil } }
        )
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: request?.id) { _, _ in
                typedName = nil
            }
            .alert("Rename Place", isPresented: isShowing(.rename), presenting: renaming) { request in
                TextField("Name", text: name)
                Button("Save") {
                    PlaceEditing.rename(request.place, to: typedName ?? request.displayName, in: modelContext)
                }
                if request.hasNickname {
                    Button("Reset to Original", role: .destructive) {
                        PlaceEditing.resetName(of: request.place, in: modelContext)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { request in
                Text("Original name: \(request.originalName)")
            }
            .sheet(item: categoryPlace) { place in
                CategoryPickerSheet(place: place)
                    .presentationDetents([.medium, .large])
            }
            .alert("Delete Place?", isPresented: isShowing(.delete), presenting: deleting) { request in
                Button("Delete", role: .destructive) {
                    PlaceEditing.delete(request.place, in: modelContext)
                    onDelete()
                }
                Button("Cancel", role: .cancel) {}
            } message: { request in
                Text(request.deleteMessage)
            }
    }
}

extension View {
    /// The rename, category and delete dialogs for whichever place `request`
    /// names. Attach it once per screen, outside any list row.
    func placeEditing(_ request: Binding<PlaceEditRequest?>, onDelete: @escaping () -> Void = {}) -> some View {
        modifier(PlaceEditDialogs(request: request, onDelete: onDelete))
    }
}
