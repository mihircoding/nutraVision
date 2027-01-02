import Foundation

/// A blood pressure or glucose reading that a cuff, meter or sensor wrote to Apple Health.
public struct HealthReading: Equatable, Sendable {
  public enum Value: Equatable, Sendable {
    case bloodPressure(systolic: Int, diastolic: Int)
    case glucose(mgDl: Double)

    /// Two copies of one reading. Apps round glucose differently, and may convert it to mmol/L and back.
    func matches(_ other: Value) -> Bool {
      switch (self, other) {
      case (.bloodPressure(let s, let d), .bloodPressure(let s2, let d2)): return s == s2 && d == d2
      case (.glucose(let a), .glucose(let b)): return abs(a - b) <= 1
      default: return false
      }
    }
  }

  /// Apple Health's id for it.
  public let id: String
  /// The app or device that wrote it.
  public let source: String
  public let at: Date
  public let value: Value

  public init(id: String, source: String, at: Date, value: Value) {
    self.id = id
    self.source = source
    self.at = at
    self.value = value
  }
}

/// A reading that is in the person's account already.
public struct StoredReading: Equatable, Sendable {
  /// Nil when it was typed in the app.
  public let healthId: String?
  public let at: Date
  public let value: HealthReading.Value

  public init(healthId: String?, at: Date, value: HealthReading.Value) {
    self.healthId = healthId
    self.at = at
    self.value = value
  }
}

/// Which readings in Apple Health belong in the account. Worked out from everything Health has in whole hours, never only
/// from what is new, so that the answer is the same however often and in whatever pieces it is imported.
public enum ReadingImport {
  public struct Plan: Equatable, Sendable {
    public var add: [HealthReading] = []
    /// Apple Health's ids of imported readings to take out of the account again.
    public var remove: [String] = []
    public init() {}
  }

  /// How far back an import goes.
  public static let days = 365
  /// More glucose readings than this in an hour come from a sensor. Three leaves room to treat a low and check again.
  static let perHour = 3
  /// A meter's app and a second app, or the same app twice, write one reading this close together.
  static let copyWindow: TimeInterval = 60
  /// Someone who types what the cuff shows does it about then.
  static let typedWindow: TimeInterval = 15 * 60
  private static let hour: TimeInterval = 3600

  // MARK: Values

  /// Nil for numbers that the server refuses, or that no one can have: one of them would block the whole import.
  public static func bloodPressure(systolic: Double, diastolic: Double) -> HealthReading.Value? {
    guard (50...300).contains(systolic), (30...200).contains(diastolic) else { return nil }
    let s = Int(systolic.rounded()), d = Int(diastolic.rounded())
    return s > d ? .bloodPressure(systolic: s, diastolic: d) : nil
  }

  public static func pulse(_ bpm: Double) -> Int? { (20...250).contains(bpm) ? Int(bpm.rounded()) : nil }

  /// Apple Health converts mmol/L with 18.0156, the app with 18. Without this, 10.0 mmol/L would come in as 180.2 mg/dL and
  /// count as high, while the same number typed in the app doesn't.
  public static func glucose(mgDl: Double) -> HealthReading.Value? {
    var value = mgDl
    let tenths = mgDl / 18.0156 * 10
    if abs(mgDl - mgDl.rounded()) > 0.01, abs(tenths - tenths.rounded()) < 0.01 {
      value = tenths.rounded() / 10 * GlucoseCategory.mgPerMmol
    }
    value = (value * 10).rounded() / 10
    return (10...1000).contains(value) ? .glucose(mgDl: value) : nil
  }

  // MARK: Which hours

  /// The whole hours around these times, with nearby ones taken together: each range is a request.
  public static func ranges(around times: [Date]) -> [DateInterval] {
    var out: [DateInterval] = []
    for time in times.sorted() {
      let start = Date(timeIntervalSince1970: (time.timeIntervalSince1970 / hour).rounded(.down) * hour)
      if let last = out.last, start.timeIntervalSince(last.end) <= 14 * 86_400 {
        out[out.count - 1] = DateInterval(start: last.start, end: max(last.end, start.addingTimeInterval(hour)))
      } else {
        out.append(DateInterval(start: start, duration: hour))
      }
    }
    return out
  }

  /// What to ask Apple Health and the server for, to decide about `range`: copies can lie on either side of its edge.
  public static func surroundings(of range: DateInterval) -> DateInterval {
    DateInterval(start: range.start.addingTimeInterval(-hour), end: range.end.addingTimeInterval(hour))
  }

  // MARK: The plan

  /// - Parameters:
  ///   - health: Everything Apple Health has in `surroundings(of: range)`, without what this app wrote.
  ///   - stored: What the account has there.
  ///   - dropped: Ids of imported readings that the person deleted in the app: neither they nor their copies come back.
  public static func plan(health: [HealthReading], stored: [StoredReading], dropped: Set<String> = [],
                          in range: DateInterval) -> Plan {
    let storedIds = Set(stored.compactMap(\.healthId))
    let typed = stored.filter { $0.healthId == nil }
    let kept = keep(health, preferring: storedIds, dropped: dropped)
    let keptIds = Set(kept.map(\.id))
    let healthIds = Set(health.map(\.id))

    var plan = Plan()
    plan.add = kept.filter { reading in
      inside(reading.at, range) && !storedIds.contains(reading.id)
        && !typed.contains { abs($0.at.timeIntervalSince(reading.at)) <= typedWindow && $0.value.matches(reading.value) }
    }
    let present = kept.filter { storedIds.contains($0.id) } + plan.add
    plan.remove = stored.compactMap { row -> String? in
      guard let id = row.healthId, inside(row.at, range), !keptIds.contains(id), !dropped.contains(id) else { return nil }
      // Unknown to this iPhone's Health, it may be from the person's other iPhone: then only a copy may go.
      let hasCopy = present.contains { isCopy($0, at: row.at, row.value) }
      return healthIds.contains(id) || hasCopy ? id : nil
    }
    return plan
  }

  private static func inside(_ date: Date, _ range: DateInterval) -> Bool { range.start <= date && date < range.end }

  private static func isCopy(_ reading: HealthReading, at: Date, _ value: HealthReading.Value) -> Bool {
    abs(reading.at.timeIntervalSince(at)) < copyWindow && reading.value.matches(value)
  }

  /// One of each reading, and of a sensor's only some.
  static func keep(_ readings: [HealthReading], preferring stored: Set<String> = [], dropped: Set<String> = []) -> [HealthReading] {
    var groups: [[HealthReading]] = []
    for reading in readings.sorted(by: { ($0.at, $0.id) < ($1.at, $1.id) }) {
      // Groups are in order of time, so only the last few can match.
      let copyOf = groups.indices.suffix(20).last { isCopy(groups[$0][0], at: reading.at, reading.value) }
      if let copyOf { groups[copyOf].append(reading) } else { groups.append([reading]) }
    }
    let unique = groups.map { copies in
      copies.first { dropped.contains($0.id) } ?? copies.first { stored.contains($0.id) } ?? copies[0]
    }
    return thinned(unique).filter { !dropped.contains($0.id) }
  }

  /// A sensor writes up to 1,440 readings a day. Each hour keeps its last reading, and also its lowest when that was low
  /// and its highest when that was very high: those are the ones to act on, and to see at a visit.
  private static func thinned(_ readings: [HealthReading]) -> [HealthReading] {
    struct Slot: Hashable {
      let source: String
      let hour: Int
    }
    var slots: [Slot: [(id: String, mgDl: Double)]] = [:]  // oldest first
    for reading in readings {
      guard case .glucose(let mgDl) = reading.value else { continue }
      slots[Slot(source: reading.source, hour: Int((reading.at.timeIntervalSince1970 / hour).rounded(.down))), default: []]
        .append((reading.id, mgDl))
    }
    var left = Set<String>()
    for group in slots.values where group.count > perHour {
      var stays: Set<String> = [group[group.count - 1].id]
      if let low = group.min(by: { $0.mgDl < $1.mgDl }), GlucoseCategory.classify(mgDl: low.mgDl, context: .other) <= .low {
        stays.insert(low.id)
      }
      if let high = group.max(by: { $0.mgDl < $1.mgDl }), GlucoseCategory.classify(mgDl: high.mgDl, context: .other) == .veryHigh {
        stays.insert(high.id)
      }
      left.formUnion(group.map(\.id).filter { !stays.contains($0) })
    }
    return readings.filter { !left.contains($0.id) }
  }
}

/// An imported reading arrives without the form that says what to do about a dangerous one. It gets that advice only while
/// it is still about now: an old one isn't an emergency.
public enum ReadingFreshness {
  /// Glucose changes within the hour; a blood pressure that high calls for another measurement all day.
  static let glucose: TimeInterval = 3 * 3600
  static let bloodPressure: TimeInterval = 12 * 3600

  /// Whether to show the advice for an imported reading, given that it is the newest of its kind.
  public static func needsAdvice(_ value: HealthReading.Value, context: GlucoseContext?, at: Date, pregnant: Bool, now: Date) -> Bool {
    let age = now.timeIntervalSince(at)
    guard age > -300 else { return false }  // a meter with a wrong clock
    switch value {
    case .bloodPressure(let systolic, let diastolic):
      let category = BloodPressureCategory.classify(systolic: systolic, diastolic: diastolic, pregnant: pregnant)
      return age <= bloodPressure && (category == .crisis || pregnant && category == .stage2)
    case .glucose(let mgDl):
      let category = GlucoseCategory.classify(mgDl: mgDl, context: context ?? .other, pregnant: pregnant)
      return age <= glucose && (category <= .low || category == .veryHigh)
    }
  }
}
