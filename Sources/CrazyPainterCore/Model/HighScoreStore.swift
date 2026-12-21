import BBCHighScores
import Foundation

public struct HighScoreEntry: BBCHighScoreRecord {
    public var initials: String
    public var score: Int
    public var loop: Int
    public var stage: Int

    public init(initials: String, score: Int, loop: Int, stage: Int) {
        self.initials = String(initials.uppercased().prefix(3)).padding(toLength: 3, withPad: " ", startingAt: 0)
        self.score = score
        self.loop = loop
        self.stage = stage
    }
}

/// Persistent 8-slot high score table backed by JSON in Application Support.
public final class HighScoreStore: @unchecked Sendable {
    public static let maxSlots = 8
    private let store: BBCHighScoreStore<HighScoreEntry>

    public var entries: [HighScoreEntry] { store.entries }

    public static let defaultEntries: [HighScoreEntry] = [
        HighScoreEntry(initials: "BBC", score: 8500, loop: 2, stage: 1),
        HighScoreEntry(initials: "SUP", score: 7000, loop: 1, stage: 2),
        HighScoreEntry(initials: "MRK", score: 5800, loop: 1, stage: 2),
        HighScoreEntry(initials: "ACN", score: 4500, loop: 1, stage: 1),
        HighScoreEntry(initials: "MKY", score: 3400, loop: 1, stage: 1),
        HighScoreEntry(initials: "TED", score: 2500, loop: 1, stage: 1),
        HighScoreEntry(initials: "PAX", score: 1600, loop: 1, stage: 1),
        HighScoreEntry(initials: "RET", score: 1000, loop: 1, stage: 1)
    ]

    public init(fileURL: URL? = HighScoreStore.defaultStorageURL()) {
        self.store = BBCHighScoreStore(
            fileURL: fileURL,
            maxEntries: Self.maxSlots,
            defaultHighest: 0,
            seed: Self.defaultEntries,
            sort: {
                if $0.score != $1.score { return $0.score > $1.score }
                return $0.loop > $1.loop
            }
        )
    }

    public static func defaultStorageURL() -> URL {
        BBCHighScoreStore<HighScoreEntry>.defaultURL(appFolder: "CrazyPainter")
    }

    public var highestScore: Int {
        store.highest
    }

    public func qualifies(score: Int) -> Bool {
        store.qualifies(score)
    }

    @discardableResult
    public func insert(initials: String, score: Int, loop: Int, stage: Int) -> Int? {
        guard store.qualifies(score) else { return nil }
        let clean = initials
            .uppercased()
            .filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == " ") }
        let padded = String(clean.prefix(3)).padding(toLength: 3, withPad: "A", startingAt: 0)
        return store.insert(HighScoreEntry(initials: padded, score: score, loop: loop, stage: stage))
    }

    public func load() { store.reload() }
    public func save() { store.save() }
}
