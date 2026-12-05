import Apple2Kit
import Foundation

/// The lines typed at ] (Applesoft's too), as the guest has them, for ↑
/// and ↓: the newest last, a line the same as the one before kept once,
/// the last `limit` kept for a launch that runs on from where the app was
/// (the system ended it in the background: `SavedSession`); a fresh launch
/// starts without (`clear`).  ↑ goes back from the line being typed
/// (`draft`), ↓ forward to it; Return starts again from the newest (`reset`).
struct ShellHistory {
    static let defaultsKey = "ShellHistory"
    private static let limit = 500

    private(set) var lines = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []
    /// The line shown (nil: the one being typed), and that one.
    private var index: Int?
    private var draft = ""

    mutating func add(_ line: String) {
        reset()
        guard !line.allSatisfy(\.isWhitespace), line != lines.last else { return }
        lines.append(line)
        if lines.count > Self.limit { lines.removeFirst(lines.count - Self.limit) }
        UserDefaults.standard.set(lines, forKey: Self.defaultsKey)
    }

    mutating func reset() {
        index = nil
        draft = ""
    }

    /// No lines, none kept: a fresh launch.
    mutating func clear() {
        reset()
        lines = []
        UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
        UserDefaults.standard.removeObject(forKey: "ShellHistoryShown")     // an older version's
    }

    /// ↑ (`back`) or ↓ from the line shown, `current`; nil: no further.
    mutating func move(back: Bool, from current: String) -> String? {
        if back {
            let next = (index ?? lines.count) - 1
            guard next >= 0 else { return nil }
            if index == nil { draft = current }
            index = next
            return lines[next]
        }
        guard let index else { return nil }
        if index + 1 < lines.count {
            self.index = index + 1
            return lines[index + 1]
        }
        self.index = nil
        return draft
    }
}

/// Tab: the last word of the line completed as a file or folder name, in
/// the folder the path typed before it stands for (`folder`: the shell's,
/// `AppleShell.folder`).  In any case (a ][+ types capitals); the hidden
/// files only for a name typed with a `.`.  A word after an open quote
/// (`LOAD "MY PRO`) is the rest of the line, else after the last space
/// (`\ ` in a name kept).
nonisolated enum FileCompletion {
    struct Result: Sendable {
        /// The line after Tab (as it was: nothing to add, or no match).
        let line: String
        /// The names that match, sorted, folders with a `/` (none: no match).
        let matches: [String]
    }

    static func complete(_ line: String, folder: (_ typed: String) -> URL?) -> Result {
        let (start, quoted) = wordStart(line)
        let word = String(line[start...])
        let typed = quoted ? word : word.replacingOccurrences(of: "\\ ", with: " ")
        let slash = typed.lastIndex(of: "/")
        let folderPart = slash.map { String(typed[...$0]) } ?? ""
        let prefix = slash.map { String(typed[typed.index(after: $0)...]) } ?? typed
        guard let folder = folder(folderPart) else { return Result(line: line, matches: []) }

        let fm = FileManager.default
        let names = ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { ($0.hasPrefix(".") == prefix.hasPrefix(".")) && $0.lowercased().hasPrefix(prefix.lowercased()) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let matches = names.map { fm.isDirectory(folder.appending(path: $0)) ? $0 + "/" : $0 }
        guard let first = matches.first else { return Result(line: line, matches: []) }

        // the part all of them have, and after a single file a space, or the quote closed
        let common = common(matches)
        guard common.count >= prefix.count else { return Result(line: line, matches: matches) }
        let completed = folderPart + common
        let end = matches.count == 1 && !first.hasSuffix("/") ? (quoted ? "\"" : " ") : ""
        return Result(line: String(line[..<start]) + (quoted ? completed : completed.replacingOccurrences(of: " ", with: "\\ ")) + end,
                      matches: matches)
    }

    /// The start all of `names` have, in any case (the first one's spelling).
    static func common(_ names: [String]) -> String {
        guard var common = names.first else { return "" }
        for name in names.dropFirst() {
            common = String(zip(common, name).prefix { $0.lowercased() == $1.lowercased() }.map(\.0))
        }
        return common
    }

    /// Where the word being typed starts: after an open quote (quoted), else
    /// after the last space that isn't `\ `.
    private static func wordStart(_ line: String) -> (String.Index, quoted: Bool) {
        if line.filter({ $0 == "\"" }).count % 2 == 1, let quote = line.lastIndex(of: "\"") {
            return (line.index(after: quote), true)
        }
        var start = line.startIndex, i = line.startIndex, escaped = false
        while i < line.endIndex {
            let c = line[i]
            i = line.index(after: i)
            if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == " " { start = i }
        }
        return (start, false)
    }
}

/// Tab on a keyword being typed: the letters before the cursor completed
/// as one, in capitals, and after a single one a space (not after
/// `TAB(` and `SPC(`), as zsh has it.  The line's first word as a command (`commands`:
/// DOS's or BASIC.SYSTEM's, the shell's) or a statement; the first word
/// after a line number, `:` or `THEN` as a statement; elsewhere as any of
/// Applesoft's keywords (`TAB(`, `AND`, `LEFT$`; not `+` or `=`).  Nil:
/// no place for one – no letters before the cursor, an open quote, or the
/// arguments of a command (`LOAD HE`).
nonisolated enum KeywordCompletion {
    static func complete(_ line: String, commands: [String]) -> FileCompletion.Result? {
        let upper = line.uppercased()
        guard upper.count == line.count, upper.filter({ $0 == "\"" }).count % 2 == 0 else { return nil }
        let word = String(upper.reversed().prefix { $0.isASCII && $0.isLetter }.reversed())
        guard !word.isEmpty else { return nil }
        let before = String(upper.dropLast(word.count)).trimmingCharacters(in: .whitespaces)
        let firstWord = String(upper.drop { $0 == " " }.prefix { $0.isASCII && $0.isLetter })
        let statements = Applesoft.keywords.prefix(Int(Applesoft.Token.statements.upperBound - 0x80) + 1)
        let candidates: [String]
        if before.isEmpty {
            candidates = commands + statements
        } else if commands.contains(firstWord) {
            return nil
        } else {
            let statement = before.drop { $0.isNumber }.trimmingCharacters(in: .whitespaces)
            candidates = statement.isEmpty || statement.hasSuffix(":") || statement.hasSuffix("THEN")
                ? Array(statements) : Applesoft.keywords
        }
        let matches = Array(Set(candidates.filter { $0.hasPrefix(word) && $0.first!.isLetter })).sorted()
        guard let first = matches.first else { return FileCompletion.Result(line: line, matches: []) }
        var common = first
        for m in matches.dropFirst() { common = String(zip(common, m).prefix { $0 == $1 }.map(\.0)) }
        let space = matches.count == 1 && !common.hasSuffix("(") ? " " : ""
        return FileCompletion.Result(line: String(line.dropLast(word.count)) + common + space, matches: matches)
    }
}
