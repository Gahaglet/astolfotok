import Foundation

public enum WatermarkRules {
    public static let noisyParams = ["watermark", "wm", "logo", "with_watermark", "has_watermark", "water_mark", "watermark_type", "is_watermark"]
    public static func isWatermarked(_ url: String) -> Bool {
        let lower = url.lowercased()
        let split = lower.split(separator: "?", maxSplits: 1)
        let path = String(split.first ?? "")
        if path.contains("watermark") || path.contains("water_mark") { return true }
        guard split.count > 1 else { return false }
        for pair in split[1].split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            let key = kv.first ?? ""
            let value = kv.count > 1 ? kv[1] : "1"
            let off = value == "0" || value == "false" || value == "no"
            if ["watermark", "water_mark", "with_watermark", "has_watermark", "watermark_type", "is_watermark", "wm", "logo"].contains(key) && !off { return true }
        }
        return false
    }
    public static func stripped(_ url: String) -> String {
        guard var comps = URLComponents(string: url), let items = comps.queryItems else { return url }
        let kept = items.filter { !noisyParams.contains($0.name.lowercased()) }
        comps.queryItems = kept.isEmpty ? nil : kept
        return comps.string ?? url
    }
    public static func isDirect(_ url: String) -> Bool {
        guard !isWatermarked(url) else { return false }
        guard let u = URL(string: url), let scheme = u.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return false }
        guard let host = u.host, host.contains(".") else { return false }
        return true
    }
    public static func choose(_ candidates: [String]) -> String? {
        for raw in candidates {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            let clean = stripped(value)
            if isDirect(clean) { return clean }
        }
        return nil
    }
}

public struct VideoRung: Equatable {
    public let url: String, height: Int, bitrate: Int, codec: String
    public init(url: String, height: Int, bitrate: Int, codec: String = "h264") {
        self.url = url; self.height = height; self.bitrate = bitrate; self.codec = codec
    }
    public var megabytesPerSecond: Double { Double(bitrate) / 8 / 1024 / 1024 }
}

public enum QualityPicker {
    public static let labels = ["Оригинал", "1080p", "720p", "480p"]
    public static let english = ["Original", "1080p", "720p", "480p"]
    public static func label(_ quality: Int, english: Bool = false) -> String {
        let list = english ? self.english : labels
        switch quality { case 1080: return list[1]; case 720: return list[2]; case 480: return list[3]; default: return list[0] }
    }
    // 0 = original (highest bitrate, no height cap); 1080/720/480 = highest bitrate not taller than the cap.
    // When every rung is taller than the cap, the lowest rung is the fallback. H.265 is skipped unless it is the only option.
    public static func pick(_ rungs: [VideoRung], quality: Int) -> VideoRung? {
        let usable = rungs.filter { WatermarkRules.isDirect($0.url) && $0.height > 0 }
        guard !usable.isEmpty else { return nil }
        let cap = quality == 0 ? Int.max : quality
        let h264 = usable.filter { $0.codec.lowercased() != "h265" && $0.codec.lowercased() != "hevc" }
        let pool = h264.isEmpty ? usable : h264
        let fitting = pool.filter { $0.height <= cap }
        if let best = fitting.max(by: { ($0.bitrate, $0.height) < ($1.bitrate, $1.height) }) { return best }
        return pool.min(by: { ($0.height, $0.bitrate) < ($1.height, $1.bitrate) })
    }
    public static func availableHeights(_ rungs: [VideoRung]) -> [Int] {
        var seen = Set<Int>()
        for r in rungs where WatermarkRules.isDirect(r.url) && r.height > 0 { seen.insert(r.height) }
        return seen.sorted(by: >)
    }
    public static func height(fromGear name: String) -> Int {
        let parts = name.lowercased().split(whereSeparator: { !$0.isNumber })
        for p in parts { if let n = Int(p), [240, 360, 480, 540, 576, 720, 1080, 1440, 2160].contains(n) { return n } }
        return 0
    }
    public static func estimateBytes(bitrate: Int, seconds: Double) -> Int64 {
        guard bitrate > 0, seconds.isFinite, seconds > 0 else { return 0 }
        return Int64(min(1e14, seconds * Double(bitrate) / 8))
    }
}

public enum DownloadNames {
    public static let dateFormat = "yyyy-MM-dd"
    public static func safeNick(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "@", with: "")
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        let cleaned = String(trimmed.unicodeScalars.filter { allowed.contains($0) }.prefix(40))
        return cleaned.isEmpty ? "tiktok" : cleaned
    }
    public static func safeID(_ raw: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")
        let cleaned = String(raw.unicodeScalars.filter { allowed.contains($0) }.prefix(48))
        return cleaned.isEmpty ? "0" : cleaned
    }
    public static func safeExt(_ raw: String, fallback: String = "mp4") -> String {
        let ext = raw.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return ext.utf8.count >= 2 && ext.utf8.count <= 5 && ext.allSatisfy { $0.isASCII && $0.isLetter } ? ext : fallback
    }
    public static func dateStamp(_ date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }
    public static func video(nick: String, date: String, id: String, ext: String = "mp4") -> String {
        "@\(safeNick(nick))_\(date)_\(safeID(id)).\(safeExt(ext))"
    }
    public static func photo(nick: String, date: String, id: String, index: Int, count: Int, ext: String = "jpg") -> String {
        let suffix = count > 1 ? "_\(max(1, index))" : ""
        return "@\(safeNick(nick))_\(date)_\(safeID(id))\(suffix).\(safeExt(ext, fallback: "jpg"))"
    }
    public static func audio(nick: String, musicID: String) -> String {
        "@\(safeNick(nick))_звук_\(safeID(musicID)).m4a"
    }
    public static func cover(nick: String, musicID: String) -> String {
        "@\(safeNick(nick))_звук_\(safeID(musicID)).jpg"
    }
    public static func metadata(for filename: String) -> String {
        let base = (filename as NSString).deletingPathExtension
        return (base.isEmpty ? "post" : base) + ".json"
    }
    public static func isValid(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf8.count < 200 else { return false }
        if name.hasPrefix(".") || name.contains("/") || name.contains("\\") || name.contains("..") || name.contains(":") { return false }
        if name.rangeOfCharacter(from: CharacterSet(charactersIn: "\0")) != nil { return false }
        return (name as NSString).lastPathComponent == name
    }
    public static func extensionForMime(_ mime: String?, url: String, fallback: String) -> String {
        let path = URL(string: url)?.pathExtension.lowercased() ?? ""
        if ["mp4", "m4v", "mov", "webm"].contains(path) { return path }
        if let m = mime?.lowercased() {
            if m.contains("audio") {
                if m.contains("mpeg") { return "mp3" }
                if m.contains("mp4") || m.contains("aac") || m.contains("m4a") { return "m4a" }
                if m.contains("wav") { return "wav" }
            }
            if m.contains("mp4") || m.contains("quicktime") { return "mp4" }
            if m.contains("jpeg") || m.contains("jpg") { return "jpg" }
            if m.contains("png") { return "png" }
            if m.contains("webp") { return "webp" }
            if m.contains("gif") { return "gif" }
        }
        return fallback
    }
}

public struct DownloadPlan: Equatable {
    public var filename: String, sidecar: String?
    public init(filename: String, sidecar: String?) { self.filename = filename; self.sidecar = sidecar }
    public static func video(nick: String, id: String, date: String, metadata: Bool, ext: String = "mp4") -> DownloadPlan {
        let name = DownloadNames.video(nick: nick, date: date, id: id, ext: ext)
        return DownloadPlan(filename: name, sidecar: metadata ? DownloadNames.metadata(for: name) : nil)
    }
    public static func audio(nick: String, musicID: String, metadata: Bool) -> DownloadPlan {
        let name = DownloadNames.audio(nick: nick, musicID: musicID)
        return DownloadPlan(filename: name, sidecar: metadata ? DownloadNames.metadata(for: name) : nil)
    }
    public func allowed() -> Bool { DownloadNames.isValid(filename) && (sidecar.map(DownloadNames.isValid) ?? true) }
}
