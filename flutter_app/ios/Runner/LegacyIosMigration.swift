import CoreFoundation
import Foundation
import SwiftData

// Keep the entity name, field types, and constraints identical to the shipped model.
@available(iOS 17.0, *)
@Model
private final class StoredArticle {
    @Attribute(.unique) var id: UUID
    var title: String
    var articleType: String
    var questions: [String]
    var answersData: Data
    var tags: [String]
    var updatedAt: Date
    var status: String
    var deletedAt: Date?

    init(id: UUID, title: String, articleType: String, questions: [String],
         answersData: Data, tags: [String], updatedAt: Date, status: String, deletedAt: Date?) {
        self.id = id
        self.title = title
        self.articleType = articleType
        self.questions = questions
        self.answersData = answersData
        self.tags = tags
        self.updatedAt = updatedAt
        self.status = status
        self.deletedAt = deletedAt
    }
}

enum LegacyIosMigration {
    static let bundleId = "com.syaro8460.kijisekkei"
    private static let articleKey = "articleDrafts"
    private static let templateKey = "customArticleTemplates"
    private static let flagKey = "swiftDataArticleMigrationCompleted_v1"
    private static let legacyKeys = [articleKey, templateKey, flagKey]

    enum ReadError: String, Error {
        case protectedDataUnavailable = "protected_data_unavailable"
        case unsupportedSystem = "legacy_unsupported_system"
        case invalidArticles = "legacy_articles_invalid"
        case invalidTemplates = "legacy_templates_invalid"
        case invalidFlag = "legacy_flag_invalid"
        case defaultsReadFailed = "legacy_defaults_read_failed"
        case invalidStore = "legacy_store_invalid"
        case storeReadFailed = "legacy_store_read_failed"
        case orphanedSidecars = "legacy_store_sidecars_only"
        case inconsistentFlag = "legacy_flag_inconsistent"
        case ambiguousSource = "legacy_source_ambiguous"
    }

    enum Source<Value> {
        case missing
        case valid(Value)
        case failed(ReadError)

        func value() throws -> Value? {
            switch self {
            case .missing: return nil
            case .valid(let value): return value
            case .failed(let error): throw error
            }
        }
    }

    @MainActor
    static func read(protectedDataAvailable: Bool) throws -> [String: Any] {
        guard protectedDataAvailable else { throw ReadError.protectedDataUnavailable }
        guard #available(iOS 17.0, *) else { throw ReadError.unsupportedSystem }

        return try evaluate(stored: readSwiftData(), persisted: readPersistedPreferences())
    }

    private static func readPersistedPreferences() throws -> [String: Any] {
        // The application domain excludes registered defaults and other domains.
        let domain = UserDefaults.standard.persistentDomain(forName: bundleId)
        return try readPreferences(domain, file: persistedPreferencesFile)
    }

    private static func persistedPreferencesFile() -> Source<[String: Any]> {
        let url = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Preferences", isDirectory: true)
            .appendingPathComponent("\(bundleId).plist")
        return preferencesFile(url)
    }

    static func readPreferences(
        _ persisted: [String: Any]?, file: () -> Source<[String: Any]>
    ) throws -> [String: Any] {
        let domain = persisted ?? [:]
        guard uncertainPreferenceKeys(domain, file: file).isEmpty else {
            throw ReadError.defaultsReadFailed
        }
        return domain
    }

    private static func uncertainPreferenceKeys(
        _ domain: [String: Any], file: () -> Source<[String: Any]>
    ) -> Set<String> {
        let absent = Set(legacyKeys.filter { domain[$0] == nil })
        guard !absent.isEmpty else { return [] }

        // The domain API has no error channel. The plist can contradict a
        // missing key, but its contents are never used as migration input.
        switch file() {
        case .missing: return []
        case .valid(let onDisk): return absent.filter { onDisk[$0] != nil }
        case .failed: return absent
        }
    }

    private static func preferencesFile(_ url: URL) -> Source<[String: Any]> {
        switch fileState(url) {
        case .missing: return .missing
        case .failed: return .failed(.defaultsReadFailed)
        case .valid:
            guard let bytes = try? Data(contentsOf: url),
                  let plist = try? PropertyListSerialization.propertyList(from: bytes, options: [], format: nil),
                  let domain = plist as? [String: Any] else {
                return .failed(.defaultsReadFailed)
            }
            return .valid(domain)
        }
    }

    static func evaluate(
        stored: Source<[LegacyArticle]>, persisted: [String: Any]
    ) throws -> [String: Any] {
        let flag = completionFlag(persisted[flagKey])
        let legacy = decodeDefaults(
            [LegacyArticle].self, persisted[articleKey], failure: .invalidArticles
        )
        let templates = decodeDefaults(
            [LegacyTemplate].self, persisted[templateKey], failure: .invalidTemplates
        )
        return try selectSnapshot(stored: stored, legacy: legacy, templates: templates, flag: flag)
    }

    private static func completionFlag(_ value: Any?) -> Source<Bool> {
        guard let value else { return .missing }
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
            return .failed(.invalidFlag)
        }
        return .valid(number.boolValue)
    }

    private static func decodeDefaults<T: Decodable>(
        _ type: T.Type, _ value: Any?, failure: ReadError
    ) -> Source<T> {
        guard let value else { return .missing }
        guard let data = value as? Data,
              let decoded = try? JSONDecoder().decode(type, from: data) else {
            return .failed(failure)
        }
        return .valid(decoded)
    }

    @available(iOS 17.0, *)
    @MainActor
    private static func readSwiftData() -> Source<[LegacyArticle]> {
        fetchSwiftData { rows in
            do {
                return try rows.map { try LegacyArticle(row: $0) }
            } catch {
                throw ReadError.invalidStore
            }
        }
    }

    @available(iOS 17.0, *)
    @MainActor
    private static func fetchSwiftData<Value>(
        _ transform: ([StoredArticle]) throws -> Value
    ) -> Source<Value> {
        let schema = Schema([StoredArticle.self])
        let url = ModelConfiguration(schema: schema).url
        let primary = fileState(url)
        let sidecars = ["-wal", "-shm", "-journal"].map {
            fileState(URL(fileURLWithPath: url.path + $0))
        }
        return readStore(primary: primary, sidecars: sidecars) {
            let readOnly = ModelConfiguration(
                schema: schema, url: url, allowsSave: false, cloudKitDatabase: .none
            )
            let container = try ModelContainer(for: schema, configurations: [readOnly])
            let context = ModelContext(container)
            context.autosaveEnabled = false
            return try transform(context.fetch(FetchDescriptor<StoredArticle>()))
        }
    }

    static func readStore<Value>(
        primary: Source<Void>, sidecars: [Source<Void>], read: () throws -> Value
    ) -> Source<Value> {
        do {
            let exists = try primary.value() != nil
            let existingSidecars = try sidecars.compactMap { try $0.value() }
            guard exists else {
                return existingSidecars.isEmpty ? .missing : .failed(.orphanedSidecars)
            }
            return .valid(try read())
        } catch let error as ReadError {
            return .failed(error)
        } catch {
            return .failed(.storeReadFailed)
        }
    }

    private static func fileState(_ url: URL) -> Source<Void> {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                return .failed(.invalidStore)
            }
            return .valid(())
        } catch let error as NSError
            where error.domain == NSCocoaErrorDomain &&
                (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError) {
            return .missing
        } catch {
            return .failed(.storeReadFailed)
        }
    }

    @MainActor
    static func readRescueCandidates(protectedDataAvailable: Bool) -> [String: Any] {
        guard protectedDataAvailable, #available(iOS 17.0, *) else {
            return rescueReply(
                swiftData: RescueRead(.unavailable),
                preferences: [:],
                uncertainKeys: Set(legacyKeys)
            )
        }

        let stored = fetchSwiftData { rows in
            rescueRows(rows, identify: { $0.id }) { row, _ in
                let article = try LegacyArticle(row: row)
                // These fields are present in the SwiftData schema. A nil
                // deletedAt has no separate presence marker in that schema.
                let original: [String: Any] = [
                    "title": row.title,
                    "articleType": row.articleType,
                    "questions": row.questions,
                    "answers": article.answers ?? [:],
                    "tags": row.tags,
                    "status": row.status,
                ]
                return try rescueArticle(article, original: original)
            }
        }
        let swiftData: RescueRead
        switch stored {
        case .missing: swiftData = RescueRead(.missing)
        case .valid(let value): swiftData = value
        // A failed fetch or inaccessible store does not prove corruption.
        case .failed: swiftData = RescueRead(.unavailable)
        }

        let domain = UserDefaults.standard.persistentDomain(forName: bundleId) ?? [:]
        let uncertain = uncertainPreferenceKeys(domain, file: persistedPreferencesFile)
        return rescueReply(swiftData: swiftData, preferences: domain, uncertainKeys: uncertain)
    }

    enum RescueReadStatus: String {
        case available, missing, corrupt, unavailable
    }

    struct RescueRead {
        let status: RescueReadStatus
        let candidates: [[String: Any]]

        init(_ status: RescueReadStatus, candidates: [[String: Any]] = []) {
            self.status = status
            self.candidates = candidates
        }

        var payload: [String: Any] {
            ["status": status.rawValue, "candidates": candidates]
        }
    }

    static func rescueReply(
        swiftData: RescueRead, preferences: [String: Any], uncertainKeys: Set<String> = []
    ) -> [String: Any] {
        let articles = rescueDefaults(
            LegacyArticle.self, preferences[articleKey], uncertain: uncertainKeys.contains(articleKey)
        ) { original, article, _ in
            return try rescueArticle(article, original: original)
        }
        let templates = rescueDefaults(
            LegacyTemplate.self, preferences[templateKey], uncertain: uncertainKeys.contains(templateKey)
        ) { original, template, index in
            guard template.isCustom else { throw ReadError.invalidTemplates }
            var comparison = template.bridgeValue
            comparison.removeValue(forKey: "id")
            return [
                "originalId": (original["id"] as? String) ?? template.id.uuidString,
                "comparison": comparison,
                "registration": template.bridgeValue,
                "position": index,
            ]
        }
        let flag: [String: Any]
        switch completionFlag(preferences[flagKey]) {
        case .valid(let value): flag = ["status": "available", "completed": value]
        case .missing:
            flag = ["status": uncertainKeys.contains(flagKey) ? "unavailable" : "missing"]
        case .failed: flag = ["status": "corrupt"]
        }
        return [
            "applicable": true,
            "version": 1,
            "swiftDataArticles": swiftData.payload,
            "userDefaultsArticles": articles.payload,
            "userDefaultsTemplates": templates.payload,
            "legacyCompletionFlag": flag,
        ]
    }

    private static func rescueDefaults<Value: Decodable>(
        _: Value.Type, _ value: Any?, uncertain: Bool,
        convert: ([String: Any], Value, Int) throws -> [String: Any]
    ) -> RescueRead {
        guard !uncertain else { return RescueRead(.unavailable) }
        guard let value else { return RescueRead(.missing) }
        guard let bytes = value as? Data,
              let rows = (try? JSONSerialization.jsonObject(with: bytes)) as? [Any],
              let decoded = try? JSONDecoder().decode(RescueDecodedRows<Value>.self, from: bytes),
              decoded.rows.count == rows.count else {
            return RescueRead(.corrupt)
        }
        return rescueRows(rows, identify: { value in
            guard let row = value as? [String: Any], let id = row["id"] as? String else { return nil }
            return UUID(uuidString: id)
        }) { value, index in
            guard let row = value as? [String: Any], let model = decoded.rows[index] else {
                throw ReadError.invalidArticles
            }
            return try convert(row, model, index)
        }
    }

    private static func rescueRows<Row>(
        _ rows: [Row], identify: (Row) -> UUID?,
        convert: (Row, Int) throws -> [String: Any]
    ) -> RescueRead {
        var seen = Set<UUID>()
        var duplicates = Set<UUID>()
        for row in rows {
            if let id = identify(row), !seen.insert(id).inserted { duplicates.insert(id) }
        }
        var candidates: [[String: Any]] = []
        var corrupt = false
        for (index, row) in rows.enumerated() {
            guard let id = identify(row), !duplicates.contains(id),
                  let candidate = try? convert(row, index) else {
                corrupt = true
                continue
            }
            candidates.append(candidate)
        }
        return RescueRead(corrupt ? .corrupt : .available, candidates: candidates)
    }

    private static func rescueArticle(
        _ article: LegacyArticle, original: [String: Any]
    ) throws -> [String: Any] {
        try article.validate()
        let textFields = ["title", "articleType", "questions", "answers", "tags", "status"]
        var comparison = original.filter { textFields.contains($0.key) }
        comparison["updatedAtBits"] = dateBits(article.updatedAt)
        if let deletedAt = article.deletedAt {
            comparison["deletedAtBits"] = dateBits(deletedAt)
        } else if original["deletedAt"] is NSNull {
            comparison["deletedAtBits"] = NSNull()
        }
        return [
            "originalId": (original["id"] as? String) ?? article.id.uuidString,
            "comparison": comparison,
            "registration": try article.bridgeValue(),
        ]
    }

    private static func dateBits(_ value: Date) -> String {
        String(format: "%016llx", value.timeIntervalSinceReferenceDate.bitPattern)
    }

    private static func selectSnapshot(
        stored: Source<[LegacyArticle]>, legacy: Source<[LegacyArticle]>,
        templates: Source<[LegacyTemplate]>, flag: Source<Bool>
    ) throws -> [String: Any] {
        let completed = try flag.value() == true
        let storedRows = try validate(stored.value(), failure: .invalidStore)
        let legacyRows = try validate(legacy.value(), failure: .invalidArticles)
        let customTemplates = try templates.value() ?? []
        guard Set(customTemplates.map(\.id)).count == customTemplates.count,
              customTemplates.allSatisfy(\.isCustom) else {
            throw ReadError.invalidTemplates
        }
        if completed && (storedRows == nil || legacyRows == nil) {
            throw ReadError.inconsistentFlag
        }
        if let storedRows, let legacyRows {
            let storedById = Dictionary(uniqueKeysWithValues: storedRows.map { ($0.id, $0) })
            let legacyById = Dictionary(uniqueKeysWithValues: legacyRows.map { ($0.id, $0) })
            guard storedById == legacyById else { throw ReadError.ambiguousSource }
        }

        let drafts = try (storedRows ?? legacyRows ?? []).map { try $0.bridgeValue() }
        return [
            "applicable": true,
            "version": 1,
            "outcome": drafts.isEmpty && customTemplates.isEmpty ? "empty" : "ready",
            "drafts": drafts,
            "templates": customTemplates.map(\.bridgeValue),
        ]
    }

    private static func validate(
        _ articles: [LegacyArticle]?, failure: ReadError
    ) throws -> [LegacyArticle]? {
        guard let articles else { return nil }
        guard Set(articles.map(\.id)).count == articles.count else { throw failure }
        do {
            for article in articles {
                try article.validate()
            }
        } catch {
            throw failure
        }
        return articles
    }
}


// Consume each array slot independently. Date uses the original JSON number,
// before JSON re-encoding or bridge microsecond rounding.
private struct RescueDecodedRows<Value: Decodable>: Decodable {
    let rows: [Value?]

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var rows: [Value?] = []
        while !container.isAtEnd {
            let element = try container.superDecoder()
            rows.append(try? Value(from: element))
        }
        self.rows = rows
    }
}

struct LegacyArticle: Decodable, Equatable {
    let id: UUID
    let title: String
    let articleType: String
    let questions: [String]?
    let answers: [String: String]?
    let tags: [String]?
    let updatedAt: Date
    let status: String?
    let deletedAt: Date?

    @available(iOS 17.0, *)
    init(row: StoredArticle) throws {
        id = row.id
        title = row.title
        articleType = row.articleType
        questions = row.questions
        answers = try JSONDecoder().decode([String: String].self, from: row.answersData)
        tags = row.tags
        updatedAt = row.updatedAt
        status = row.status
        deletedAt = row.deletedAt
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id &&
            Data(lhs.title.utf8) == Data(rhs.title.utf8) &&
            Data(lhs.articleType.utf8) == Data(rhs.articleType.utf8) &&
            lhs.questions?.map { Data($0.utf8) } == rhs.questions?.map { Data($0.utf8) } &&
            lhs.tags?.map { Data($0.utf8) } == rhs.tags?.map { Data($0.utf8) } &&
            byteAnswers(lhs.answers) == byteAnswers(rhs.answers) &&
            lhs.updatedAt == rhs.updatedAt &&
            lhs.status == rhs.status &&
            lhs.deletedAt == rhs.deletedAt
    }

    private static func byteAnswers(_ answers: [String: String]?) -> [Data: Data]? {
        answers.map { Dictionary(uniqueKeysWithValues: $0.map { (Data($0.key.utf8), Data($0.value.utf8)) }) }
    }

    func validate() throws {
        let state = status ?? "active"
        guard state == "active" || state == "trashed" else {
            throw LegacyIosMigration.ReadError.invalidArticles
        }
        _ = try micros(updatedAt)
        if let deletedAt { _ = try micros(deletedAt) }
    }

    func bridgeValue() throws -> [String: Any] {
        var value: [String: Any] = [
            "id": id.uuidString,
            "title": title,
            "articleType": articleType,
            "answers": answers ?? [:],
            "tags": tags ?? [],
            "status": status ?? "active",
            "updatedAtMicros": try micros(updatedAt),
        ]
        if let questions { value["questions"] = questions }
        if let deletedAt { value["deletedAtMicros"] = try micros(deletedAt) }
        return value
    }

    private func micros(_ date: Date) throws -> Int64 {
        guard let value = Int64(exactly: (date.timeIntervalSince1970 * 1_000_000).rounded()),
              (-62_167_219_200_000_000...253_402_300_799_999_999).contains(value) else {
            throw LegacyIosMigration.ReadError.invalidArticles
        }
        return value
    }
}

private struct LegacyTemplate: Decodable {
    let id: UUID
    let name: String
    let questions: [String]
    let iconName: String
    let isBuiltIn: Bool

    var isCustom: Bool {
        let reserved = (1...4).contains { id.uuidString == "00000000-0000-0000-0000-00000000000\($0)" }
        return !isBuiltIn && !reserved
    }

    var bridgeValue: [String: Any] {
        [
            "id": id.uuidString,
            "name": name,
            "questions": questions,
            "iconName": iconName,
            "isBuiltIn": isBuiltIn,
        ]
    }
}
