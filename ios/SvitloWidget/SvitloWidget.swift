import SwiftUI
import WidgetKit

// Віджет «Світло»: стан зараз для першого місця і смужка на добу.
// Дані кладе застосунок (WidgetData у Dart) у спільні UserDefaults App Group.

private let appGroup = "group.ua.svitlo.svitloUa"

struct Payload {
  var name = "Є Світло"
  var queue = ""
  var accent = Color(red: 0.95, green: 0.72, blue: 0.02)
  var empty = false
  var iv: [(start: Int, end: Int, power: Int)] = []
  var t: [String: String] = [:]

  static func load() -> Payload? {
    guard let raw = UserDefaults(suiteName: appGroup)?.string(forKey: "svitlo"),
          let data = raw.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return nil }
    var p = Payload()
    p.name = obj["name"] as? String ?? p.name
    p.queue = obj["queue"] as? String ?? ""
    p.empty = obj["empty"] as? Bool ?? false
    if let hex = obj["accent"] as? String, let c = Color(hex: hex) { p.accent = c }
    if let list = obj["iv"] as? [[Any]] {
      p.iv = list.compactMap { a in
        guard a.count == 3,
              let s = (a[0] as? NSNumber)?.intValue,
              let e = (a[1] as? NSNumber)?.intValue,
              let w = (a[2] as? NSNumber)?.intValue
        else { return nil }
        return (s, e, w)
      }
    }
    p.t = obj["t"] as? [String: String] ?? [:]
    return p
  }

  func s(_ key: String, _ arg: String? = nil) -> String {
    let v = t[key] ?? key
    guard let arg else { return v }
    return v.replacingOccurrences(of: "{0}", with: arg)
  }

  func at(_ time: Int) -> (start: Int, end: Int, power: Int)? {
    iv.first { $0.start <= time && time < $0.end }
  }

  /// Моменти, коли змінюється стан (для оновлення віджета).
  var changes: [Date] {
    let now = Int(Date().timeIntervalSince1970)
    let times = Set(iv.flatMap { [$0.start, $0.end] }).filter { $0 > now }.sorted()
    return times.prefix(40).map { Date(timeIntervalSince1970: TimeInterval($0)) }
  }
}

extension Color {
  init?(hex: String) {
    var h = hex.trimmingCharacters(in: .whitespaces)
    if h.hasPrefix("#") { h.removeFirst() }
    guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
    self.init(
      red: Double((v >> 16) & 0xFF) / 255,
      green: Double((v >> 8) & 0xFF) / 255,
      blue: Double(v & 0xFF) / 255)
  }
}

struct Entry: TimelineEntry {
  let date: Date
  let payload: Payload?
}

struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> Entry { Entry(date: Date(), payload: nil) }

  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(Entry(date: Date(), payload: Payload.load()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    let p = Payload.load()
    var entries = [Entry(date: Date(), payload: p)]
    for d in p?.changes ?? [] { entries.append(Entry(date: d, payload: p)) }
    // Смужка зсувається щогодини, тож перемальовуємо хоча б раз на годину.
    completion(Timeline(entries: entries, policy: .after(Date().addingTimeInterval(3600))))
  }
}

private let kyivTime: DateFormatter = {
  let f = DateFormatter()
  f.dateFormat = "HH:mm"
  f.timeZone = TimeZone(identifier: "Europe/Kyiv")
  f.locale = Locale(identifier: "en_US_POSIX")
  return f
}()

struct SvitloWidgetView: View {
  let entry: Entry
  @Environment(\.colorScheme) var scheme
  @Environment(\.widgetFamily) var family

  var ink: Color { scheme == .dark ? Color(red: 0.95, green: 0.94, blue: 0.90) : Color(red: 0.11, green: 0.11, blue: 0.09) }
  var muted: Color { scheme == .dark ? Color(red: 0.60, green: 0.58, blue: 0.54) : Color(red: 0.48, green: 0.46, blue: 0.42) }
  var offColor: Color { scheme == .dark ? Color(red: 0.29, green: 0.28, blue: 0.25) : Color(red: 0.23, green: 0.22, blue: 0.20) }
  var lineColor: Color { scheme == .dark ? Color(red: 0.16, green: 0.16, blue: 0.15) : Color(red: 0.89, green: 0.87, blue: 0.83) }
  static func bg(_ scheme: ColorScheme) -> Color {
    scheme == .dark ? Color(red: 0.08, green: 0.08, blue: 0.07) : Color(red: 0.96, green: 0.95, blue: 0.93)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if let p = entry.payload {
        content(p)
      } else {
        Text("Є СВІТЛО").font(.system(size: 11, weight: .semibold)).foregroundColor(muted)
        Text("—").font(.system(size: 24, weight: .semibold)).foregroundColor(ink)
        Text("Відкрийте застосунок і додайте адресу").font(.system(size: 13)).foregroundColor(muted)
        Spacer(minLength: 0)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  @ViewBuilder
  func content(_ p: Payload) -> some View {
    let now = Int(entry.date.timeIntervalSince1970)
    let cur = p.at(now)
    let title = p.queue.isEmpty ? p.name : "\(p.name) · \(p.s("queue", p.queue))"
    Text(title.uppercased())
      .font(.system(size: 11, weight: .semibold))
      .foregroundColor(muted)
      .lineLimit(1)
    Text(status(p, cur))
      .font(.system(size: family == .systemSmall ? 22 : 26, weight: .semibold))
      .foregroundColor(cur?.power == 1 ? ink : p.accent)
      .lineLimit(1)
      .minimumScaleFactor(0.7)
    Text(sub(p, cur, now))
      .font(.system(size: 13))
      .foregroundColor(muted)
      .lineLimit(2)
    Spacer(minLength: 0)
    if !p.iv.isEmpty { strip(p, now) }
  }

  func status(_ p: Payload, _ cur: (start: Int, end: Int, power: Int)?) -> String {
    guard let cur else { return p.empty ? p.s("on") : "—" }
    switch cur.power {
    case 0: return p.s("on")
    case 1: return p.s("off")
    default: return p.s("maybe")
    }
  }

  func sub(_ p: Payload, _ cur: (start: Int, end: Int, power: Int)?, _ now: Int) -> String {
    guard let cur else { return p.empty ? p.s("none") : p.s("unknown") }
    // Кінець поточного стану: склеюємо сусідні проміжки з тим самим станом.
    var end = cur.end
    for x in p.iv where x.power == cur.power && x.start == end { end = x.end }
    if let last = p.iv.last?.end, end >= last, end - now > 86400 { return "" }
    let time = kyivTime.string(from: Date(timeIntervalSince1970: TimeInterval(end)))
    switch cur.power {
    case 0: return p.s("next", time)
    case 1: return p.s("back", time)
    default: return p.s("until", time)
    }
  }

  func strip(_ p: Payload, _ now: Int) -> some View {
    let from = now - now % 3600
    let slots = family == .systemSmall ? 24 : 48
    let step = 86400 / slots
    return GeometryReader { geo in
      ZStack(alignment: .leading) {
        HStack(spacing: 2) {
          ForEach(0..<slots, id: \.self) { i in
            RoundedRectangle(cornerRadius: 2)
              .fill(color(p, p.at(from + i * step + step / 2)?.power))
          }
        }
        .padding(.vertical, 3)
        RoundedRectangle(cornerRadius: 1.5)
          .fill(ink)
          .frame(width: 3)
          .offset(x: geo.size.width * CGFloat(now - from) / 86400 - 1.5)
      }
    }
    .frame(height: 16)
  }

  func color(_ p: Payload, _ power: Int?) -> Color {
    switch power {
    case 0: return p.accent
    case 1: return offColor
    case 2: return p.accent.opacity(0.45)
    default: return lineColor
    }
  }
}

struct BackgroundModifier: ViewModifier {
  @Environment(\.colorScheme) var scheme
  @ViewBuilder
  func body(content: Content) -> some View {
    if #available(iOS 17.0, *) {
      content.containerBackground(SvitloWidgetView.bg(scheme), for: .widget)
    } else {
      content.padding().background(SvitloWidgetView.bg(scheme))
    }
  }
}

@main
struct SvitloWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SvitloWidget", provider: Provider()) { entry in
      SvitloWidgetView(entry: entry).modifier(BackgroundModifier())
    }
    .configurationDisplayName("Є Світло")
    .description("Чи є світло зараз і графік на добу")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}
