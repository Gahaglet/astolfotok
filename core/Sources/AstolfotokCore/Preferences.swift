import Foundation

extension Comparable {
    func clamped(_ a: Self,_ b: Self) -> Self { min(b,max(a,self)) }
}
enum Flag: String, Codable, CaseIterable {
    case clean,autoplay,autoNext,loop,hideLiked,hideSeen,resume,profileChip,titles,markSeen
    case haptics,mascotSound,react,energy,pauseIdle,keepHistory,metadata,reminder,biometrics
    case savePhotos,accentFromPhoto,roundFont,fab,logoStamp,safeMode,gestures,showKeyboard
    var initial:Bool {
        [.autoplay,.resume,.profileChip,.titles,.markSeen,.haptics,.react,.energy,.keepHistory,.roundFont,.fab,.gestures].contains(self)
    }
    var section:Int {
        switch self {
        case .clean,.autoplay,.autoNext,.loop,.hideLiked,.hideSeen,.resume,.profileChip,.titles,.markSeen: return 0
        case .mascotSound,.react,.energy,.pauseIdle,.showKeyboard: return 1
        case .keepHistory,.reminder,.biometrics,.safeMode: return 2
        case .savePhotos,.metadata,.logoStamp: return 3
        default:return 4
        }
    }
    var risk:Bool { [.biometrics,.savePhotos,.keepHistory,.metadata].contains(self) }
}
struct Look: Codable, Equatable {
    var seed=MonetPalette.presets[0],scheme=0,contrast=0,radius=1.0,rounded=true
    var likeHex="",buttonHex="",tabHex=""
    static let grays=["#383838","#5E5E5E","#808080","#989898","#AEAEAE","#C7C7C7","#D1D1D1"]
    static func custom(_ value:String)->String {
        let trimmed=value.trimmingCharacters(in:.whitespacesAndNewlines)
        let c=trimmed.hasPrefix("#") ? String(trimmed.dropFirst()):trimmed
        if c.utf8.count != 6 || !c.allSatisfy({$0.isASCII && $0.isHexDigit}){return ""}
        return "#"+c.uppercased()
    }
    mutating func setAll(_ hex:String){let v=Self.custom(hex);likeHex=v;buttonHex=v;tabHex=v}
    mutating func validate() {
        likeHex=Self.custom(likeHex);buttonHex=Self.custom(buttonHex);tabHex=Self.custom(tabHex)
        seed=Ink(hex:seed).hex;scheme=scheme.clamped(0,3);contrast=contrast.clamped(0,2)
        radius=radius.isFinite ? radius.clamped(0.5,1.5) : 1
    }
}
enum Heading:Int,Codable { case right,left,bounce,random }
enum Act:String,Codable,CaseIterable { case run,wave,jump,sit,sleep,heart,dance
    var frames:Int { switch self {case .run:return 8;case .dance:return 6;default:return 4} }
}
struct TickerOptions: Codable, Equatable {
    var count=3, size=55, speed=1.0, opacity=100, direction=3, behavior=0, placement=0, idleAfter=60
    mutating func adjust(){
        count=count.clamped(0,20);size=size.clamped(24,96)
        speed=speed.isFinite ? speed.clamped(0.2,3) : 1;opacity=opacity.clamped(20,100)
        direction=direction.clamped(0,3);behavior=behavior.clamped(0,5)
        placement=placement.clamped(0,3);idleAfter=idleAfter.clamped(10,300)
    }
    mutating func preset(_ i:Int) {
        switch i {
        case 0:count=10;speed=1.68;behavior=0;direction=3;size=47;placement=0
        case 1:count=2;speed=0.56;behavior=1;direction=0;size=58;placement=0
        default:count=0
        }
    }
}
struct Preferences: Codable,Equatable {
    static let rates=[0.5,0.75,1,1.25,1.5,2,3]
    static let qualities=[0,1080,720,480]
    static let regions=["AUTO","RU","KZ","BY","UA","US","TR","DE","PL","AE","KR","JP","FR","BR","CA"]
    var version=2, onboarding=true, language=0, look=Look(), ticks=TickerOptions()
    var rate=1.0, autoSeconds=9, reminderMinutes=30, concurrent=2, bulk=30, quality=0
    var flags=Dictionary(uniqueKeysWithValues:Flag.allCases.map{($0.rawValue,$0.initial)})
    var favorites=Set<String>(),blocked="",region="AUTO",pats=0
    subscript(_ f:Flag)->Bool {
        get { flags[f.rawValue] ?? f.initial }
        set { flags[f.rawValue]=newValue }
    }
    mutating func check(){
        version=2;language=language.clamped(0,2);look.validate();ticks.adjust()
        if !Self.rates.contains(rate){ rate=1 }
        if !Self.qualities.contains(quality){quality=0}
        if !Self.regions.contains(region){region="AUTO"}
        autoSeconds=autoSeconds.clamped(3,30);concurrent=concurrent.clamped(1,3)
        reminderMinutes=reminderMinutes.clamped(5,180);bulk=bulk.clamped(1,200)
        pats=pats.clamped(0,1_000_000_000);blocked=String(blocked.prefix(2000))
        flags=flags.filter{Flag(rawValue:$0.key) != nil}
        favorites=favorites.intersection(Flag.allCases.map(\.rawValue))
        if self[.safeMode] { self[.autoNext]=false; self[.autoplay]=false;self[.logoStamp]=false;self[.accentFromPhoto]=false;ticks.count=0 }
    }
    func encode() throws ->Data {
        let enc=JSONEncoder(); enc.outputFormatting=[.prettyPrinted,.sortedKeys]
        return try enc.encode(self)
    }
    // Merge known keys so an older schema inherits every new default.
    static func parse(_ data:Data)->Preferences? {
        guard data.count<=100000, var input=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],
            let v=input["version"] as? Int, (1...2).contains(v),
            let base=try? Preferences().encode(),
            let defaults=(try? JSONSerialization.jsonObject(with:base)) as? [String:Any] else{return nil}
        if v==1 {
            if let seed=input["seed"] as? String { input["look"]=["seed":seed] }
            if let amount=input["tickerCount"] as? Int { input["ticks"]=["count":amount] }
        }
        func merge(_ a:[String:Any],_ b:[String:Any])->[String:Any]{
            var output=a
            for (key,value) in b where a.keys.contains(key){
                if let before=a[key] as? [String:Any],let child=value as? [String:Any] { output[key]=merge(before,child) }
                else { output[key]=value }
            }
            return output
        }
        guard let bytes=try? JSONSerialization.data(withJSONObject:merge(defaults,input)),
            var p=try? JSONDecoder().decode(Preferences.self,from:bytes) else{return nil}
        p.check();return p
    }
    static func load(_ data:Data)->Preferences { parse(data) ?? Preferences() }
    func permitted(_ text:String)->Bool {
        let words=blocked.components(separatedBy:CharacterSet(charactersIn:",\n;")).map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}
        return !words.contains{!$0.isEmpty && text.localizedCaseInsensitiveContains($0)}
    }
    func features(_ search:String,filter:Int,strings:(Flag)->String)->[Flag] {
        Flag.allCases.filter{f in
            let matches=search.isEmpty || strings(f).localizedCaseInsensitiveContains(search)
            return matches && (filter==0 || filter==1 && self[f] || filter==2 && !self[f] || filter==3 && favorites.contains(f.rawValue))
        }
    }
}

struct TimeStats:Codable,Equatable {
    var day="",seconds=0,swipes=0,snoozeUntil=0
    mutating func record(_ date:String,seconds delta:Int=0,view:Bool=false) {
        if day != date { self=TimeStats(day:date) }
        seconds += delta.clamped(0,86400)
        if view {swipes += 1}
    }
    func needsBreak(minutes:Int)->Bool { seconds>=max(minutes*60,snoozeUntil) }
    mutating func later(){snoozeUntil=seconds+300}
}
