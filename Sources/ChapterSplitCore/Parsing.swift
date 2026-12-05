import Foundation

public enum ParsingMode: String, CaseIterable, Sendable {
    case automatic, titleComposer, composerTitle, titleOnly
}
public enum ChapterParser {
    public static func seconds(_ text: String) -> Double? {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(
            separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count),
            let last = Double(parts.last!.replacingOccurrences(of: ",", with: ".")), last >= 0, last < 60
        else { return nil }
        guard let first = Double(parts[0]), first.isFinite, first >= 0, first.rounded() == first else {
            return nil
        }
        if parts.count == 2 { return first * 60 + last }
        guard let minutes = Double(parts[1]), minutes >= 0, minutes < 60, minutes.rounded() == minutes else {
            return nil
        }
        return first * 3600 + minutes * 60 + last
    }
    public static func time(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "--:--" }
        let bounded = min(max(0, seconds), Double(Int.max / 2))
        let s = Int(bounded)
        let fraction = Int((bounded - Double(s)) * 1000)
        let whole = String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
        return fraction > 0 ? whole + String(format: ".%03d", fraction) : whole
    }
    public static func metadata(_ text: String, mode: ParsingMode = .automatic) -> (String, String) {
        let expression = try! NSRegularExpression(pattern: #"\s+[-–—]\s+"#)
        guard mode != .titleOnly,
            let match = expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).last,
            let range = Range(match.range, in: text)
        else { return (text, "") }
        let a = String(text[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        let b = String(text[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        guard !a.isEmpty, !b.isEmpty else { return (text, "") }
        return mode == .composerTitle ? (b, a) : (a, b)
    }
    public static func parse(_ text: String, duration: Double, mode: ParsingMode = .automatic) -> [Track] {
        let regex = try! NSRegularExpression(
            pattern: #"^\s*(?:[-*•]\s*)?[\[(]?(\d{1,3}:\d{2}(?::\d{2})?)[\])]?\s*(?:[-–—]\s+)?(.+)$"#)
        var result: [Track] = []
        for line in text.components(separatedBy: .newlines) {
            let ns = line as NSString
            guard let m = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else {
                if line.range(of: #"^\s*(?:[-*•]\s*)?[\[(]?\d+:\S+"#, options: .regularExpression) != nil {
                    result.append(Track(start: -1, end: -1, title: line, original: line))
                }
                continue
            }
            guard let start = seconds(ns.substring(with: m.range(at: 1))) else {
                result.append(Track(start: -1, end: -1, title: line, original: line))
                continue
            }
            let value = metadata(ns.substring(with: m.range(at: 2)), mode: mode)
            result.append(
                Track(start: start, end: duration, title: value.0, composer: value.1, original: line))
        }
        result.sort { $0.start < $1.start }
        for i in result.indices where i + 1 < result.count { result[i].end = result[i + 1].start }
        return result
    }
    public static func issues(_ tracks: [Track], duration: Double, offset: Double = 0) -> [String] {
        var errors: [String] = []
        let selected = tracks.filter(\.enabled).sorted { $0.start < $1.start }
        for (i, t) in selected.enumerated() {
            if !t.start.isFinite || !t.end.isFinite || t.start + offset < 0 || t.end <= t.start
                || t.end + offset > duration + 0.05
            {
                errors.append("\(i + 1): \(localized("Invalid track boundaries"))")
            }
            if i > 0 && selected[i - 1].end > t.start {
                errors.append("\(i + 1): \(localized("Overlapping tracks"))")
            }
        }
        return errors
    }
}
public enum YouTubeURL {
    public static func normalize(_ input: String) throws -> URL {
        guard let c = URLComponents(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
            ["https", "http"].contains(c.scheme?.lowercased() ?? ""), let host = c.host?.lowercased()
        else { throw AppError.message("Invalid YouTube URL") }
        let parts = c.path.split(separator: "/")
        let id: String?
        if host == "youtu.be" {
            id = parts.first.map(String.init)
        } else if ["youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com"].contains(host) {
            id =
                c.path == "/watch"
                ? c.queryItems?.first(where: { $0.name == "v" })?.value
                : (parts.count == 2 && ["shorts", "embed", "live"].contains(String(parts[0]))
                    ? String(parts[1]) : nil)
        } else {
            id = nil
        }
        guard let id, id.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil else {
            throw AppError.message("Invalid YouTube video ID")
        }
        return URL(string: "https://www.youtube.com/watch?v=\(id)")!
    }
}
public enum FileNames {
    public static func sanitize(_ value: String) -> String {
        let clean = value.components(
            separatedBy: CharacterSet(charactersIn: "/\\:").union(.controlCharacters)
        ).joined(separator: " - ").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        var limited = clean.isEmpty ? "Untitled" : clean
        while limited.utf8.count > 220 { limited.removeLast() }
        return limited
    }
    public static func render(_ template: String, track: Track, number: Int, album: Album) -> String {
        var value = template
        for (key, replacement) in [
            "track": String(format: "%02d", number), "title": track.title,
            "artist": track.artist.isEmpty ? album.artist : track.artist, "album": album.title,
            "composer": track.composer, "year": album.year, "disc": String(album.disc),
        ] { value = value.replacingOccurrences(of: "{\(key)}", with: replacement) }
        return sanitize(value)
    }
}
