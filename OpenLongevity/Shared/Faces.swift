import SwiftUI
import WidgetKit

/// The widgets' views are also drawn inside the app, for the pictures of them (`-OLScreen widgets`). WidgetKit gives a
/// widget its size and its background; in the app both come from here: the size to draw is set in the environment,
/// and the background goes behind the view.

private struct ShownFamilyKey: EnvironmentKey {
    static let defaultValue: WidgetFamily? = nil
}

extension EnvironmentValues {
    /// The widget size to draw when the view is not inside a widget; nil inside one.
    var shownFamily: WidgetFamily? {
        get { self[ShownFamilyKey.self] }
        set { self[ShownFamilyKey.self] = newValue }
    }
}

extension View {
    /// A widget's background: WidgetKit's container background inside a widget, the same view behind the content
    /// (which then fills the space it is offered, as a widget does) when drawn in the app.
    func faceBackground<Background: View>(@ViewBuilder _ background: @escaping () -> Background) -> some View {
        modifier(FaceBackground(background: background))
    }
}

private struct FaceBackground<Background: View>: ViewModifier {
    @Environment(\.shownFamily) private var shown
    let background: () -> Background

    func body(content: Content) -> some View {
        if shown == nil {
            content.containerBackground(for: .widget) { background() }
        } else {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { background() }
        }
    }
}
