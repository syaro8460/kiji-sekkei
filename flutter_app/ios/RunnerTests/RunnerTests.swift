import Foundation
import XCTest
@testable import Runner

final class RunnerTests: XCTestCase {
    private typealias Migration = LegacyIosMigration
    private let articleKey = "articleDrafts"
    private let templateKey = "customArticleTemplates"
    private let flagKey = "swiftDataArticleMigrationCompleted_v1"
    private let articleID = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
    private let anotherID = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"

    private func article(_ changes: [String: Any] = [:]) -> [String: Any] {
        [
            "id": articleID, "title": "記事 📝", "articleType": "日記",
            "questions": ["質問", "質問", "改行\nあり"], "answers": ["質問": ""],
            "tags": ["先", "後"], "updatedAt": 700_000_000.123456,
            "status": "active",
        ].merging(changes) { _, replacement in replacement }
    }

    private func json(_ value: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: value)
    }

    private func stored(_ articles: [[String: Any]]) throws -> Migration.Source<[LegacyArticle]> {
        .valid(try JSONDecoder().decode([LegacyArticle].self, from: json(articles)))
    }

    private func assertHeld(
        _ code: Migration.ReadError, stored: Migration.Source<[LegacyArticle]> = .missing,
        persisted: [String: Any] = [:], file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertThrowsError(try Migration.evaluate(stored: stored, persisted: persisted),
                             file: file, line: line) { error in
            XCTAssertEqual(error as? Migration.ReadError, code, file: file, line: line)
        }
    }

    func testSelectsUserDefaultsOnly() throws {
        let reply = try Migration.evaluate(stored: .missing, persisted: [articleKey: json([article()])])
        XCTAssertEqual(reply["outcome"] as? String, "ready")
        let row = try XCTUnwrap((reply["drafts"] as? [[String: Any]])?.first)
        XCTAssertEqual(row["questions"] as? [String], ["質問", "質問", "改行\nあり"])
        XCTAssertEqual(row["answers"] as? [String: String], ["質問": ""])
        XCTAssertEqual(row["updatedAtMicros"] as? Int64, 1_678_307_200_123_456)
    }

    func testSelectsSwiftDataOnly() throws {
        let reply = try Migration.evaluate(stored: stored([article()]), persisted: [:])
        XCTAssertEqual(reply["outcome"] as? String, "ready")
        XCTAssertEqual((reply["drafts"] as? [[String: Any]])?.count, 1)
    }

    func testSelectsEqualSourcesIndependentlyOfArticleOrder() throws {
        let first = article()
        let second = article(["id": anotherID, "status": "trashed", "deletedAt": 700_000_001.654321])
        let reply = try Migration.evaluate(
            stored: stored([first, second]),
            persisted: [articleKey: json([second, first]), flagKey: true]
        )
        let rows = try XCTUnwrap(reply["drafts"] as? [[String: Any]])
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.last?["status"] as? String, "trashed")
        XCTAssertEqual(rows.last?["deletedAtMicros"] as? Int64, 1_678_307_201_654_321)
    }

    func testUnmatchedArticlesAreHeldOnEitherSide() throws {
        assertHeld(.ambiguousSource, stored: try stored([]),
                   persisted: [articleKey: try json([article()]), flagKey: true])
        assertHeld(.ambiguousSource, stored: try stored([article()]),
                   persisted: [articleKey: try json([]), flagKey: false])
    }

    func testHoldsContentDateAndTrashDifferences() throws {
        let source = try stored([article()])
        let changes: [[String: Any]] = [
            ["title": "別記事"], ["updatedAt": 700_000_000.123457],
            ["status": "trashed"], ["deletedAt": 700_000_001.654321],
            ["questions": ["質問", "改行\nあり", "質問"]], ["tags": ["後", "先"]],
            ["answers": [:] as [String: String]],
        ]
        for change in changes {
            assertHeld(.ambiguousSource, stored: source,
                       persisted: [articleKey: try json([article(change)]), flagKey: true])
        }
    }

    func testHoldsContradictoryOrInvalidFlag() throws {
        assertHeld(.inconsistentFlag, persisted: [articleKey: try json([]), flagKey: true])
        assertHeld(.inconsistentFlag, stored: .valid([]), persisted: [flagKey: true])
        assertHeld(.invalidFlag, persisted: [flagKey: NSNumber(value: 1)])
    }

    func testHoldsInvalidArticlesAndDates() throws {
        let validStore = try stored([article()])
        assertHeld(.invalidArticles, stored: validStore,
                   persisted: [articleKey: Data("壊れた記事".utf8), flagKey: true])
        assertHeld(.invalidArticles, persisted: [articleKey: "wrong type"])
        assertHeld(.invalidArticles, persisted: [articleKey: try json([article(), article()])])
        assertHeld(.invalidArticles, persisted: [articleKey: try json([article(["updatedAt": 1e30])])])
        var missingDate = article()
        missingDate.removeValue(forKey: "updatedAt")
        assertHeld(.invalidArticles, persisted: [articleKey: try json([missingDate])])
        assertHeld(.invalidStore, stored: try stored([article(), article()]))
    }

    func testHoldsInvalidTemplates() throws {
        assertHeld(.invalidTemplates, persisted: [templateKey: Data("壊れたテンプレート".utf8)])
        let template: [String: Any] = [
            "id": anotherID, "name": "テンプレート", "questions": [], "iconName": "doc.text",
            "isBuiltIn": false,
        ]
        assertHeld(.invalidTemplates, persisted: [templateKey: try json([template, template])])
    }

    func testFailedSwiftDataReadDoesNotFallBackToDefaults() throws {
        let failure: Migration.Source<[LegacyArticle]> = Migration.readStore(primary: .valid(()), sidecars: []) {
            throw NSError(domain: "test path or private data", code: 1)
        }
        assertHeld(.storeReadFailed, stored: failure, persisted: [articleKey: try json([article()])])
    }

    func testOnlySidecarsAndInaccessibleFilesAreHeld() {
        let sidecar: Migration.Source<[LegacyArticle]> = Migration.readStore(primary: .missing, sidecars: [.valid(())]) {
            XCTFail("An absent primary store must never be opened")
            return []
        }
        assertHeld(.orphanedSidecars, stored: sidecar)
        let unreadable: Migration.Source<[LegacyArticle]> = Migration.readStore(primary: .missing, sidecars: [.failed(.storeReadFailed)]) {
            XCTFail("A failed probe must never open the store")
            return []
        }
        assertHeld(.storeReadFailed, stored: unreadable)
    }

    @MainActor
    func testProtectedDataUnavailableIsHeld() {
        XCTAssertThrowsError(try Migration.read(protectedDataAvailable: false)) { error in
            XCTAssertEqual(error as? Migration.ReadError, .protectedDataUnavailable)
        }
    }

    func testUnexplainedOrInaccessiblePreferencesFileIsNotEmpty() throws {
        XCTAssertThrowsError(try Migration.readPreferences(nil) { .valid([articleKey: Data()]) }) { error in
            XCTAssertEqual(error as? Migration.ReadError, .defaultsReadFailed)
        }
        XCTAssertThrowsError(try Migration.readPreferences([:]) { .failed(.storeReadFailed) }) { error in
            XCTAssertEqual(error as? Migration.ReadError, .defaultsReadFailed)
        }
        XCTAssertTrue(try Migration.readPreferences(nil) { .missing }.isEmpty)
        XCTAssertTrue(try Migration.readPreferences([:]) { .valid([:]) }.isEmpty)
    }

    func testPartialPreferencesMissingKeyIsHeldWhenPlistHasEvidence() throws {
        let expected: [String: Any] = [
            articleKey: try json([article()]),
            templateKey: try json([]),
            flagKey: false,
        ]
        for key in expected.keys.sorted() {
            let domain = expected.filter { $0.key != key }
            XCTAssertThrowsError(
                try Migration.readPreferences(domain) { .valid([key: expected[key]!]) },
                key
            ) { error in
                XCTAssertEqual(error as? Migration.ReadError, .defaultsReadFailed)
            }
        }
    }

    func testPartialPreferencesAcceptConfirmedAbsenceWithoutTakingValuesFromPlist() throws {
        let data = try json([article()])
        let domain: [String: Any] = [articleKey: data]
        let read = try Migration.readPreferences(domain) {
            .valid([articleKey: Data(), "unrelated": true])
        }
        XCTAssertEqual(read.count, 1)
        XCTAssertEqual(read[articleKey] as? Data, data)
        XCTAssertEqual(try Migration.readPreferences(domain) { .missing }.count, 1)
    }

    func testPartialPreferencesHoldIfPlistCannotConfirmAbsence() throws {
        XCTAssertThrowsError(
            try Migration.readPreferences([flagKey: false]) { .failed(.storeReadFailed) }
        ) { error in
            XCTAssertEqual(error as? Migration.ReadError, .defaultsReadFailed)
        }
    }

    func testNormalZeroRowsAndNoLegacyTraces() throws {
        let knownEmpty = try Migration.evaluate(
            stored: .valid([]),
            persisted: [articleKey: json([]), templateKey: json([]), flagKey: true]
        )
        let noTraces = try Migration.evaluate(stored: .missing, persisted: [:])
        for reply in [knownEmpty, noTraces] {
            XCTAssertEqual(reply["outcome"] as? String, "empty")
            XCTAssertEqual((reply["drafts"] as? [[String: Any]])?.count, 0)
            XCTAssertEqual((reply["templates"] as? [[String: Any]])?.count, 0)
        }
    }

    func testTemplatesOnlyAreReady() throws {
        let template: [String: Any] = [
            "id": anotherID, "name": "テンプレート", "questions": ["質問"], "iconName": "doc.text",
            "isBuiltIn": false,
        ]
        let reply = try Migration.evaluate(stored: .missing, persisted: [templateKey: json([template])])
        XCTAssertEqual(reply["outcome"] as? String, "ready")
        XCTAssertEqual((reply["drafts"] as? [[String: Any]])?.count, 0)
        XCTAssertEqual((reply["templates"] as? [[String: Any]])?.count, 1)
    }

    func testDiagnosticsContainOnlyFixedCode() throws {
        let privateTitle = "private article title 📝"
        XCTAssertThrowsError(try Migration.evaluate(
            stored: stored([article()]),
            persisted: [articleKey: json([article(["title": privateTitle])])]
        )) { error in
            let diagnostic = (error as? Migration.ReadError)?.rawValue
            XCTAssertEqual(diagnostic, "legacy_source_ambiguous")
            XCTAssertFalse(String(describing: error).contains(privateTitle))
        }
    }

    func testRescueSeparatesRawFieldsFromRegistrationAndKeepsExactDate() throws {
        let seconds = 700_000_000.1234561
        var first = article(["updatedAt": seconds, "answers": NSNull(), "deletedAt": NSNull()])
        first.removeValue(forKey: "tags")
        let second = article(["id": anotherID, "updatedAt": seconds.nextUp, "answers": [:]])
        let result = Migration.rescueReply(swiftData: .init(.missing), preferences: [
            articleKey: try json([first, second]),
            flagKey: false,
        ])
        let section = try XCTUnwrap(result["userDefaultsArticles"] as? [String: Any])
        XCTAssertEqual(section["status"] as? String, "available")
        let rows = try XCTUnwrap(section["candidates"] as? [[String: Any]])
        XCTAssertEqual(rows.count, 2)
        let comparison = try XCTUnwrap(rows[0]["comparison"] as? [String: Any])
        let registration = try XCTUnwrap(rows[0]["registration"] as? [String: Any])
        let other = try XCTUnwrap(rows[1]["comparison"] as? [String: Any])
        XCTAssertEqual(rows[0]["originalId"] as? String, articleID)
        XCTAssertEqual(comparison["updatedAtBits"] as? String, String(format: "%016llx", seconds.bitPattern))
        XCTAssertNotEqual(comparison["updatedAtBits"] as? String, other["updatedAtBits"] as? String)
        XCTAssertTrue(comparison["answers"] is NSNull)
        XCTAssertTrue(comparison["deletedAtBits"] is NSNull)
        XCTAssertNil(comparison["tags"])
        XCTAssertEqual(registration["answers"] as? [String: String], [:])
        XCTAssertEqual(registration["tags"] as? [String], [])
        XCTAssertNil(registration["deletedAtMicros"])
        XCTAssertEqual((result["legacyCompletionFlag"] as? [String: Any])?["completed"] as? Bool, false)
    }

    func testRescueQuarantinesDuplicateClustersAndInvalidRowsIndependently() throws {
        let template: [String: Any] = [
            "id": articleID, "name": "テンプレート", "questions": ["質問"],
            "iconName": "doc.text", "isBuiltIn": false,
        ]
        let result = Migration.rescueReply(swiftData: .init(.unavailable), preferences: [
            articleKey: try json([
                article(), article(["id": articleID.uppercased(), "title": 7]),
                article(["id": anotherID]), NSNull(),
            ] as [Any]),
            templateKey: try json([NSNull(), template] as [Any]),
        ])
        let articles = try XCTUnwrap(result["userDefaultsArticles"] as? [String: Any])
        let templates = try XCTUnwrap(result["userDefaultsTemplates"] as? [String: Any])
        XCTAssertEqual(articles["status"] as? String, "corrupt")
        XCTAssertEqual((articles["candidates"] as? [[String: Any]])?.first?["originalId"] as? String, anotherID)
        XCTAssertEqual((articles["candidates"] as? [[String: Any]])?.count, 1)
        XCTAssertEqual(templates["status"] as? String, "corrupt")
        XCTAssertEqual((templates["candidates"] as? [[String: Any]])?.first?["position"] as? Int, 1)
        XCTAssertEqual((result["swiftDataArticles"] as? [String: Any])?["status"] as? String, "unavailable")
    }

    @MainActor
    func testRescueDistinguishesLockedDataMissingAndKnownEmpty() throws {
        let locked = Migration.readRescueCandidates(protectedDataAvailable: false)
        XCTAssertEqual((locked["userDefaultsArticles"] as? [String: Any])?["status"] as? String, "unavailable")
        XCTAssertEqual((locked["legacyCompletionFlag"] as? [String: Any])?["status"] as? String, "unavailable")
        let result = Migration.rescueReply(swiftData: .init(.missing), preferences: [
            articleKey: try json([]),
            templateKey: Data("invalid".utf8),
        ])
        XCTAssertEqual((result["swiftDataArticles"] as? [String: Any])?["status"] as? String, "missing")
        XCTAssertEqual((result["userDefaultsArticles"] as? [String: Any])?["status"] as? String, "available")
        XCTAssertEqual((result["userDefaultsTemplates"] as? [String: Any])?["status"] as? String, "corrupt")
    }

}
