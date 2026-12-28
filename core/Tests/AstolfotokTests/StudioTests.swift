import XCTest
@testable import AstolfotokCore

final class StudioTests:XCTestCase {
    var count=0,bad=0
    func expect(_ ok:Bool,_ what:String="condition",file:StaticString=#filePath,line:UInt=#line){
        count+=1
        if !ok { bad+=1;XCTFail(what,file:file,line:line) }
    }
    func testStudio()throws {
        defer{print("TOTAL: \(count), PASS: \(count-bad), FAIL: \(bad)")}
        palettes()
        try preferences()
        try profiles()
        animation()
        media()
        regionsAndDownloads()
    }
    func palettes(){
        expect(Ink(hex:"bad")==Ink(0xF48FB1));expect(Ink(hex:"#ffb100").argb==0xffffb100)
        expect(Ink(0).ratio(Ink(0xffffff))==21)
        for seed in MonetPalette.presets {
            for mode in 0...2 { for contrast in 0...2 {
                let p=MonetPalette(seed:seed,dark:mode>0,amoled:mode==2,contrast:contrast)
                expect(p==MonetPalette(seed:seed,dark:mode>0,amoled:mode==2,contrast:contrast),"determinism")
                expect(p.colors.count==ToneRole.allCases.count,"complete palette")
                for (a,b) in MonetPalette.textPairs {
                    expect(p[a].ratio(p[b])>=4.5,"WCAG \(seed) \(a) / \(b) \(p[a].ratio(p[b]))")
                }
                if mode==2 {expect(p[.background].hex=="#000000")}
            }}
            let p=MonetPalette(seed:seed)
            for family in Swatch.allCases {
                let tones=(0...100).map{p.tone(family,$0).luminance}
                expect(zip(tones,tones.dropFirst()).allSatisfy{$0.1>=$0.0},"tone \(seed) \(family)")
            }
        }
    }
    func preferences()throws {
        var p=Preferences()
        var project=URL(fileURLWithPath:#filePath)
        for _ in 0..<4{project.deleteLastPathComponent()}
        for suffix in ["Gray","Gray-likes"] {
            let path=project.appendingPathComponent("Docs/Themes/Astolfotok-\(suffix).json")
            let bytes=try Data(contentsOf:path)
            var style=try JSONDecoder().decode(Look.self,from:bytes)
            style.validate()
            expect(style.likeHex=="#808080","gray heart from shipped preset")
            expect(style.seed==(suffix=="Gray" ? "#808080":"#F48FB1"))
            expect(style.buttonHex==(suffix=="Gray" ? "#808080":""))
            expect(style.tabHex==(suffix=="Gray" ? "#808080":""))
            var imported=Preferences()
            imported.look=style
            let reopened=Preferences.load(try imported.encode())
            expect(reopened.look==style,"shipped preset survives reload")
        }
        for gray in Look.grays {
            p.look.setAll(gray)
            let saved=Preferences.load(try p.encode())
            expect(saved.look.likeHex==gray && saved.look.buttonHex==gray && saved.look.tabHex==gray,"chosen gray persists unchanged")
            let ink=Ink(hex:gray)
            expect(ink.r==ink.g && ink.g==ink.b && ink.ratio(ink.readable)>=4.5)
        }
        p.look.setAll("aabbcc");p.look.likeHex="#808080"
        expect(p.look.likeHex=="#808080" && p.look.tabHex=="#AABBCC")
        p.look.setAll("oops");expect(p.look==Look())
        expect(Look.custom("f3f")=="")
        expect(Look.custom("  #808080 \n")=="#808080")
        expect(Look.custom("\ta0B9cf\n")=="#A0B9CF")
        expect(Look.custom("１２３４５６")=="")
        expect(Look.custom("ABCDEF00")=="")
        expect(Look.custom("#8F80zz")=="")
        expect(p.ticks.count==3);expect(!p[.clean]);expect(p[.react])
        expect(Preferences.load(Data("??".utf8))==p)
        expect(Preferences.parse(Data("{}".utf8))==nil)
        let old=Preferences.load(Data(##"{"version":1,"seed":"#aabbcc","tickerCount":9}"##.utf8))
        expect(old.look.seed=="#AABBCC" && old.ticks.count==9 && old.version==2)
        p.flags["unknown"]=false;p.ticks.count=23;p.ticks.size=130;p.ticks.speed=9;p.ticks.opacity=10
        p.concurrent=0;p.bulk=800;p.rate=87;p.region="XXX";p.look.seed="NO";p.check()
        expect(p.ticks.count==20 && p.ticks.speed==3 && p.ticks.size==96 && p.ticks.opacity==20)
        expect(p.concurrent==1 && p.bulk==200 && p.rate==1 && p.region=="AUTO")
        expect(p.flags["unknown"]==nil && p.look.seed=="#F48FB1")
        p.favorites.insert("clean");p.blocked="Зима, Night"
        expect(p.features("CLe",filter:3){$0.rawValue} == [.clean])
        expect(p.features("",filter:1){$0.rawValue}.count+p.features("",filter:2){$0.rawValue}.count==Flag.allCases.count)
        expect(!p.permitted("ЗИМА!") && !p.permitted("night-city") && p.permitted("spring"))
        expect(Preferences.load(try p.encode())==p)
        p[.safeMode]=true;p.check();expect(!p[.autoplay] && p.ticks.count==0)
        var s=TimeStats()
        s.record("28",seconds:1800,view:true);expect(s.needsBreak(minutes:30));s.later()
        expect(!s.needsBreak(minutes:30));s.record("28",seconds:300);expect(s.needsBreak(minutes:30))
        s.record("29");expect(s.seconds==0 && s.swipes==0)
    }
    func profiles()throws {
        var a=AccountStore()
        expect(a.isValid && !a.back())
        expect(!a.save(Profile(nickname:" @ ")))
        let one=Profile(nickname:"@First"),two=Profile(nickname:"Two",note:"example")
        expect(a.save(one) && a.nicknameForTests=="First");expect(!a.remove(one.id));expect(a.save(two))
        expect(a.choose(two.id) && a.previous==one.id);expect(a.back() && a.selected==one.id)
        let pass="Autumn.4618"
        let envelope=try VaultBox.pack(a,password:pass)
        expect(try VaultBox.read(envelope,password:pass)==a)
        expect((try? VaultBox.read(envelope,password:"bad-pass"))==nil)
        expect((try? VaultBox.pack(a,password:"X"))==nil)
        expect(a.remove(two.id) && !a.remove(one.id) && a.previous==nil)
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:folder)}
        let file=folder.appendingPathComponent("records")
        for i in 0...7 {try SafeFiles.save(Data([UInt8(i)]),to:file,backup:true)}
        for i in 1...5 {expect(try Data(contentsOf:file.appendingPathExtension("bak\(i)"))==Data([UInt8(7-i)]))}
        expect(!FileManager.default.fileExists(atPath:file.appendingPathExtension("bak6").path))
        expect(StoredZip.crc(Data("123456789".utf8))==0xcbf43926)
        let archive=folder.appendingPathComponent("media.zip")
        try StoredZip.make([file,file.appendingPathExtension("bak1")],target:archive)
        let zipData=try Data(contentsOf:archive)
        expect(zipData.starts(with:[80,75,3,4]))
        let process=Process();process.executableURL=URL(fileURLWithPath:"/usr/bin/unzip")
        process.arguments=["-tq",archive.path];try process.run();process.waitUntilExit()
        expect(process.terminationStatus==0)
    }
    func animation(){
        var e=TickerEngine(),t=TickerOptions()
        for i in 0...20 {
            t.count=i
            e.advance(dt:0.01,width:320,options:t);expect(e.sprites.count==i)
        }
        var copy=e;var safe=true
        for i in 0..<200000{
            if i%5000==0 {t.direction=(i/5000)%4;t.behavior=(i/10000)%6}
            if i%1901==0 {e.petAll();copy.petAll()}
            let w=i%1500>751 ? 809.0:321.0
            e.advance(dt:1.0/60,width:w,options:t);copy.advance(dt:1.0/60,width:w,options:t)
            for a in e.sprites where !a.x.isFinite || a.x < -48.1 || a.x>w+48.1 || !a.y.isFinite || a.frame>=a.act.frames {safe=false}
        }
        expect(safe,"ticker bounds");expect(copy==e);e.pat(0);expect(e.sprites[0].act == .heart)
        t.preset(0);expect(t.count==10);t.preset(1);expect(t.count==2)
        t.preset(2);e.advance(dt:0.1,width:390,options:t);expect(e.sprites.isEmpty)
        expect(Act.allCases.map(\.frames).reduce(0,+)==34)
    }
    func media(){
        let url=URL(string:"https://cdn.example.org/item.mp4?part=23")!
        expect(MediaRules.direct(url.absoluteString)==url)
        for bad in ["http://a.b/clip.mov","file:///tmp/x.png","https://u@a.b/x.png","https://127.0.0.1/x.png","https://a.b/x.html","https://a.b/x.mp3"] {expect(MediaRules.direct(bad)==nil)}
        expect(MediaRules.canonical(url)=="https://cdn.example.org/item.mp4")
        expect(MediaRules.clean("../../name:*/a")=="name_a")
        let m=[480,720,1080,2160].map{Rung(url:url,height:$0,bitrate:80000)}
        for (height,result) in [(0,2160),(800,720),(360,480),(1080,1080)] {expect(MediaRules.best(m,at:height)?.height==result)}
        expect(m[0].bytes(10)==100000);expect(MediaRules.originals(m,limit:10).count==1)
        expect(MediaRules.stickerFormat(ext:"gif",header:Data("GIF89a".utf8))=="gif")
        expect(MediaRules.stickerFormat(ext:"webp",header:Data("RIFF----WEBPANIM".utf8))=="animated webp")
        var q=DownloadQueue()
        for i in 0...5 {expect(q.add(url.appendingPathComponent(String(i)),kind:.video,estimate:100))}
        expect(!q.add(url.appendingPathComponent("0"),kind:.video))
        let ready=q.run(limit:2,space:50000000)
        expect(ready.map(\.id)==Array(q.items.prefix(2)).map(\.id));expect(q.active==2)
        let id=ready[0].id
        q.update(id,bytes:40,total:100,seconds:2);expect(q.items[0].eta==3 && q.items[0].progress==0.4)
        expect(q.change(id,to:.paused) && q.change(id,to:.queued))
        expect(q.run(limit:2,space:50000000).first?.id==id)
        expect(q.change(id,to:.failed) && q.change(id,to:.queued))
        expect(q.change(id,to:.cancelled));expect(!q.change(id,to:.done))
        expect(q.change(ready[1].id,to:.done));expect(q.items[1].progress==1)
        q.clear();expect(q.items.count==4)
        expect(q.run(limit:3,space:2).isEmpty && q.items.allSatisfy{$0.state == .failed})
    }
}
private extension AccountStore { var nicknameForTests:String? {active?.nickname} }
