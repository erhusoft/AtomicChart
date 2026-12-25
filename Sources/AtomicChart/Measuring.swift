import AtomicUI
import Foundation

/// The sizes of the views of a chart that aren't texts, which are known once they are on the screen.
struct SizesKey: PreferenceKey {
    static var defaultValue: [String: CGSize] { [:] }
    static func reduce(value: inout [String: CGSize], nextValue: () -> [String: CGSize]) { value.merge(nextValue()) { $1 } }
}

extension View {
    /// Tells the chart its size, if it has a name to do so.
    @ViewBuilder func measured(_ name: String?) -> some View {
        if let name {
            background(GeometryReader { Color.clear.preference(key: SizesKey.self, value: [name: $0.size]) })
        } else {
            self
        }
    }
}

/// A view that, for what is measured, is only a text.
protocol TextHolder { nonisolated var heldText: Text? { get } }

extension Text: TextHolder { nonisolated var heldText: Text? { self } }
extension Optional: TextHolder where Wrapped: View { nonisolated var heldText: Text? { self.flatMap { ($0 as? any TextHolder)?.heldText } } }
extension _ConditionalContent: TextHolder where TrueContent: View, FalseContent: View {
    nonisolated var heldText: Text? {
        switch storage {
        case .trueContent(let view): (view as? any TextHolder)?.heldText
        case .falseContent(let view): (view as? any TextHolder)?.heldText
        }
    }
}

func text(in view: some View) -> Text? { (view as? any TextHolder)?.heldText }
