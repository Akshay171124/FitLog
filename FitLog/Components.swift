import SwiftUI
import UIKit

@MainActor
func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

struct NoticeView: View {
    let text: String
    var tab: TabTheme = .food

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(tab.accent.color).frame(width: 4)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.text.color)
                .padding(.vertical, 2)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .card()
    }
}

struct Labeled<Content: View>: View {
    let label: String
    let content: Content

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(Theme.secondaryText.color)
            content
        }
    }
}

// A text field for numbers that keeps what you type (like "90.") while saving the parsed value.
struct NumberField: View {
    let placeholder: String
    let decimal: Bool
    let commit: (Double?) -> Void
    @State private var text: String

    init(_ placeholder: String, initial: Double?, decimal: Bool = true, commit: @escaping (Double?) -> Void) {
        self.placeholder = placeholder
        self.decimal = decimal
        self.commit = commit
        _text = State(initialValue: initial.map { NumberField.display($0) } ?? "")
    }

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(decimal ? .decimalPad : .numberPad)
            .multilineTextAlignment(.center)
            .insetField()
            .onChange(of: text) { _, newValue in
                commit(NumberField.parse(newValue))
            }
    }

    static func display(_ v: Double) -> String {
        if v == v.rounded() && abs(v) < 1_000_000_000 { return String(Int(v)) }
        return String(v)
    }

    static func parse(_ s: String) -> Double? {
        let t = s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, let v = Double(t), v.isFinite else { return nil }
        return v
    }
}

struct TextInput: View {
    let placeholder: String
    let limit: Int
    let onType: ((String) -> Void)?
    let commit: (String) -> Void
    @State private var text: String

    /// `commit` gets the text cut to `limit` characters, 80 unless set (what is saved); `onType`, if set, gets it as typed.
    init(_ placeholder: String, initial: String, limit: Int = 80, onType: ((String) -> Void)? = nil,
         commit: @escaping (String) -> Void) {
        self.placeholder = placeholder
        self.limit = limit
        self.onType = onType
        self.commit = commit
        _text = State(initialValue: initial)
    }

    var body: some View {
        TextField(placeholder, text: $text)
            .insetField()
            .onChange(of: text) { _, newValue in
                onType?(newValue)
                commit(String(newValue.prefix(limit)))
            }
    }
}

struct OptionChip: View {
    let title: String
    let subtitle: String?
    let selected: Bool
    var tab: TabTheme = .food
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(selected ? tab.onHeader.color : Theme.secondaryText.color)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .foregroundStyle(selected ? tab.onHeader.color : Theme.text.color)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(selected ? tab.accent.color : Theme.inset.color)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct RoundIconButton: View {
    let systemName: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.headline)
                .frame(width: 44, height: 44)
                .foregroundStyle(Theme.text.color)
                .background(Circle().fill(Theme.inset.color))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct MacroBar: View {
    let label: String
    let value: Double
    let target: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(fmt(value)) of \(fmt(target)) g")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText.color)
                    .monospacedDigit()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track.color)
                    Capsule()
                        .fill(color)
                        .frame(width: g.size.width * CGFloat(target > 0 ? min(1, max(0, value / target)) : 0))
                }
            }
            .frame(height: 8)
        }
        .animation(.easeOut(duration: 0.3), value: value)
    }
}

// MARK: Calorie ring

struct CalorieRing: View {
    @Environment(\.colorScheme) private var scheme
    let eaten: Double
    let target: Double

    init(eaten: Double, target: Double) {
        self.eaten = eaten
        self.target = target
    }

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let ratio = target > 0 ? min(1, max(0, eaten / target)) : 0
            let over = eaten > target
            let fill = over ? Theme.over.color : TabTheme.food.accent.color
            ZStack {
                Circle().stroke(Theme.track.color, lineWidth: s * 0.11)
                Circle()
                    .trim(from: 0, to: CGFloat(ratio))
                    .stroke(fill, style: StrokeStyle(lineWidth: s * 0.11, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(eaten > 0 ? 1 : 0)
                    .shadow(color: scheme == .dark ? fill.opacity(0.35) : .clear, radius: 9)
                VStack(spacing: 0) {
                    Text(fmt(abs(target - eaten)))
                        .font(.system(size: s * 0.21, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(over ? Theme.over.color : TabTheme.food.accentText.color)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(over ? "kcal over" : "kcal left")
                        .font(.caption2)
                        .foregroundStyle(Theme.secondaryText.color)
                }
                .padding(s * 0.16)
            }
            .frame(width: s, height: s)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.easeOut(duration: 0.4), value: eaten)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(fmt(eaten)) of \(fmt(target)) calories eaten")
    }
}

// MARK: Cards, pills and the tab header

extension View {
    func card(padding: CGFloat = 12) -> some View {
        modifier(CardStyle(padding: padding))
    }

    // Screen background, plus a navigation bar in the header’s top colour so the
    // header reaches the top edge. The bar’s colour scheme sets the status bar text:
    // dark on amber, cyan and lime, white on violet, in light and dark mode alike.
    func tabChrome(_ tab: TabTheme) -> some View {
        self
            .background(Theme.background.color.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(tab.gradient.0.color, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(tab.onHeader.luminance < 0.5 ? .light : .dark, for: .navigationBar)
    }

    // The card shadow on its own, for small white shapes on the light background.
    func softShadow() -> some View {
        modifier(SoftShadow())
    }

    func insetField() -> some View {
        self
            .padding(.horizontal, 10)
            .frame(minHeight: 38)
            .foregroundStyle(Theme.text.color)
            .background(RoundedRectangle(cornerRadius: 9).fill(Theme.inset.color))
    }
}

struct SoftShadow: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.shadow(color: scheme == .dark ? .clear : Theme.cardShadow, radius: 6, y: 2)
    }
}

struct CardStyle: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(Theme.card.color)
                    .shadow(color: scheme == .dark ? .clear : Theme.cardShadow, radius: 8, y: 2)
            )
    }
}

struct Pill: View {
    let text: String
    let tab: TabTheme

    init(_ text: String, tab: TabTheme) {
        self.text = text
        self.tab = tab
    }

    var body: some View {
        // A lighter wash under dark header text and a darker one under white text,
        // so the pill always keeps or improves the header’s contrast.
        let darkText = tab.onHeader.luminance < 0.5
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(darkText ? Color.white.opacity(0.28) : Color.black.opacity(0.15)))
    }
}

struct TabHeader<Pills: View>: View {
    let tab: TabTheme
    let headline: String
    let progress: Double?
    let pills: Pills

    init(tab: TabTheme, headline: String, progress: Double?, @ViewBuilder pills: () -> Pills) {
        self.tab = tab
        self.headline = headline
        self.progress = progress
        self.pills = pills()
    }

    var body: some View {
        let ink = tab.onHeader.color
        VStack(alignment: .leading, spacing: 8) {
            Text(headline)
                .font(.system(size: 24, weight: .heavy))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) { pills }
            if let progress {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(ink.opacity(0.18))
                        Capsule().fill(ink)
                            .frame(width: g.size.width * CGFloat(min(1, max(0, progress))))
                    }
                }
                .frame(height: 5)
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(ink)
        .background(tab.headerGradient)
    }
}

// Small text in the navigation bar, in the header’s text colour.
struct BarTitle: View {
    let text: String
    let tab: TabTheme

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(tab.onHeader.color)
    }
}

// Previous or next day, in the navigation bar.
struct DayNavButton: View {
    let icon: String
    let label: String
    let enabled: Bool
    let tab: TabTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tab.onHeader.color.opacity(enabled ? 1 : 0.35))
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
