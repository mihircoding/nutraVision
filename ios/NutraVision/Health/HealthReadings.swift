import Foundation
import HealthKit
import NutraCore
import Observation

/// Blood pressure, the pulse with it, and blood glucose: in from Apple Health, where cuffs and meters write them, and out
/// to it. Two choices of their own, each with its own permission sheet: connecting Apple Health doesn't turn them on.
/// `ReadingImport` decides what comes in.
@Observable
@MainActor
final class HealthReadings {
    static let shared = HealthReadings()

    private(set) var isImporting = false
    /// Readings that this import has added so far.
    private(set) var added = 0
    /// Counts what imports have changed in the account since the app was opened.
    @ObservationIgnored private(set) var changes = 0

    @ObservationIgnored private let store = HKHealthStore()
    /// Bumped when a choice changes so views re-read it.
    private var choiceTick = 0

    private static let importPrefix = "hk.readings.import."
    private static let savePrefix = "hk.readings.save."
    private static let droppedPrefix = "hk.readings.dropped."
    private static let anchorPrefixes = ["hk.anchor.bloodPressure.", "hk.anchor.glucose."]

    private static let mgDl = HKUnit.gramUnit(with: .milli).unitDivided(by: .literUnit(with: .deci))
    private static let bpm = HKUnit.count().unitDivided(by: .minute())
    private static let systolicType = HKQuantityType(.bloodPressureSystolic)
    private static let diastolicType = HKQuantityType(.bloodPressureDiastolic)
    private static let glucoseType = HKQuantityType(.bloodGlucose)
    private static let heartRateType = HKQuantityType(.heartRate)
    private static let pressureType = HKCorrelationType(.bloodPressure)
    private static let quantities = [systolicType, diastolicType, glucoseType, heartRateType]

    // MARK: The two choices, per account

    var importsReadings: Bool { isOn(Self.importPrefix) }
    var savesReadings: Bool { isOn(Self.savePrefix) }

    private func isOn(_ prefix: String) -> Bool {
        _ = choiceTick
        guard HealthSync.isAvailable, let userId = Backend.shared.userId else { return false }
        return UserDefaults.standard.bool(forKey: prefix + userId.uuidString)
    }

    private func set(_ prefix: String, _ on: Bool) {
        guard let userId = Backend.shared.userId else { return }
        UserDefaults.standard.set(on, forKey: prefix + userId.uuidString)
        choiceTick += 1
    }

    /// Turning it off keeps what was imported. HealthKit never says whether reading was allowed.
    func setImporting(_ on: Bool) async throws {
        if on {
            try await Backend.shared.checkHealthReadings()
            try await store.requestAuthorization(toShare: [], read: Set(Self.quantities.map { $0 as HKObjectType }))
        }
        set(Self.importPrefix, on)
    }

    func setSaving(_ on: Bool) async throws {
        if on {
            try await store.requestAuthorization(toShare: Set(Self.quantities.map { $0 as HKSampleType }), read: [])
            guard mayWrite(Self.glucoseType) || mayWritePressure else {
                throw BackendError.message("NutraVision isn't allowed to save readings. In the Health app, tap your picture, then Apps > NutraVision, and turn them on.")
            }
        }
        set(Self.savePrefix, on)
    }

    /// For when the account is deleted.
    func forget(userId: UUID) {
        for prefix in Self.anchorPrefixes + [Self.importPrefix, Self.savePrefix, Self.droppedPrefix] {
            UserDefaults.standard.removeObject(forKey: prefix + userId.uuidString)
        }
        choiceTick += 1
    }

    /// The person deleted an imported reading here. It may still be in Apple Health, and must not come back.
    func neverImport(_ healthId: String, userId: UUID) {
        let key = Self.droppedPrefix + userId.uuidString
        let ids = UserDefaults.standard.stringArray(forKey: key) ?? []
        UserDefaults.standard.set((ids + [healthId]).suffix(2_000), forKey: key)
    }

    // MARK: Import

    /// Brings in what was added to or deleted from Apple Health since the last time, page by page. The anchor moves on
    /// only after a page is stored, so closing the app halfway loses nothing.
    func importNew(userId: UUID) async throws {
        guard importsReadings, !isImporting, !DiarySync.shared.hasNoNetwork else { return }
        isImporting = true
        added = 0
        defer { isImporting = false }
        try await importPages(userId: userId, anchorKey: Self.anchorPrefixes[0] + userId.uuidString,
                              samples: { .correlation(type: Self.pressureType, predicate: $0) }, value: Self.pressure(of:)) { samples in
            let pulses = await self.pulses(of: samples)
            return samples.compactMap { sample in
                guard case .bloodPressure(let systolic, let diastolic)? = Self.pressure(of: sample) else { return nil }
                var row = Self.row(sample, .bloodPressure, userId: userId)
                row.systolic = systolic
                row.diastolic = diastolic
                row.pulse = pulses[sample.uuid]
                return row
            }
        }
        try await importPages(userId: userId, anchorKey: Self.anchorPrefixes[1] + userId.uuidString,
                              samples: { .quantitySample(type: Self.glucoseType, predicate: $0) }, value: Self.glucose(of:)) { samples in
            samples.compactMap { sample in
                guard case .glucose(let mgDl)? = Self.glucose(of: sample) else { return nil }
                var row = Self.row(sample, .glucose, userId: userId)
                row.glucoseMgDl = mgDl
                row.glucoseContext = Self.context(of: sample)
                return row
            }
        }
    }

    private func importPages<Sample: HKSample>(
        userId: UUID, anchorKey: String, samples: @MainActor (NSPredicate?) -> HKSamplePredicate<Sample>,
        value: @MainActor (Sample) -> HealthReading.Value?, rows: @MainActor ([Sample]) async -> [VitalLogRow]
    ) async throws {
        while true {
            try Task.checkCancellation()
            guard userId == Backend.shared.userId, importsReadings else { throw CancellationError() }
            let anchor = HealthSync.shared.loadAnchor(anchorKey)
            let oldest = Date().addingTimeInterval(-Double(ReadingImport.days) * 86_400)
            // Only for the first page, to start at the last year. Later the dates are checked below: with a date here,
            // Health may leave out deletions.
            let recent = anchor == nil ? HKQuery.predicateForSamples(withStart: oldest, end: nil) : nil
            let page = try await HKAnchoredObjectQueryDescriptor(predicates: [samples(recent)], anchor: anchor, limit: 4_000)
                .result(for: store)
            let deleted = page.deletedObjects.map(\.uuid.uuidString)
            if !page.addedSamples.isEmpty || !deleted.isEmpty {
                let gone = try await Backend.shared.importedVitals(userId: userId, healthkitUuids: deleted)
                let times = page.addedSamples.map(\.startDate) + gone.map(\.measuredAt)
                let limit = Date().addingTimeInterval(300)  // a meter with a wrong clock would be "the latest" for years
                for range in ReadingImport.ranges(around: times.filter { oldest <= $0 && $0 <= limit }) {
                    try await settle(range, userId: userId, gone: Set(deleted), samples: samples, value: value, rows: rows)
                }
                let goneIds = gone.compactMap(\.healthkitUuid)
                try await Backend.shared.deleteHealthVitals(userId: userId, healthkitUuids: goneIds)
                changes += goneIds.count
            }
            HealthSync.shared.saveAnchor(page.newAnchor, key: anchorKey)
            if page.addedSamples.isEmpty && deleted.isEmpty { return }
        }
    }

    /// Makes the account match Apple Health in these hours.
    private func settle<Sample: HKSample>(
        _ range: DateInterval, userId: UUID, gone: Set<String>, samples: @MainActor (NSPredicate?) -> HKSamplePredicate<Sample>,
        value: @MainActor (Sample) -> HealthReading.Value?, rows: @MainActor ([Sample]) async -> [VitalLogRow]
    ) async throws {
        let around = ReadingImport.surroundings(of: range)
        let period = HKQuery.predicateForSamples(withStart: around.start, end: around.end, options: .strictStartDate)
        let limit = Date().addingTimeInterval(300)
        // Samples this app wrote must not come back as copies.
        let found = try await HKSampleQueryDescriptor(predicates: [samples(period)], sortDescriptors: []).result(for: store)
            .filter { !HealthSync.shared.isOwn($0) && $0.startDate <= limit }
        let health = found.compactMap { sample in
            value(sample).map {
                HealthReading(id: sample.uuid.uuidString, source: sample.sourceRevision.source.bundleIdentifier,
                              at: sample.startDate, value: $0)
            }
        }
        let stored = try await Backend.shared.savedVitals(userId: userId, from: around.start, to: around.end)
            .filter { row in !(row.healthkitUuid.map(gone.contains) ?? false) }
            .compactMap { row in row.reading.map { StoredReading(healthId: row.healthkitUuid, at: row.measuredAt, value: $0) } }
        let dropped = Set(UserDefaults.standard.stringArray(forKey: Self.droppedPrefix + userId.uuidString) ?? [])
        // Off the main thread: a sensor has thousands.
        let plan = await Task.detached { ReadingImport.plan(health: health, stored: stored, dropped: dropped, in: range) }.value
        let ids = Set(plan.add.map(\.id))
        // First in, then out: stopped in between, a copy is left for the next import rather than a gap.
        try await Backend.shared.upsertVitals(await rows(found.filter { ids.contains($0.uuid.uuidString) }))
        try await Backend.shared.deleteHealthVitals(userId: userId, healthkitUuids: plan.remove)
        added += ids.count
        changes += ids.count + plan.remove.count
    }

    private static func pressure(of sample: HKCorrelation) -> HealthReading.Value? {
        func mmHg(_ type: HKQuantityType) -> Double? {
            (sample.objects(for: type).first as? HKQuantitySample)?.quantity.doubleValue(for: .millimeterOfMercury())
        }
        guard let top = mmHg(systolicType), let bottom = mmHg(diastolicType) else { return nil }
        return ReadingImport.bloodPressure(systolic: top, diastolic: bottom)
    }

    /// Whatever unit the meter used, Health gives it in mg/dL.
    private static func glucose(of sample: HKQuantitySample) -> HealthReading.Value? {
        ReadingImport.glucose(mgDl: sample.quantity.doubleValue(for: mgDl))
    }

    private static func context(of sample: HKSample) -> GlucoseContext? {
        switch (sample.metadata?[HKMetadataKeyBloodGlucoseMealTime] as? NSNumber)?.intValue {
        case HKBloodGlucoseMealTime.preprandial.rawValue: return .beforeMeal
        case HKBloodGlucoseMealTime.postprandial.rawValue: return .afterMeal
        default: return nil
        }
    }

    private static func row(_ sample: HKSample, _ kind: VitalKind, userId: UUID) -> VitalLogRow {
        var row = VitalLogRow(userId: userId, measuredAt: sample.startDate, kind: kind)
        row.source = .healthkit
        row.healthkitUuid = sample.uuid.uuidString
        let typed = sample.metadata?[HKMetadataKeyWasUserEntered] as? Bool ?? false
        row.sourceName = String(sample.sourceRevision.source.name.prefix(80)) + (typed ? ", typed in" : "")
        return row
    }

    /// Cuffs write the pulse as a heart rate of its own, at about the same moment. A missing one is no reason to stop.
    private func pulses(of samples: [HKCorrelation]) async -> [UUID: Int] {
        var out: [UUID: Int] = [:]
        // A few at a time and only around each reading: a watch has a heart rate for every few minutes of the year.
        for start in stride(from: 0, to: samples.count, by: 40) {
            let some = samples[start..<min(start + 40, samples.count)]
            let times = some.map {
                HKQuery.predicateForSamples(withStart: $0.startDate.addingTimeInterval(-60), end: $0.startDate.addingTimeInterval(60))
            }
            let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                NSCompoundPredicate(orPredicateWithSubpredicates: times),
                HKQuery.predicateForObjects(from: Set(some.map(\.sourceRevision.source))),
            ])
            let beats = (try? await HKSampleQueryDescriptor(predicates: [.quantitySample(type: Self.heartRateType, predicate: predicate)],
                                                            sortDescriptors: []).result(for: store)) ?? []
            for sample in some {
                func distance(_ beat: HKQuantitySample) -> TimeInterval { abs(beat.startDate.timeIntervalSince(sample.startDate)) }
                let nearest = beats.filter { $0.sourceRevision.source == sample.sourceRevision.source && distance($0) <= 60 }
                    .min { distance($0) < distance($1) }
                out[sample.uuid] = nearest.flatMap { ReadingImport.pulse($0.quantity.doubleValue(for: Self.bpm)) }
            }
        }
        return out
    }

    // MARK: Export (best-effort)

    private func mayWrite(_ type: HKQuantityType) -> Bool { store.authorizationStatus(for: type) == .sharingAuthorized }
    /// Health refuses a blood pressure with only one of its numbers.
    private var mayWritePressure: Bool { mayWrite(Self.systolicType) && mayWrite(Self.diastolicType) }

    /// Saves a reading that was typed here, if the person turned that on.
    func save(_ vital: VitalLogRow) async {
        guard savesReadings, vital.healthkitUuid == nil else { return }
        let at = vital.measuredAt
        var metadata: [String: Any] = [HKMetadataKeyExternalUUID: vital.id.uuidString, HKMetadataKeyWasUserEntered: true]
        func sample(_ type: HKQuantityType, _ unit: HKUnit, _ value: Double) -> HKQuantitySample {
            HKQuantitySample(type: type, quantity: HKQuantity(unit: unit, doubleValue: value), start: at, end: at, metadata: metadata)
        }
        var objects: [HKObject] = []
        if let top = vital.systolic, let bottom = vital.diastolic, mayWritePressure {
            let both: Set<HKSample> = [sample(Self.systolicType, .millimeterOfMercury(), Double(top)),
                                       sample(Self.diastolicType, .millimeterOfMercury(), Double(bottom))]
            objects.append(HKCorrelation(type: Self.pressureType, start: at, end: at, objects: both, metadata: metadata))
            if let pulse = vital.pulse, mayWrite(Self.heartRateType) { objects.append(sample(Self.heartRateType, Self.bpm, Double(pulse))) }
        } else if let mgDl = vital.glucoseMgDl, mayWrite(Self.glucoseType) {
            switch vital.glucoseContext {
            case .fasting?, .beforeMeal?:
                metadata[HKMetadataKeyBloodGlucoseMealTime] = HKBloodGlucoseMealTime.preprandial.rawValue
            case .afterMeal?: metadata[HKMetadataKeyBloodGlucoseMealTime] = HKBloodGlucoseMealTime.postprandial.rawValue
            case .bedtime?, .other?, nil: break
            }
            objects.append(sample(Self.glucoseType, Self.mgDl, mgDl))
        }
        guard !objects.isEmpty else { return }
        do { try await store.save(objects) } catch { debugLog("save", error) }
    }

    /// Takes back what `save` wrote, also after saving was turned off.
    func remove(_ vitalId: UUID) async {
        guard HealthSync.isAvailable, Self.quantities.contains(where: mayWrite) else { return }
        let predicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [vitalId.uuidString])
        let types: [HKObjectType] = [Self.pressureType] + Self.quantities.filter(mayWrite).map { $0 as HKObjectType }
        for type in types {
            do { _ = try await store.deleteObjects(of: type, predicate: predicate) } catch { debugLog("remove", error) }
        }
    }

    private func debugLog(_ what: String, _ error: Error) {
        #if DEBUG
        print("HealthReadings \(what) skipped: \(error)")
        #endif
    }
}

extension VitalLogRow {
    var reading: HealthReading.Value? {
        if let systolic, let diastolic { return .bloodPressure(systolic: systolic, diastolic: diastolic) }
        return glucoseMgDl.map { .glucose(mgDl: $0) }
    }
}
