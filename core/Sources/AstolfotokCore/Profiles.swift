import Foundation
import CryptoKit
import CommonCrypto

enum VaultError: Error {case invalid,weakPassword,encryption}
struct Profile:Identifiable,Equatable,Codable {
    var id=UUID()
    var nickname:String
    var region="AUTO",tag="",note="",date=Date(),color="#F48FB1"
    var photo:UUID?=nil
}
struct AccountStore:Codable,Equatable {
    private(set) var profiles:[Profile]=[]
    private(set) var selected:UUID?,previous:UUID?
    var active:Profile? {profiles.first{$0.id==selected}}
    var isValid:Bool {
        profiles.count<=100 && Set(profiles.map(\.id)).count==profiles.count &&
        (profiles.isEmpty ? selected==nil:active != nil) &&
        (previous==nil || profiles.contains{$0.id==previous}) &&
        profiles.allSatisfy{!$0.nickname.isEmpty && $0.nickname.count<=45 && $0.tag.count<=40 && $0.note.count<=800 && Preferences.regions.contains($0.region)}
    }
    @discardableResult mutating func save(_ item:Profile)->Bool {
        var p=item
        p.nickname=String(p.nickname.trimmingCharacters(in:CharacterSet(charactersIn:" @\n\t")).prefix(45))
        guard !p.nickname.isEmpty else{return false}
        p.note=String(p.note.prefix(800));p.tag=String(p.tag.prefix(40))
        p.color=Ink(hex:p.color).hex
        if !Preferences.regions.contains(p.region){ p.region="AUTO" }
        if let n=profiles.firstIndex(where:{$0.id==p.id}) {profiles[n]=p}
        else {
            guard profiles.count<100 else{return false}
            profiles.append(p)
            if selected==nil {selected=p.id}
        }
        return true
    }
    @discardableResult mutating func choose(_ id:UUID)->Bool {
        guard id != selected,profiles.contains(where:{$0.id==id}) else{return false}
        previous=selected;selected=id;return true
    }
    @discardableResult mutating func back()->Bool {
        guard let id=previous else{return false};return choose(id)
    }
    @discardableResult mutating func remove(_ id:UUID)->Bool {
        guard profiles.count>1,let i=profiles.firstIndex(where:{$0.id==id}) else{return false}
        profiles.remove(at:i)
        if previous==id { previous=nil }
        if selected==id {selected=previous ?? profiles.first?.id;previous=nil}
        return true
    }
}

// ASTF v1 contains profile cards only. The password never leaves the device.
struct VaultBox:Codable {
    let version:Int, salt:Data, nonce:Data, payload:Data, tag:Data
    static let context=Data("ASTF.profile-cards.v1".utf8)
    private static func derive(_ secret:String,salt:Data)throws->SymmetricKey{
        guard (8...1024).contains(secret.utf8.count),salt.count==16 else{throw VaultError.weakPassword}
        var key=Data(count:32)
        defer { key.resetBytes(in:0..<32) }
        let status=key.withUnsafeMutableBytes{(output:UnsafeMutableRawBufferPointer)->Int32 in
            salt.withUnsafeBytes{ (s:UnsafeRawBufferPointer)->Int32 in
                secret.withCString {password in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),password,secret.utf8.count,
                        s.bindMemory(to:UInt8.self).baseAddress,salt.count,CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        600_000,output.bindMemory(to:UInt8.self).baseAddress,32)
                }
            }
        }
        guard status==kCCSuccess else{throw VaultError.encryption}
        return SymmetricKey(data:key)
    }
    static func pack(_ list:AccountStore,password:String)throws->Data {
        guard list.isValid else{throw VaultError.invalid}
        let salt=SymmetricKey(size:.bits128).withUnsafeBytes{Data($0)}
        let sealed=try AES.GCM.seal(JSONEncoder().encode(list),using:derive(password,salt:salt),authenticating:context)
        return try JSONEncoder().encode(VaultBox(version:1,salt:salt,nonce:sealed.nonce.withUnsafeBytes{Data($0)},payload:sealed.ciphertext,tag:sealed.tag))
    }
    static func read(_ bytes:Data,password:String)throws->AccountStore {
        guard bytes.count<2_000_000 else{throw VaultError.invalid}
        let box=try JSONDecoder().decode(Self.self,from:bytes)
        guard box.version==1,box.salt.count==16,box.nonce.count==12,box.tag.count==16 else{throw VaultError.invalid}
        let data=try AES.GCM.open(AES.GCM.SealedBox(nonce:AES.GCM.Nonce(data:box.nonce),ciphertext:box.payload,tag:box.tag),using:derive(password,salt:box.salt),authenticating:context)
        let list=try JSONDecoder().decode(AccountStore.self,from:data)
        guard list.isValid else{throw VaultError.invalid}
        return list
    }
}

enum SafeFiles {
    static func rotate(_ file:URL,max copies:Int=5)throws {
        let fm=FileManager.default
        if !fm.fileExists(atPath:file.path){return}
        let count=copies.clamped(1,9)
        for i in stride(from:count,through:1,by:-1) {
            let from=i==1 ? file:file.appendingPathExtension("bak\(i-1)")
            let to=file.appendingPathExtension("bak\(i)")
            if fm.fileExists(atPath:from.path) {
                if fm.fileExists(atPath:to.path){try fm.removeItem(at:to)}
                if i==1 {try fm.copyItem(at:from,to:to)}else{try fm.moveItem(at:from,to:to)}
            }
        }
    }
    static func save(_ data:Data,to file:URL,backup:Bool=false)throws {
        if backup {try rotate(file)}
        #if os(iOS)
        try data.write(to:file,options:[.atomic,.completeFileProtection])
        #else
        try data.write(to:file,options:.atomic)
        #endif
    }
}
