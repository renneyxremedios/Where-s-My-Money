import SwiftUI
import WidgetKit

private struct Purchase: Decodable, Identifiable {
    let id, note, category, day: String
    let amount: Int64
    let counted: Bool
    var label: String { note.isEmpty ? (category.hasPrefix("custom:") ? String(category.dropFirst(7)) : category.capitalized) : note }
}

private struct StoredLedger: Decodable {
    let currency: String
    let funds: Int64?
    let expenses: [Purchase]
    let income: [Credit]?

    struct Credit: Decodable {
        let amount: Int64
    }
}

private struct Summary: TimelineEntry {
    let date: Date
    var currency = "PHP"
    var balance: Int64?
    var spent: Int64 = 0
    var purchases: [Purchase] = []
    var unavailable = false
}

private struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Summary { Summary(date: Date(), balance: 81500, spent: 18500) }
    func getSnapshot(in context: Context, completion: @escaping (Summary) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        completion(entries().first!)
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Summary>) -> Void) {
        let values = entries()
        completion(Timeline(entries: values, policy: .after(values.last!.date)))
    }

    private func entries() -> [Summary] {
        let now = Date()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        do {
            let text = try SharedLedger.read()
            let ledger = try text.map { try JSONDecoder().decode(StoredLedger.self, from: Data($0.utf8)) }
            let day = DateFormatter()
            day.locale = Locale(identifier: "en_US_POSIX")
            day.calendar = calendar
            day.timeZone = calendar.timeZone
            day.dateFormat = "yyyy-MM-dd"
            let expenses = ledger?.expenses ?? []
            let income = (ledger?.income ?? []).reduce(Int64(0)) { $0 + $1.amount }
            let spent = expenses.filter(\.counted).reduce(Int64(0)) { $0 + $1.amount }
            let balance = ledger?.funds.map { $0 + income - spent }
            return [now, midnight].map { date in
                let key = day.string(from: date)
                let today = expenses.filter { $0.day == key && $0.category != "receivables" }
                return Summary(date: date, currency: ledger?.currency ?? "PHP",
                               balance: balance, spent: today.reduce(0) { $0 + $1.amount },
                               purchases: Array(today.prefix(3)))
            }
        } catch {
            return [Summary(date: now, unavailable: true), Summary(date: now.addingTimeInterval(900), unavailable: true)]
        }
    }
}

private let currencyPrefixes = [
    "TWD": "NT$", "USD": "US$", "EUR": "€", "JPY": "¥", "KRW": "₩",
    "PHP": "₱", "GBP": "£", "AUD": "A$", "CAD": "C$", "CNY": "CN¥",
    "HKD": "HK$", "INR": "₹", "MYR": "RM ", "NZD": "NZ$", "SGD": "S$", "THB": "฿"
]

private func money(_ hundredths: Int64, currency: String) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.minimumFractionDigits = hundredths % 100 == 0 ? 0 : 2
    formatter.maximumFractionDigits = 2
    let value = NSDecimalNumber(value: hundredths.magnitude).dividing(by: 100)
    let sign = hundredths < 0 ? "−" : ""
    let prefix = currencyPrefixes[currency] ?? "\(currency) "
    return sign + prefix + (formatter.string(from: value) ?? value.stringValue)
}

private struct SummaryView: View {
    let entry: Summary
    @Environment(\.widgetFamily) private var family
    private let blue = Color(red: 0.20, green: 0.32, blue: 0.82)
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Label("Today", systemImage: "wallet.pass.fill").font(.caption.bold())
                Spacer(minLength: 3)
                if entry.unavailable {
                    Text("Open the app to view your totals").font(.caption)
                } else {
                    Text(entry.balance == nil ? "Spent today" : "Available money").font(.caption)
                    Text(money(entry.balance ?? entry.spent, currency: entry.currency)).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.5).privacySensitive()
                    if entry.balance != nil {
                        Text("Spent today  \(money(entry.spent, currency: entry.currency))").font(.caption2).lineLimit(2).privacySensitive()
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if family == .systemMedium && !entry.unavailable {
                Divider().overlay(Color.white.opacity(0.35))
                VStack(alignment: .leading, spacing: 7) {
                    Text("Today's expenses").font(.caption.bold())
                    if entry.purchases.isEmpty { Text("No expenses yet").font(.caption2) }
                    ForEach(entry.purchases) { purchase in
                        HStack(spacing: 4) {
                            Text(purchase.label).lineLimit(1)
                            Spacer(minLength: 2)
                            Text(money(purchase.amount, currency: entry.currency))
                                .lineLimit(1).minimumScaleFactor(0.65)
                        }.font(.caption2).privacySensitive()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundColor(.white)
        .modifier(WidgetBackground(color: blue))
        .widgetURL(URL(string: "wheresmymoney:///today"))
    }
}
private struct WidgetBackground: ViewModifier {
    let color: Color
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(for: .widget) { color }
        } else {
            content.padding().background(color)
        }
    }
}
@main
struct MoneyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedLedger.widgetKind, provider: Provider()) { SummaryView(entry: $0) }
            .configurationDisplayName("Where's My Money?")
            .description("Your available money and today's expenses.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
