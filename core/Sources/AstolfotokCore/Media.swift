import Foundation

enum MediaKind:String,Codable,CaseIterable {case video,photo,avatar,sticker,mine,audio}
struct Medium:Codable,Identifiable,Equatable {
    var id=UUID()
    var filename:String,kind:MediaKind,author:String,caption:String
    var date=Date(),bytes:Int64=0,quality=0,favorite=false,seen=false
    var duration=0.0,position=0.0,source:String?=nil
    var folder:String { switch kind {case .avatar:return "Avatars";case .mine:return "Stickers/My";case .sticker:return "Stickers";default:return "Downloads"} }
    var description:String { "@"+author+" · "+caption }
    var postText:String { ["@"+author+":",caption,source ?? ""].filter{!$0.isEmpty}.joined(separator:" ") }
    var isMovie:Bool {kind == .video || kind == .audio}
    var isImage:Bool {!isMovie}
}
struct Rung:Equatable {
    let url:URL,height:Int,bitrate:Int
    func bytes(_ seconds:Double)->Int64 {
        guard seconds.isFinite,seconds>0,bitrate>0 else {return 0}
        return Int64(min(1e14,seconds*Double(bitrate)/8))
    }
}
enum MediaRules {
    static let video=["mp4","m4v","mov"]
    static let images=["png","jpg","jpeg","gif","heic","webp"]
    static let audio=["m4a","wav","mp3","aac"]
    static func classify(_ ext:String)->MediaKind? {
        let v=ext.lowercased()
        return video.contains(v) ? .video:images.contains(v) ? .photo:audio.contains(v) ? .audio:nil
    }
    static func clean(_ name:String)->String {
        let safe=String(name.prefix(55).map{ $0.isLetter || $0.isNumber || "-_".contains($0) ? $0 : "_" })
        let chunks=safe.split(separator:"_").joined(separator:"_")
        return chunks.isEmpty ? "local" : chunks
    }
    static func filename(author:String,day:String,id:String,ext:String)->String {
        "@"+clean(author)+"_"+clean(day)+"_"+clean(id)+"."+clean(ext.lowercased())
    }
    static func best(_ options:[Rung],at height:Int)->Rung? {
        let sorted=options.filter{$0.height>0}.sorted {a,b in a.height==b.height ? a.bitrate>b.bitrate:a.height>b.height}
        if height==0 {return sorted.first}
        return sorted.first{$0.height<=height} ?? sorted.last
    }
    static func originals(_ items:[Rung],limit:Int)->[Rung]{
        var seen=Set<URL>()
        return Array(items.filter{seen.insert($0.url).inserted}.prefix(limit.clamped(1,200)))
    }
    static func direct(_ raw:String)->URL? {
        guard raw.count<2048,let url=URL(string:raw.trimmingCharacters(in:.whitespacesAndNewlines)),
            url.scheme?.lowercased()=="https",let host=url.host?.lowercased(),host.contains("."),
            url.port==nil || url.port==443,url.user==nil,url.password==nil,!host.hasSuffix(".local"),
            !host.allSatisfy({$0.isNumber || $0=="."}),!host.contains(":"),
            let kind=classify(url.pathExtension),kind != .audio else{return nil}
        return url
    }
    static func canonical(_ url:URL)->String {
        guard var c=URLComponents(url:url,resolvingAgainstBaseURL:false) else{return ""}
        c.query=nil;c.fragment=nil;c.user=nil;c.password=nil
        return c.string ?? ""
    }
    static func stickerFormat(ext:String,header:Data)->String? {
        if header.starts(with:[137,80,78,71,13,10,26,10]) {return "png"}
        if header.starts(with:Data("GIF8".utf8)) {return "gif"}
        if header.count>=12 && header.starts(with:Data("RIFF".utf8)) && header.dropFirst(8).starts(with:Data("WEBP".utf8)){
            return header.range(of:Data("ANIM".utf8)) != nil ? "animated webp":"webp"
        }
        return nil
    }
}
enum JobState:String,Codable {case queued,running,paused,done,failed,cancelled}
struct Job:Equatable,Identifiable {
    var id=UUID()
    var url:URL,kind:MediaKind
    var state=JobState.queued
    var received:Int64=0,expected:Int64=0,rate=0.0
    var progress:Double {state == .done ? 1:expected>0 ? (Double(received)/Double(expected)).clamped(0,1):0}
    var eta:Int? { rate>0 && expected>received ? Int(min(1e8,ceil(Double(expected-received)/rate))) : nil }
}
struct DownloadQueue {
    var items=[Job]()
    var active:Int {items.filter{$0.state == .running}.count}
    static let reserve:Int64=32*1024*1024
    @discardableResult mutating func add(_ url:URL,kind:MediaKind,estimate:Int64=0)->Bool {
        guard !items.contains(where:{$0.url==url && $0.state != .cancelled && $0.state != .failed}) else{return false}
        items.append(Job(url:url,kind:kind,expected:max(0,estimate)));return true
    }
    mutating func run(limit:Int,space:Int64)->[Job] {
        var free=max(0,space)-Self.reserve,slots=limit.clamped(1,3)-active
        var started=[Job]()
        for j in items where j.state == .running { free=max(0,free-max(0,j.expected-j.received)) }
        for i in items.indices where items[i].state == .queued && slots>0 {
            let size=max(1,items[i].expected-items[i].received)
            if free<size {items[i].state = .failed;continue}
            items[i].state = .running;free-=size;slots-=1;started.append(items[i])
        }
        return started
    }
    mutating func update(_ id:UUID,bytes:Int64,total:Int64,seconds:Double) {
        guard let i=items.firstIndex(where:{$0.id==id}), items[i].state == .running else{return}
        items[i].received=max(0,bytes);items[i].expected=max(0,total)
        items[i].rate=seconds>0 ? Double(max(0,bytes))/seconds:0
    }
    @discardableResult mutating func change(_ id:UUID,to next:JobState)->Bool {
        guard let i=items.firstIndex(where:{$0.id==id}) else{return false}
        let current=items[i].state
        switch (current,next) {
        case (.running,.done),(.running,.failed),(.running,.paused),(.queued,.paused),
              (.paused,.queued),(.running,.cancelled),(.queued,.cancelled),(.paused,.cancelled),(.failed,.cancelled):break
        case (.failed,.queued),(.cancelled,.queued):items[i].received=0;items[i].rate=0
        default:return false
        }
        items[i].state=next;return true
    }
    mutating func clear(){items.removeAll{$0.state == .done || $0.state == .cancelled || $0.state == .failed}}
}
