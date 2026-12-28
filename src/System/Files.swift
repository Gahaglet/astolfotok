import Foundation
import UIKit
import Security
import CryptoKit
import ImageIO
import Darwin

// A C function pointer is a single 8-byte address, safe to hand to dladdr.
// A Swift closure value is two words and unsafeBitCast to UnsafeRawPointer traps.
private func astFilesAnchor() {}

enum Files {
    static let manager=FileManager.default
    static let user=manager.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("Astolfotok",isDirectory:true)
    static let secure=manager.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Astolfotok",isDirectory:true)
    static let cards=secure.appendingPathComponent("Accounts/cards.data")
    static let config=user.appendingPathComponent("config.json")
    static let logFile=user.appendingPathComponent("Logs/astolfotok.log")
    static let catalog=secure.appendingPathComponent("Media.json")
    static let stats=secure.appendingPathComponent("Today.json")
    static let prefsKey="ast.preferences"
    static let profileLockKey="ast.profileLock"
    static let startsKey="ast.starts"
    static let currentKey="ast.current"
    static let forceSafeKey="ast.safeModeForced"
    static let imageHash="9e3560a4c1568f097dbaf67495898b7910a90080b7d890518d31bf2e55e41035"
    // Inside the Astolfotok app the resources sit in the main bundle. Inside the
    // tweak they live in Astolfotok.bundle next to the dylib or in a deb location.
    static let bundleURL:URL?={
        var list=[URL]()
        if let u=Bundle.main.url(forResource:"Astolfotok",withExtension:"bundle"){list.append(u)}
        if let r=Bundle.main.resourceURL {
            list.append(r.appendingPathComponent("Astolfotok.bundle"))
            list.append(r.appendingPathComponent("Library/Application Support/Astolfotok/Astolfotok.bundle"))
        }
        var info=Dl_info()
        let anchor:@convention(c)()->Void=astFilesAnchor
        if dladdr(unsafeBitCast(anchor,to:UnsafeRawPointer.self),&info) != 0,let name=info.dli_fname {
            list.append(URL(fileURLWithPath:String(cString:name)).deletingLastPathComponent().appendingPathComponent("Astolfotok.bundle"))
        }
        for base in ["/var/jb/Library/Application Support/Astolfotok","/Library/Application Support/Astolfotok"] {
            list.append(URL(fileURLWithPath:base).appendingPathComponent("Astolfotok.bundle"))
        }
        return list.first{manager.fileExists(atPath:$0.path)}
    }()
    static func resource(_ name:String,_ ext:String)->URL?{
        if let b=bundleURL {
            if let u=Bundle(url:b)?.url(forResource:name,withExtension:ext){return u}
            let direct=b.appendingPathComponent("\(name).\(ext)")
            if manager.fileExists(atPath:direct.path){return direct}
        }
        return Bundle.main.url(forResource:name,withExtension:ext)
    }
    static let atlasImage:UIImage?={
        guard let u=resource("astolfo-atlas","png") else{return nil}
        return UIImage(contentsOfFile:u.path)
    }()
    static let mascotURL=resource("astolfo","webp")
    static let mascot:UIImage={
        guard let u=mascotURL,let src=CGImageSourceCreateWithURL(u as CFURL,nil),
              let image=CGImageSourceCreateImageAtIndex(src,0,nil) else {
            return atlasImage ?? UIImage()
        }
        return UIImage(cgImage:image)
    }()
    static func imageOK()->Bool {
        guard let url=mascotURL,let bytes=try? Data(contentsOf:url) else{return false}
        let hash=SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()
        return hash==imageHash && mascot.size.width==640
    }
    static let date:DateFormatter={
        let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.dateFormat="yyyy-MM-dd";return f
    }()
    static var today:String { date.string(from:Date()) }
    static func prepare()throws {
        for sub in ["Downloads","Avatars","Stickers/My","Logs","Themes","Exports"]{
            try manager.createDirectory(at:user.appendingPathComponent(sub),withIntermediateDirectories:true)
        }
        try manager.createDirectory(at:secure.appendingPathComponent("Accounts"),withIntermediateDirectories:true,
                                    attributes:[.protectionKey:FileProtectionType.complete])
    }
    static var capacity:Int64 {
        let v=try? user.resourceValues(forKeys:[.volumeAvailableCapacityForImportantUsageKey,.volumeAvailableCapacityKey])
        return v?.volumeAvailableCapacityForImportantUsage ?? Int64(v?.volumeAvailableCapacity ?? 0)
    }
    static func data(_ file:URL,max:Int=2000000)->Data? {
        guard let size=try? file.resourceValues(forKeys:[.fileSizeKey]).fileSize,size<=max else{return nil}
        return try? Data(contentsOf:file)
    }
    static func read<T:Decodable>(_ url:URL,type:T.Type)->T?{
        for u in [url,url.appendingPathExtension("bak1")]{
            if let bytes=data(u,max:16000000),let decoded=try? JSONDecoder().decode(type,from:bytes){return decoded}
        }
        return nil
    }
    static func loadPrefs()->Preferences {
        let raw=[data(config),data(config.appendingPathExtension("bak1")),UserDefaults.standard.data(forKey:prefsKey),UserDefaults.standard.data(forKey:"studio.preferences")]
        return raw.compactMap{$0}.compactMap(Preferences.parse).first ?? Preferences()
    }
    static func prefs(_ settings:Preferences)throws{
        let d=try settings.encode()
        if let source=data(config),Preferences.parse(source) != nil {try SafeFiles.rotate(config,max:1)}
        try SafeFiles.save(d,to:config);UserDefaults.standard.set(d,forKey:prefsKey)
    }
    static func path(_ media:Medium)->URL {
        user.appendingPathComponent(media.folder).appendingPathComponent((media.filename as NSString).lastPathComponent)
    }
    static func valid(_ media:Medium)->Bool {
        let f=media.filename
        return !f.hasPrefix(".") && f.utf8.count<256 && (f as NSString).lastPathComponent==f && MediaRules.classify((f as NSString).pathExtension) != nil && manager.fileExists(atPath:path(media).path)
    }
    static func export(_ name:String,_ data:Data)throws->URL{
        let url=user.appendingPathComponent("Exports").appendingPathComponent(name)
        try SafeFiles.save(data,to:url);return url
    }
    static func verify() -> [Bool] {
        let flag=secure.appendingPathComponent("test-"+UUID().uuidString)
        let bytes=Data([82,85])
        var fileOK=false
        do {try prepare();try SafeFiles.save(bytes,to:flag);fileOK=data(flag)==bytes;try manager.removeItem(at:flag)}catch{fileOK=false}
        let p=MonetPalette(),q=MonetPalette(dark:true)
        var engine=TickerEngine()
        for _ in 0..<90{engine.advance(dt:1.0/60,width:390,options:TickerOptions())}
        let prefsOK=(try? Preferences().encode()).flatMap(Preferences.parse) != nil
        return [imageOK(),fileOK,prefsOK,p[.primary].ratio(p[.onPrimary])>=4.5 && p[.background] != q[.background],engine.sprites.count==3,resource("astolfo-atlas","png") != nil]
    }
}

// One app-owned random encryption key. The only namespace used here is ru.astolfotok.app.
enum CardFiles {
    static func key(create:Bool)throws->SymmetricKey{
        let query:[String:Any]=[kSecClass as String:kSecClassGenericPassword,
                                kSecAttrService as String:"ru.astolfotok.app",
                                kSecAttrAccount as String:"local-profile-cards-v1"]
        var lookup=query;lookup[kSecReturnData as String]=true
        var item:CFTypeRef?
        let status=SecItemCopyMatching(lookup as CFDictionary,&item)
        if status==errSecSuccess,let d=item as? Data,d.count==32 {return SymmetricKey(data:d)}
        guard status==errSecItemNotFound && create else{throw VaultError.encryption}
        var save=query
        let key=SymmetricKey(size:.bits256)
        save[kSecValueData as String]=key.withUnsafeBytes{Data($0)}
        save[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(save as CFDictionary,nil)==errSecSuccess else{throw VaultError.encryption}
        return key
    }
    static func load()throws->AccountStore {
        let urls=[Files.cards]+(1...5).map{Files.cards.appendingPathExtension("bak\($0)")}
        let existing=urls.filter{Files.manager.fileExists(atPath:$0.path)}
        if existing.isEmpty {return AccountStore()}
        let k=try key(create:false)
        for file in existing {
            guard let bytes=Files.data(file),
                  let data=try? AES.GCM.open(AES.GCM.SealedBox(combined:bytes),using:k),
                  let list=try? JSONDecoder().decode(AccountStore.self,from:data),list.isValid else{continue}
            return list
        }
        throw VaultError.invalid
    }
    static func write(_ value:AccountStore)throws {
        guard value.isValid,let data=try AES.GCM.seal(JSONEncoder().encode(value),using:key(create:true)).combined else{throw VaultError.encryption}
        try SafeFiles.save(data,to:Files.cards,backup:true)
    }
}

enum StudioEvent:String {case opened,configured,imported,exported,profileChanged,theme,verified,resourceError,unreadable,invalidInput,transferFailed,reset,protectedData}
enum StudioLog{
    static func add(_ event:StudioEvent){
        let now=ISO8601DateFormatter().string(from:Date())
        let row=Data("\(now)  \(event.rawValue)\n".utf8)
        let loc=Files.logFile
        do {
            if let size=try? loc.resourceValues(forKeys:[.fileSizeKey]).fileSize,size>=1_048_576 {
                try SafeFiles.rotate(loc,max:2);try SafeFiles.save(row,to:loc)
            } else if Files.manager.fileExists(atPath:loc.path) {
                let handle=try FileHandle(forWritingTo:loc)
                defer{try? handle.close()}
                try handle.seekToEnd();try handle.write(contentsOf:row)
            } else {try SafeFiles.save(row,to:loc)}
        }catch{}
    }
    static var lines:[String] {
        let data=Files.data(Files.logFile) ?? Data()
        return String(decoding:data,as:UTF8.self).split(separator:"\n").suffix(200).reversed().map(String.init)
    }
}
