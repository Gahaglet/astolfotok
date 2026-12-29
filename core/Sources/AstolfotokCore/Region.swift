import Foundation

// Region spoofing model for the Astolfotok tweak. Pure data + decisions so the
// table and every rule can be checked by unit tests on any machine.
public struct Region: Codable, Equatable, Hashable {
    public let code: String
    public let nameRU: String
    public let nameEN: String
    public let mcc: String
    public let mnc: String
    public let carrier: String
    public let timeZone: String
    public let offsetMinutes: Int
    public let language: String
    public init(code: String, nameRU: String, nameEN: String, mcc: String, mnc: String, carrier: String, timeZone: String, offsetMinutes: Int, language: String) {
        self.code = code; self.nameRU = nameRU; self.nameEN = nameEN
        self.mcc = mcc; self.mnc = mnc; self.carrier = carrier
        self.timeZone = timeZone; self.offsetMinutes = offsetMinutes; self.language = language
    }
    public func name(russian: Bool) -> String { russian ? nameRU : nameEN }
    public var mccMnc: String { mcc + mnc }
    public var offsetLabel: String {
        let sign = offsetMinutes < 0 ? "-" : "+"
        let m = abs(offsetMinutes)
        return String(format: "UTC%@%02d:%02d", sign, m / 60, m % 60)
    }
    public var detail: String { "MCC \(mcc) · MNC \(mnc) · \(carrier) · \(timeZone)" }
}

public enum RegionTable {
    public static let required = ["RU", "KZ", "BY", "UA", "US", "TR", "DE", "PL", "AE", "KR", "JP", "GB"]
    public static let all: [Region] = [
        Region(code: "RU", nameRU: "Россия", nameEN: "Russia", mcc: "250", mnc: "01", carrier: "МТС", timeZone: "Europe/Moscow", offsetMinutes: 180, language: "ru"),
        Region(code: "KZ", nameRU: "Казахстан", nameEN: "Kazakhstan", mcc: "401", mnc: "01", carrier: "Beeline KZ", timeZone: "Asia/Almaty", offsetMinutes: 300, language: "kk"),
        Region(code: "BY", nameRU: "Беларусь", nameEN: "Belarus", mcc: "257", mnc: "01", carrier: "A1", timeZone: "Europe/Minsk", offsetMinutes: 180, language: "be"),
        Region(code: "UA", nameRU: "Украина", nameEN: "Ukraine", mcc: "255", mnc: "01", carrier: "Vodafone UA", timeZone: "Europe/Kyiv", offsetMinutes: 120, language: "uk"),
        Region(code: "US", nameRU: "США", nameEN: "United States", mcc: "310", mnc: "260", carrier: "T-Mobile", timeZone: "America/New_York", offsetMinutes: -300, language: "en"),
        Region(code: "TR", nameRU: "Турция", nameEN: "Türkiye", mcc: "286", mnc: "01", carrier: "Turkcell", timeZone: "Europe/Istanbul", offsetMinutes: 180, language: "tr"),
        Region(code: "DE", nameRU: "Германия", nameEN: "Germany", mcc: "262", mnc: "01", carrier: "Telekom", timeZone: "Europe/Berlin", offsetMinutes: 60, language: "de"),
        Region(code: "PL", nameRU: "Польша", nameEN: "Poland", mcc: "260", mnc: "01", carrier: "Plus", timeZone: "Europe/Warsaw", offsetMinutes: 60, language: "pl"),
        Region(code: "AE", nameRU: "ОАЭ", nameEN: "UAE", mcc: "424", mnc: "02", carrier: "Etisalat", timeZone: "Asia/Dubai", offsetMinutes: 240, language: "ar"),
        Region(code: "KR", nameRU: "Южная Корея", nameEN: "South Korea", mcc: "450", mnc: "05", carrier: "SK Telecom", timeZone: "Asia/Seoul", offsetMinutes: 540, language: "ko"),
        Region(code: "JP", nameRU: "Япония", nameEN: "Japan", mcc: "440", mnc: "10", carrier: "NTT Docomo", timeZone: "Asia/Tokyo", offsetMinutes: 540, language: "ja"),
        Region(code: "GB", nameRU: "Великобритания", nameEN: "United Kingdom", mcc: "234", mnc: "15", carrier: "Vodafone UK", timeZone: "Europe/London", offsetMinutes: 0, language: "en"),
        Region(code: "FR", nameRU: "Франция", nameEN: "France", mcc: "208", mnc: "01", carrier: "Orange", timeZone: "Europe/Paris", offsetMinutes: 60, language: "fr"),
        Region(code: "BR", nameRU: "Бразилия", nameEN: "Brazil", mcc: "724", mnc: "02", carrier: "TIM", timeZone: "America/Sao_Paulo", offsetMinutes: -180, language: "pt"),
        Region(code: "CA", nameRU: "Канада", nameEN: "Canada", mcc: "302", mnc: "720", carrier: "Rogers", timeZone: "America/Toronto", offsetMinutes: -300, language: "en"),
        Region(code: "IN", nameRU: "Индия", nameEN: "India", mcc: "404", mnc: "10", carrier: "Airtel", timeZone: "Asia/Kolkata", offsetMinutes: 330, language: "hi")
    ]
    public static let autoCode = "AUTO"
    public static var count: Int { all.count }
    public static var codes: [String] { all.map(\.code) }

    public static func region(_ code: String) -> Region? {
        let key = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return all.first { $0.code == key }
    }
    public static func isValidCode(_ code: String) -> Bool { region(code) != nil }
    public static func isValidMCC(_ value: String) -> Bool {
        value.utf8.count == 3 && value.utf8.allSatisfy { $0 >= 48 && $0 <= 57 }
    }
    public static func isValidMNC(_ value: String) -> Bool {
        (2...3).contains(value.utf8.count) && value.utf8.allSatisfy { $0 >= 48 && $0 <= 57 }
    }
    public static func name(_ code: String, russian: Bool) -> String {
        guard let r = region(code) else { return autoCode }
        return r.name(russian: russian)
    }
    public static func details(_ code: String) -> String { region(code)?.detail ?? "—" }
    public static func carrier(_ code: String) -> String { region(code)?.carrier ?? "" }
    public static func timeZone(_ code: String) -> String { region(code)?.timeZone ?? "" }
    public static func search(_ query: String, russian: Bool) -> [Region] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return all }
        return all.filter { $0.code.lowercased().contains(q) || $0.nameRU.lowercased().contains(q) || $0.nameEN.lowercased().contains(q) || $0.carrier.lowercased().contains(q) || $0.mcc.contains(q) || $0.mnc.contains(q) }
    }
    // Returns a list of human-readable violations; an empty list means the table is valid.
    public static func validate() -> [String] {
        var issues = [String]()
        if all.count < 12 { issues.append("table has fewer than 12 regions") }
        for code in required where region(code) == nil { issues.append("missing required region \(code)") }
        var seenCodes = Set<String>(), seenPairs = Set<String>(), seenZones = [String: Int]()
        for r in all {
            if r.code.utf8.count != 2 || !r.code.allSatisfy({ $0.isASCII && $0.isUppercase && $0.isLetter }) { issues.append("bad code \(r.code)") }
            if !seenCodes.insert(r.code).inserted { issues.append("duplicate code \(r.code)") }
            if !isValidMCC(r.mcc) { issues.append("bad MCC \(r.code): \(r.mcc)") }
            if !isValidMNC(r.mnc) { issues.append("bad MNC \(r.code): \(r.mnc)") }
            if !seenPairs.insert(r.mcc + "/" + r.mnc).inserted { issues.append("duplicate MCC/MNC for \(r.code)") }
            if r.carrier.isEmpty { issues.append("empty carrier \(r.code)") }
            if r.nameRU.isEmpty || r.nameEN.isEmpty { issues.append("empty name \(r.code)") }
            if r.language.utf8.count < 2 { issues.append("bad language \(r.code)") }
            if let before = seenZones[r.timeZone], before != r.offsetMinutes { issues.append("offset mismatch \(r.code)") }
            seenZones[r.timeZone] = r.offsetMinutes
            if !(-720...840).contains(r.offsetMinutes) { issues.append("offset range \(r.code)") }
            if TimeZone(identifier: r.timeZone) == nil { issues.append("unknown zone \(r.code): \(r.timeZone)") }
        }
        return issues
    }
}

public enum RegionAction: Equatable {
    case keep
    case spoof(String)
}

public enum RegionHookDecision {
    // enabled == false          -> never touch anything
    // enabled, "AUTO"           -> keep the real region
    // enabled, unknown code     -> keep the real region (safe fallback)
    // enabled, known ISO code   -> spoof
    public static func decide(enabled: Bool, selected: String) -> RegionAction {
        guard enabled else { return .keep }
        let key = selected.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard key != RegionTable.autoCode, RegionTable.isValidCode(key) else { return .keep }
        return .spoof(key)
    }
    public static func activeCode(enabled: Bool, selected: String) -> String? {
        if case .spoof(let code) = decide(enabled: enabled, selected: selected) { return code }
        return nil
    }
    public static func isSpoofing(enabled: Bool, selected: String) -> Bool { activeCode(enabled: enabled, selected: selected) != nil }

    public static let neverList = ["account_region", "user_region", "home_region", "device_region", "passport", "passport_region", "register_region"]
    public static let regionParamKeys: Set<String> = ["carrier_region", "carrier_region1", "carrier_region2", "sys_region", "sim_region", "region", "residence", "op_region", "current_region", "network_sim_region", "system_region", "app_region", "priority_region", "country", "country_code", "countrycode", "geo_region", "content_region"]

    public enum Param: Equatable {
        case region(String)   // ISO code
        case mccMnc(String)   // digits
        case timeZone(String)
        case offset(Int)
        case language(String)
    }
    public static func param(forKey rawKey: String, enabled: Bool, selected: String) -> Param? {
        guard let code = activeCode(enabled: enabled, selected: selected), let r = RegionTable.region(code) else { return nil }
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if neverList.contains(where: { key.contains($0) }) || key.hasPrefix("ast.") { return nil }
        if key == "mcc_mnc" || key == "mccmnc" || key == "mcc_mnc_code" || key == "sim_mcc_mnc" { return .mccMnc(r.mccMnc) }
        if key == "mcc" { return .mccMnc(r.mcc) }
        if key == "mnc" { return .mccMnc(r.mnc) }
        if key == "tz_name" || key == "timezone" || key == "time_zone" { return .timeZone(r.timeZone) }
        if key == "tz_offset" || key == "timezone_offset" { return .offset(r.offsetMinutes) }
        if key == "content_language" || key == "language" { return .language(r.language) }
        if regionParamKeys.contains(key) || (key.hasSuffix("_region") && !neverList.contains(where: { key.contains($0) })) { return .region(r.code) }
        return nil
    }
    // Rewrites a single network parameter value. Returns nil when the key/value must stay untouched.
    public static func rewrite(key: String, value: Any, enabled: Bool, selected: String) -> Any? {
        guard let p = param(forKey: key, enabled: enabled, selected: selected) else { return nil }
        switch p {
        case .region(let code):
            guard let s = value as? String else { return code }
            if s.isEmpty { return code }
            let upper = s.uppercased()
            if upper == RegionTable.autoCode { return code }
            let letters = upper.filter(\.isLetter)
            if letters.count == 2 && upper.filter(\.isLetter).count == upper.count { return code }
            return nil
        case .mccMnc(let digits):
            if let s = value as? String, s == digits { return nil }
            if let n = value as? NSNumber { return n.stringValue == digits ? nil : digits }
            return digits
        case .timeZone(let zone):
            if let s = value as? String, s == zone { return nil }
            return zone
        case .offset(let minutes):
            if let s = value as? String, s == String(minutes) { return nil }
            if let n = value as? NSNumber, n.intValue == minutes { return nil }
            return String(minutes)
        case .language(let lang):
            if let s = value as? String, s.lowercased().hasPrefix(lang) { return nil }
            return lang
        }
    }
    public static func rewrite(dictionary: [String: Any], enabled: Bool, selected: String) -> [String: Any] {
        guard activeCode(enabled: enabled, selected: selected) != nil else { return dictionary }
        var out = dictionary
        for (k, v) in dictionary {
            if let newer = rewrite(key: k, value: v, enabled: enabled, selected: selected) { out[k] = newer }
        }
        return out
    }
}

public enum RegionCacheReset {
    public static let defaultsKeys: [String] = [
        "region_cache", "cached_region", "TTRegionCache", "regionCache", "current_region_cache",
        "PNSRegionCache", "BDRegionCache", "server_region", "region_info", "regionInfo",
        "geo_region", "region_config", "aweme_region_cache", "content_region_cache",
        "select_region", "user_region_cache", "region_decision", "cached_country", "geo_cache"
    ]
    public static let protectedWords = ["account", "passport", "login", "user_id", "uid", "token", "session", "ast."]
    public static let cacheFileWords = ["regioncache", "cachedregion", "geo"]
    public static let cacheFileSuffixes = [".plist", ".json", ".db", ".cache", ".sqlite"]

    public static func matches(_ key: String) -> Bool {
        let lower = key.lowercased()
        if protectedWords.contains(where: { lower.contains($0) }) { return false }
        if defaultsKeys.contains(where: { $0.lowercased() == lower }) { return true }
        let compact = lower.replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "")
        return compact.contains("regioncache") || compact.contains("cachedregion") || compact == "regioninfo" || compact == "regionconfig"
    }
    public static func plan(existing: [String]) -> [String] {
        existing.filter(matches).sorted()
    }
    public static func matchesFile(_ name: String) -> Bool {
        let lower = name.lowercased()
        if protectedWords.contains(where: { lower.contains($0) }) { return false }
        guard cacheFileSuffixes.contains(where: { lower.hasSuffix($0) }) else { return false }
        let stem = lower.split(separator: ".", maxSplits: 1).first.map(String.init) ?? lower
        let compact = stem.replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "")
        return cacheFileWords.contains(where: { compact.contains($0) })
    }
    public static func planFiles(existing: [String]) -> [String] { existing.filter(matchesFile).sorted() }
}

// Keys shared between the SwiftUI menu and the Objective-C runtime hooks.
public struct TweakConfig: Equatable {
    public static let prefix = "ast."
    public static let master = "ast.enabled"
    public static let regionEnabled = "ast.regionEnabled"
    public static let regionCode = "ast.regionCode"
    public static let downloadsEnabled = "ast.downloadsEnabled"
    public static let noWatermark = "ast.noWatermark"
    public static let askQuality = "ast.askQuality"
    public static let quality = "ast.quality"
    public static let savePhotos = "ast.savePhotos"
    public static let saveFiles = "ast.saveFiles"
    public static let metadata = "ast.metadata"
    public static let logoStamp = "ast.logoStamp"
    public static let concurrent = "ast.concurrent"
    public static let fab = "ast.fab"
    public static let favatar = "ast.entryAvatar"
    public static let fgestures = "ast.gestures"
    public static let fquick = "ast.quickSheet"
    public static let fabEdge = "ast.fabEdge"
    public static let fabY = "ast.fabY"
    public static let tickersOverlay = "ast.tickersOverlay"
    public static let tickerPlacement = "ast.tickerPlacement"
    public static let lowPowerPause = "ast.lowPowerPause"
    public static let safeModeForced = "ast.safeModeForced"
    public static let starts = "ast.starts"
    public static let extraBundles = "ast.extraBundles"
    public static let feedSpeed = "ast.feedSpeed"
    public static let hideAds = "ast.hideAds"
    public static let cleanFeed = "ast.cleanFeed"
    public static let invisible = "ast.invisible"
    public static let noTelemetry = "ast.noTelemetry"
    public static let noUpdates = "ast.noUpdates"
    public static let avatarHQ = "ast.avatarHQ"

    public static let standardBundles = ["com.zhiliaoapp.musically", "com.ss.iphone.ugc.Ame", "com.zhiliaoapp.musically.tiktok", "com.astolfotok.tiktok"]
    public static let defaultRegionCode = "RU"
    public static let minimumTouches = 0, maximumTouches = 20
    public static let minimumSpeed = 0.2, maximumSpeed = 3.0
    public static let queueLimit = 3
    public static let bulkLimit = 200

    public static var defaults: [String: Any] {
        [master: true, regionEnabled: true, regionCode: defaultRegionCode,
         downloadsEnabled: true, noWatermark: true, askQuality: false, quality: 0,
         savePhotos: true, saveFiles: true, metadata: false, logoStamp: false, concurrent: 2,
         fab: true, favatar: true, fgestures: true, fquick: true, fabEdge: 1, fabY: 0.62,
         tickersOverlay: true, tickerPlacement: 0, lowPowerPause: true, safeModeForced: false,
         starts: 0, extraBundles: [], feedSpeed: 1.0, hideAds: false, cleanFeed: false,
         invisible: false, noTelemetry: false, noUpdates: false, avatarHQ: true]
    }
    public static var keys: [String] { defaults.keys.sorted() }
    public static func isOurs(_ key: String) -> Bool { key.hasPrefix(prefix) }
    public static func bundleAllowed(_ bundleID: String?, extra: [String]) -> Bool {
        guard let id = bundleID, !id.isEmpty else { return false }
        let allowed = standardBundles + extra.filter { !$0.isEmpty }
        // Sideloadly's automatic bundle ID appends ".<TeamID>" to the IPA bundle ID.
        return allowed.contains { id == $0 || id.hasPrefix($0 + ".") }
    }
    public static func clampQuality(_ q: Int) -> Int { Preferences.qualities.contains(q) ? q : 0 }
    public static func clampConcurrent(_ n: Int) -> Int { min(queueLimit, max(1, n)) }
    public static func clampSpeed(_ s: Double) -> Double { s.isFinite ? min(maximumSpeed, max(minimumSpeed, s)) : 1.0 }
}
