import Foundation

public struct HighScoreEntry: Codable, Equatable, Sendable {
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
    public private(set) var entries: [HighScoreEntry]
    private let fileURL: URL?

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
        self.fileURL = fileURL
        self.entries = HighScoreStore.defaultEntries
        load()
    }

    public static func defaultStorageURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return appSupport
            .appendingPathComponent("CrazyPainter", isDirectory: true)
            .appendingPathComponent("highscores.json")
    }

    public var highestScore: Int {
        entries.first?.score ?? 0
    }

    public func qualifies(score: Int) -> Bool {
        guard score > 0 else { return false }
        if entries.count < Self.maxSlots {
            return true
        }
        return score > (entries.last?.score ?? 0)
    }

    @discardableResult
    public func insert(initials: String, score: Int, loop: Int, stage: Int) -> Int? {
        guard qualifies(score: score) else { return nil }
        let clean = initials
            .uppercased()
            .filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == " ") }
        let padded = String(clean.prefix(3)).padding(toLength: 3, withPad: "A", startingAt: 0)
        let newEntry = HighScoreEntry(initials: padded, score: score, loop: loop, stage: stage)
        entries.append(newEntry)
        entries.sort {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.loop > $1.loop
        }
        if entries.count > Self.maxSlots {
            entries = Array(entries.prefix(Self.maxSlots))
        }
        save()
        return entries.firstIndex(of: newEntry)
    }

    public func load() {
        guard let url = fileURL, FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([HighScoreEntry].self, from: data)
            if !decoded.isEmpty {
                entries = Array(decoded.sorted { $0.score > $1.score }.prefix(Self.maxSlots))
            }
        } catch {
            // Keep default table if file is unreadable or corrupt
        }
    }

    public func save() {
        guard let url = fileURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(entries)
            try data.write(to: url, options: .atomic)
        } catch {
            // Non-fatal in restricted environments
        }
    }
}
