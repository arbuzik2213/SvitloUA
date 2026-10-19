import SwiftUI
import WidgetKit

// Віджет «Є Світло» — як на Android: тема й колір застосунку, три розміри,
// список місць, екстрені відключення. Дані кладе застосунок (WidgetData у
// Dart) у спільні UserDefaults App Group.

// MARK: - App Group

/// Справжня назва App Group: при переподписі (Impactor, Sideloadly) її можуть
/// змінити, тому читаємо з embedded.mobileprovision, а не з коду.
enum SharedGroup {
  static let fallback = "group.ua.svitlo.svitloUa"
  static let id: String = {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
          let data = try? Data(contentsOf: url),
          let text = String(data: data, encoding: .isoLatin1),
          let start = text.range(of: "<?xml"),
          let end = text.range(of: "</plist>"),
          let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .isoLatin1),
          let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
          let ent = plist["Entitlements"] as? [String: Any],
          let groups = ent["com.apple.security.application-groups"] as? [String],
          let first = groups.first
    else { return fallback }
    return first
  }()
}

// MARK: - Дані

struct Iv {
  let start: Int
  let end: Int
  let power: Int  // 0 є, 1 немає, 2 можливо
}

struct PlaceRow: Identifiable {
  let id = UUID()
  let name: String
  let queue: String
  let street: String
  let iv: [Iv]
  let empty: Bool
  let em: Bool
}

struct Palette {
  var bg: Color, ink: Color, muted: Color, line: Color, on: Color, off: Color, maybe: Color, onAccent: Color
}

func hexColor(_ any: Any?, _ fallback: String) -> Color {
  var h = ((any as? String) ?? fallback).trimmingCharacters(in: .whitespaces)
  if h.hasPrefix("#") { h.removeFirst() }
  guard h.count == 6, let v = UInt32(h, radix: 16) else { return hexColor(fallback, "#000000") }
  return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

func palette(_ d: [String: Any]?, night: Bool) -> Palette {
  let p = d ?? [:]
  return Palette(
    bg: hexColor(p["bg"], night ? "#12110F" : "#F3EFE6"),
    ink: hexColor(p["ink"], night ? "#EFEBE2" : "#1C1B18"),
    muted: hexColor(p["muted"], night ? "#8D877C" : "#78736A"),
    line: hexColor(p["line"], night ? "#2E2C28" : "#DCD6C9"),
    on: hexColor(p["on"], night ? "#F5C02A" : "#F2B705"),
    off: hexColor(p["off"], night ? "#57534B" : "#2B2A26"),
    maybe: hexColor(p["maybe"], night ? "#6B6455" : "#C9BFA8"),
    onAccent: hexColor(p["onAccent"], "#1C1B18"))
}

func parseIv(_ any: Any?) -> [Iv] {
  guard let list = any as? [[Any]] else { return [] }
  return list.compactMap { a in
    guard a.count == 3,
          let s = (a[0] as? NSNumber)?.intValue,
          let e = (a[1] as? NSNumber)?.intValue,
          let w = (a[2] as? NSNumber)?.intValue
    else { return nil }
    return Iv(start: s, end: e, power: w)
  }
}

struct Payload {
  var name = "Є Світло"
  var queue = ""
  var street = ""
  var empty = false
  var em = false
  var iv: [Iv] = []
  var places: [PlaceRow] = []
  var t: [String: String] = [:]
  var mode = "system"
  var style = "solid"
  var day: [String: Any]? = nil
  var night: [String: Any]? = nil

  static func load() -> Payload? {
    let defaults = UserDefaults(suiteName: SharedGroup.id) ?? UserDefaults(suiteName: SharedGroup.fallback)
    guard let raw = defaults?.string(forKey: "svitlo"),
          let data = raw.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return nil }
    var p = Payload()
    p.name = obj["name"] as? String ?? p.name
    p.queue = obj["queue"] as? String ?? ""
    p.street = obj["street"] as? String ?? ""
    p.empty = obj["empty"] as? Bool ?? false
    p.em = obj["em"] as? Bool ?? false
    p.iv = parseIv(obj["iv"])
    p.t = obj["t"] as? [String: String] ?? [:]
    p.mode = obj["mode"] as? String ?? "system"
    p.style = obj["style"] as? String ?? "solid"
    p.day = obj["day"] as? [String: Any]
    p.night = obj["night"] as? [String: Any]
    if let list = obj["places"] as? [[String: Any]] {
      p.places = list.map { o in
        PlaceRow(name: o["name"] as? String ?? "", queue: o["queue"] as? String ?? "",
                 street: o["street"] as? String ?? "", iv: parseIv(o["iv"]),
                 empty: o["empty"] as? Bool ?? false, em: o["em"] as? Bool ?? false)
      }
    }
    return p
  }

  func s(_ key: String, _ arg: String? = nil) -> String {
    let v = t[key] ?? ""
    guard let arg else { return v }
    return v.replacingOccurrences(of: "{0}", with: arg)
  }

  /// Моменти, коли змінюється стан (для оновлення віджета).
  var changes: [Date] {
    let now = Int(Date().timeIntervalSince1970)
    var all = Set(iv.flatMap { [$0.start, $0.end] })
    for pl in places { for x in pl.iv { all.insert(x.start); all.insert(x.end) } }
    return all.filter { $0 > now }.sorted().prefix(40).map { Date(timeIntervalSince1970: TimeInterval($0)) }
  }
}

// MARK: - Стан на хвилину

private let kyiv = TimeZone(identifier: "Europe/Kyiv") ?? .current
private let hm: DateFormatter = {
  let f = DateFormatter()
  f.dateFormat = "HH:mm"
  f.timeZone = kyiv
  f.locale = Locale(identifier: "en_US_POSIX")
  return f
}()
func timeText(_ sec: Int) -> String { hm.string(from: Date(timeIntervalSince1970: TimeInterval(sec))) }

struct Status {
  let title: String
  let sub: String
  let power: Int?     // поточний стан
  let endTime: Int?   // коли зміниться
}

func status(_ p: Payload, iv: [Iv], empty: Bool, em: Bool, now: Int) -> Status {
  let cur = iv.first { $0.start <= now && now < $0.end }
  guard let cur else {
    if em { return Status(title: p.s("emOff"), sub: p.s("emSub"), power: nil, endTime: nil) }
    if empty { return Status(title: p.s("noSched"), sub: p.s("noSchedSub"), power: nil, endTime: nil) }
    return Status(title: "—", sub: p.s("unknown"), power: nil, endTime: nil)
  }
  var end = cur.end
  for x in iv where x.power == cur.power && x.start == end { end = x.end }
  let known = !(end >= (iv.last?.end ?? 0) && end - now > 86400)
  let title = cur.power == 0 ? p.s("on") : cur.power == 1 ? p.s("off") : p.s("maybe")
  var sub = ""
  if known {
    let tm = timeText(end)
    sub = cur.power == 0 ? p.s("next", tm) : cur.power == 1 ? p.s("back", tm) : p.s("until", tm)
  }
  return Status(title: title, sub: sub, power: cur.power, endTime: known ? end : nil)
}

// MARK: - Timeline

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
    // Смужка зсувається щогодини — перемальовуємо хоча б раз на 30 хв.
    completion(Timeline(entries: entries, policy: .after(Date().addingTimeInterval(1800))))
  }
}

// MARK: - Вигляд

private let red = Color(red: 0.85, green: 0.27, blue: 0.18)

func display(_ size: CGFloat) -> Font { .custom("Unbounded", size: size).weight(.bold) }

struct Look {
  let pal: Palette
  let style: String
  let colorful: Bool
  let colorOn: Bool

  init(_ p: Payload?, scheme: ColorScheme, power: Int?) {
    let night: Bool
    switch p?.mode ?? "system" {
    case "light": night = false
    case "dark": night = true
    default: night = scheme == .dark
    }
    pal = palette(night ? p?.night : p?.day, night: night)
    style = p?.style ?? "solid"
    colorful = style == "color"
    colorOn = colorful && power != 1
  }

  var bg: Color {
    if colorful { return colorOn ? pal.on : Color(red: 0.11, green: 0.11, blue: 0.09) }
    if style == "glass" { return pal.bg.opacity(0.66) }
    return pal.bg
  }
  var ink: Color { colorful ? (colorOn ? pal.onAccent : Color(red: 0.94, green: 0.92, blue: 0.89)) : pal.ink }
  var muted: Color { colorful ? ink.opacity(0.62) : pal.muted }
  var line: Color { colorful ? ink.opacity(0.16) : pal.line }
  var barOn: Color { colorful && colorOn ? ink : pal.on }
  var barOff: Color { colorful && colorOn ? ink.opacity(0.22) : pal.off }
  var barMaybe: Color { colorful && colorOn ? ink.opacity(0.5) : pal.maybe }

  func statusColor(_ st: Status, em: Bool) -> Color {
    if em && st.power == nil && !colorful { return red }
    if st.power == 1 || colorful { return ink }
    return barOn
  }
}

struct Strip: View {
  let iv: [Iv]
  let from: Int
  let span: Int
  let slots: Int
  let now: Int
  let look: Look
  var dimPast = false

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .leading) {
        HStack(spacing: slots > 30 ? 2 : 3) {
          ForEach(0..<slots, id: \.self) { i in
            let step = span / slots
            let t0 = from + i * step
            let x = iv.first { $0.start <= t0 + step / 2 && t0 + step / 2 < $0.end }
            RoundedRectangle(cornerRadius: 2.5)
              .fill(color(x?.power).opacity(dimPast && t0 + step <= now ? 0.35 : 1))
          }
        }
        if now >= from && now < from + span {
          RoundedRectangle(cornerRadius: 1.5)
            .fill(look.ink)
            .frame(width: 3, height: geo.size.height + 6)
            .offset(x: geo.size.width * CGFloat(now - from) / CGFloat(span) - 1.5)
        }
      }
    }
  }

  func color(_ power: Int?) -> Color {
    switch power {
    case 0: return look.barOn
    case 1: return look.barOff
    case 2: return look.barMaybe
    default: return look.line
    }
  }
}

struct HourLabels: View {
  let from: Int
  let span: Int
  let first: String?
  let look: Look

  var body: some View {
    HStack {
      ForEach(0..<5, id: \.self) { i in
        let t0 = from + span * i / 4
        let txt = i == 0 && first != nil ? first! : (i == 4 && span == 86400 ? "24" : String(timeText(t0).prefix(i == 0 || span == 86400 ? 2 : 5)))
        Text(txt).font(.system(size: 10, weight: .medium)).foregroundColor(look.muted)
        if i < 4 { Spacer(minLength: 0) }
      }
    }
  }
}

struct Header: View {
  let p: Payload
  let look: Look
  let st: Status

  var body: some View {
    HStack(spacing: 7) {
      dot
      Text(p.street.isEmpty ? p.name : "\(p.name) · \(p.street)")
        .font(.system(size: 12, weight: .medium))
        .foregroundColor(look.muted)
        .lineLimit(1)
      Spacer(minLength: 4)
      if !p.queue.isEmpty {
        Text(p.s("queue", p.queue).uppercased())
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundColor(look.ink)
          .lineLimit(1)
          .layoutPriority(1)
      }
    }
  }

  @ViewBuilder var dot: some View {
    if st.power == 1 {
      Circle().stroke(look.ink, lineWidth: 1.8).frame(width: 7, height: 7)
    } else if st.power == nil && !p.empty {
      Circle().fill(look.line).frame(width: 7, height: 7)
    } else {
      Circle().fill(look.barOn).frame(width: 7, height: 7)
    }
  }
}

struct EmergencyFooter: View {
  let p: Payload
  let look: Look
  var body: some View {
    Text(p.s("em"))
      .font(.system(size: 12, weight: .semibold))
      .foregroundColor(look.colorful ? look.ink : red)
      .lineLimit(1)
  }
}

struct SvitloWidgetView: View {
  let entry: Entry
  @Environment(\.colorScheme) var scheme
  @Environment(\.widgetFamily) var family

  var now: Int { Int(entry.date.timeIntervalSince1970) }

  var body: some View {
    let p = entry.payload
    let st = p.map { status($0, iv: $0.iv, empty: $0.empty, em: $0.em, now: now) }
    let look = Look(p, scheme: scheme, power: st?.power)
    Group {
      if let p, let st {
        if p.places.count > 1 && family != .systemSmall {
          list(p, look)
        } else if family == .systemSmall {
          small(p, st, look)
        } else if family == .systemLarge {
          large(p, st, look)
        } else {
          medium(p, st, look)
        }
      } else {
        VStack(alignment: .leading, spacing: 6) {
          Text("Є СВІТЛО").font(.system(size: 11, weight: .semibold)).foregroundColor(look.muted)
          Text("—").font(display(24)).foregroundColor(look.ink)
          Text("Відкрийте застосунок і додайте адресу").font(.system(size: 13)).foregroundColor(look.muted)
          Spacer(minLength: 0)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .modifier(BackgroundModifier(color: look.bg))
  }

  func small(_ p: Payload, _ st: Status, _ look: Look) -> some View {
    let from = now - now % 3600
    return VStack(alignment: .leading, spacing: 4) {
      Header(p: p, look: look, st: st)
      Text(st.title).font(display(15)).foregroundColor(look.statusColor(st, em: p.em))
        .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 6)
      if let end = st.endTime, !p.em {
        Text(timeText(end)).font(display(30)).foregroundColor(look.ink).lineLimit(1).minimumScaleFactor(0.6)
        Text(prefix(p, st)).font(.system(size: 12)).foregroundColor(look.muted).lineLimit(1)
      } else if !st.sub.isEmpty {
        Text(st.sub).font(.system(size: 12.5)).foregroundColor(look.muted).lineLimit(3)
      }
      Spacer(minLength: 0)
      if p.em {
        EmergencyFooter(p: p, look: look)
      } else if !p.iv.isEmpty {
        Strip(iv: p.iv, from: from, span: 12 * 3600, slots: 24, now: now, look: look).frame(height: 12)
      }
    }
  }

  func prefix(_ p: Payload, _ st: Status) -> String {
    let tmpl = st.power == 0 ? p.s("next") : st.power == 1 ? p.s("back") : p.s("until")
    return tmpl.replacingOccurrences(of: "{0}", with: "").trimmingCharacters(in: .whitespaces)
  }

  func medium(_ p: Payload, _ st: Status, _ look: Look) -> some View {
    let from = now - now % 3600
    return VStack(alignment: .leading, spacing: 3) {
      Header(p: p, look: look, st: st)
      Text(st.title).font(display(22)).foregroundColor(look.statusColor(st, em: p.em))
        .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 6)
      if !st.sub.isEmpty {
        Text(st.sub).font(.system(size: 14)).foregroundColor(look.muted).lineLimit(1).minimumScaleFactor(0.7)
      }
      Spacer(minLength: 0)
      if p.em {
        EmergencyFooter(p: p, look: look)
      } else if !p.iv.isEmpty {
        Strip(iv: p.iv, from: from, span: 86400, slots: 48, now: now, look: look).frame(height: 14)
        HourLabels(from: from, span: 86400, first: p.s("now"), look: look).padding(.top, 3)
      }
    }
  }

  func large(_ p: Payload, _ st: Status, _ look: Look) -> some View {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = kyiv
    let today = Int(cal.startOfDay(for: entry.date).timeIntervalSince1970)
    let tomorrow = Int(cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: entry.date))!.timeIntervalSince1970)
    let next = outages(p.iv).filter { $0.end > now }.prefix(3)
    return VStack(alignment: .leading, spacing: 4) {
      Header(p: p, look: look, st: st)
      Text(st.title).font(display(26)).foregroundColor(look.statusColor(st, em: p.em))
        .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 8)
      if !st.sub.isEmpty {
        Text(st.sub).font(.system(size: 14.5)).foregroundColor(look.muted).lineLimit(1)
      }
      if p.em {
        Spacer(minLength: 0)
        EmergencyFooter(p: p, look: look)
      } else {
        ForEach([(p.s("today"), today), (p.s("tomorrow"), tomorrow)], id: \.1) { item in
          let name = item.0
          let start = item.1
          let known = p.iv.contains { $0.start < start + 86400 && $0.end > start }
          Text(name.uppercased()).font(.system(size: 10.5, weight: .semibold)).foregroundColor(look.muted).padding(.top, 10)
          Strip(iv: known ? p.iv : [], from: start, span: 86400, slots: 48, now: now, look: look, dimPast: true)
            .frame(height: 16)
          if known { HourLabels(from: start, span: 86400, first: nil, look: look).padding(.top, 2) }
        }
        if !next.isEmpty {
          Text(p.s("upcoming").uppercased()).font(.system(size: 10.5, weight: .semibold)).foregroundColor(look.muted).padding(.top, 10)
          ForEach(Array(next.enumerated()), id: \.offset) { _, o in
            HStack {
              RoundedRectangle(cornerRadius: 3).fill(o.power == 2 ? look.barMaybe : look.barOff).frame(width: 10, height: 10)
              Text("\(timeText(max(o.start, now - now % 60)))–\(timeText(o.end))")
                .font(.system(size: 14, weight: .medium)).foregroundColor(look.ink)
              Spacer()
              Text(o.start >= tomorrow ? p.s("tomorrow") : p.s("today")).font(.system(size: 13)).foregroundColor(look.muted)
            }
          }
        }
        Spacer(minLength: 0)
      }
    }
  }

  func outages(_ iv: [Iv]) -> [Iv] {
    var out: [Iv] = []
    for x in iv where x.power != 0 {
      if let last = out.last, last.end == x.start, last.power == x.power {
        out[out.count - 1] = Iv(start: last.start, end: x.end, power: x.power)
      } else {
        out.append(x)
      }
    }
    return out
  }

  /// Кілька місць: назва, великий стан, коли зміниться, смужка на 12 год.
  func list(_ p: Payload, _ look: Look) -> some View {
    let maxRows = family == .systemLarge ? 4 : 2
    let rows = Array(p.places.prefix(maxRows))
    let from = now - now % 3600
    return VStack(alignment: .leading, spacing: 10) {
      ForEach(rows) { pl in
        let st = status(p, iv: pl.iv, empty: pl.empty, em: pl.em, now: now)
        VStack(alignment: .leading, spacing: 2) {
          Text([pl.name, pl.street, pl.queue.isEmpty ? "" : p.s("queue", pl.queue)].filter { !$0.isEmpty }.joined(separator: " · "))
            .font(.system(size: 11.5, weight: .medium)).foregroundColor(look.muted).lineLimit(1)
          Text(st.title).font(display(16)).foregroundColor(look.statusColor(st, em: pl.em)).lineLimit(1).minimumScaleFactor(0.6)
          if !st.sub.isEmpty {
            Text(st.sub).font(.system(size: 12.5, weight: .medium)).foregroundColor(look.ink).lineLimit(1).minimumScaleFactor(0.7)
          }
          if pl.em {
            EmergencyFooter(p: p, look: look)
          } else if !pl.iv.isEmpty {
            Strip(iv: pl.iv, from: from, span: 12 * 3600, slots: 24, now: now, look: look).frame(height: 9).padding(.top, 3)
          }
        }
        .frame(maxHeight: .infinity, alignment: .top)
      }
      if p.places.count > maxRows {
        Text("+\(p.places.count - maxRows)").font(.system(size: 11, weight: .semibold)).foregroundColor(look.muted)
      }
    }
  }
}

struct BackgroundModifier: ViewModifier {
  let color: Color
  @ViewBuilder
  func body(content: Content) -> some View {
    if #available(iOS 17.0, *) {
      content.containerBackground(color, for: .widget)
    } else {
      content.padding().background(color)
    }
  }
}

@main
struct SvitloWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SvitloWidget", provider: Provider()) { entry in
      SvitloWidgetView(entry: entry)
    }
    .configurationDisplayName("Є Світло")
    .description("Чи є світло зараз і графік")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}
