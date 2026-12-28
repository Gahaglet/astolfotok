import SwiftUI
import LocalAuthentication
import AVFoundation
import UniformTypeIdentifiers
import Photos

enum Page:Int,CaseIterable {
    case home,features,downloads,accounts,style,tickers,collection,about,feed,settings,history,tiktok
    var symbol:String {["house.fill","switch.2","arrow.down.circle.fill","person.2.fill","paintpalette.fill","sparkles","square.grid.2x2.fill","info.circle.fill","play.fill","gearshape.fill","clock.arrow.circlepath","globe.americas.fill"][rawValue]}
}
enum FileAction { case files,avatar,sticker,mine,config,theme,archive,seed }
enum Dialog:Identifiable {
    case edit(Profile),exportCards,importCards(Data),download,share([URL]),inspect(Medium),qr(String)
    var id:String {
        switch self{
        case .edit(let p):return p.id.uuidString
        case .exportCards:return "export"
        case .importCards:return "import"
        case .download:return "download"
        case .share:return "share"
        case .inspect(let m):return m.id.uuidString
        case .qr:return "qr"
        }
    }
}
enum Confirm {case delete(Set<UUID>),removeProfile(UUID),reset,breakTime,replace(AccountStore),clearSeen}
struct Note:Equatable {let id=UUID();var text:String}
final class Studio:ObservableObject {
    @Published var conf:Preferences {
        didSet{
            if oldValue.look != conf.look { refreshPalette() }
            persistSoon()
        }
    }
    @Published var palette=MonetPalette()
    @Published var profiles=AccountStore()
    @Published var media=[Medium]()
    @Published var usage=TimeStats()
    @Published var page=Page.home
    @Published var previous=Page.home
    @Published var dialog:Dialog?
    @Published var confirm:Confirm?
    @Published var toast:Note?
    @Published var menu=false
    @Published var showPicker=false
    @Published var unlocked=false {didSet{if loaded{refreshPalette()}}}
    @Published var query=""
    @Published var activeID:UUID?
    @Published var burst=0
    @Published var busy=false
    @Published var filter=0
    @Published var collectionTab=0
    @Published var action=FileAction.files
    @Published var queue=DownloadQueue()
    @Published var playTime=0.0
    var demo:String?
    var saveTask:DispatchWorkItem?
    var systemDark=false
    var authorized=true
    var loaded=false
    var accent:Ink?
    var temporaryURL:URL?
    lazy var transfers=Transfers(owner:self)
    let colorSource=ColorSampler()
    private var effect:AVAudioPlayer?
    var english:Bool {conf.language==2 || conf.language==0 && !(Locale.preferredLanguages.first ?? "ru").hasPrefix("ru")}
    func t(_ ru:String,_ en:String)->String {english ? en:ru}
    var landing:Page {
        #if AST_TWEAK
        return .tiktok
        #else
        return .home
        #endif
    }
    var hostNote:String {
        #if AST_TWEAK
        return t("Твик подключён к TikTok. Настройки региона, загрузок и твика применяются внутри TikTok, а медиатека и профили хранятся в контейнере TikTok.","The tweak is attached to TikTok. Region, download and tweak settings apply inside TikTok, while the library and profiles live in TikTok's container.")
        #else
        return t("Личная медиатека с локальными профилями. Приложение не имеет доступа к сессиям TikTok.","A personal library with local profiles. The app cannot access your TikTok sessions.")
        #endif
    }
    var person:String { (unlocked ? profiles.active?.nickname:nil) ?? t("Гость","Guest") }
    var available:[Medium] {
        media.filter{item in
            (item.kind == .video || item.kind == .photo || item.kind == .audio) &&
            conf.permitted(item.description) &&
            (!conf[.hideLiked] || !item.favorite || item.id==activeID) &&
            (!conf[.hideSeen] || !item.seen || item.id==activeID)
        }
    }
    var active:Medium? {if let id=activeID,let item=available.first(where:{$0.id==id}){return item};return available.first}
    var scheme:ColorScheme? {switch conf.look.scheme{case 1:return .light;case 2,3:return .dark;default:return nil}}
    init() {
        let args=ProcessInfo.processInfo.arguments
        var screen:String?
        
        #if targetEnvironment(simulator)
        if let n=args.firstIndex(of:"-screen"),n+1<args.count {screen=args[n+1]}
        #endif
        demo=screen
        var settings=screen==nil ? Files.loadPrefs():Preferences()
        if screen != nil{
            if screen=="gray" || screen=="gray_feed" {settings.look.setAll("#808080");settings.look.seed="#808080"}
            settings.onboarding=screen=="onboarding";settings.language=1
            settings.look.scheme=["design_dark","feed","ticker_on_feed","sheet"].contains(screen!) ? 2:1
        }else{
            // The profile lock is local to this installation. A theme or editable
            // preferences file must not disable it.
            if let locked=UserDefaults.standard.object(forKey:Files.profileLockKey) as? Bool {
                settings[.biometrics]=locked
            } else {
                UserDefaults.standard.set(settings[.biometrics],forKey:Files.profileLockKey)
            }
            #if AST_TWEAK
            // Crash guard lives in the tweak constructor: two starts without a
            // clean session turn safe mode on for the next launch.
            if UserDefaults.standard.bool(forKey:Files.forceSafeKey) {settings[.safeMode]=true}
            #else
            let attempts=UserDefaults.standard.integer(forKey:Files.startsKey)
            if attempts>=2 {settings[.safeMode]=true}
            UserDefaults.standard.set(attempts+1,forKey:Files.startsKey)
            #endif
        }
        settings.check()
        conf=settings
        do{try Files.prepare()}catch{authorized=false}
        if let screen=screen {
            switch screen {
            case "features":page = .features
            case "design_light","design_dark","gray":page = .style
            case "tickers":page = .tickers
            case "accounts":page = .accounts
            case "downloads":page = .downloads
            case "stickers":page = .collection
            case "about":page = .about
            case "feed","ticker_on_feed","gray_feed","sheet":page = .feed;menu=screen=="sheet"
            case "settings":page = .settings
            case "tiktok":page = .tiktok
            default:page = .home
            }
            profiles.save(Profile(nickname:"kamensk_09",region:"RU",tag:"Личный",note:"Городские зарисовки",color:"#ED6D9A"))
            profiles.save(Profile(nickname:"lilac.mov",region:"KZ",tag:"Монтаж",note:"Для видео и проб цвета",color:"#9476EC"))
            profiles.save(Profile(nickname:"mint_park",region:"AUTO",tag:"Дневник",color:"#45AD9B"))
            usage=TimeStats(day:Files.today,seconds:734,swipes:18)
            unlocked=true
        } else {
            do{profiles=try CardFiles.load()}catch{authorized=false;StudioLog.add(.protectedData)}
            unlocked = !settings[.biometrics]
            let list=Files.read(Files.catalog,type:[Medium].self) ?? []
            media=list.filter(Files.valid)
            usage=Files.read(Files.stats,type:TimeStats.self) ?? TimeStats()
            usage.record(Files.today)
            if settings[.resume],let raw=UserDefaults.standard.string(forKey:Files.currentKey) {activeID=UUID(uuidString:raw)}
            StudioLog.add(.opened)
            #if AST_TWEAK
            page = landing
            #endif
        }
        refreshPalette();loaded=true
        if let u=Files.resource("pat","wav"){effect=try? AVAudioPlayer(contentsOf:u)}
        #if !AST_TWEAK
        if screen==nil {
            DispatchQueue.main.asyncAfter(deadline:.now()+4){UserDefaults.standard.set(0,forKey:Files.startsKey)}
        }
        #endif
    }
    func activate(_ dark:Bool){
        systemDark=dark;refreshPalette()
    }
    func refreshPalette(){
        let look=conf.look
        let photo=unlocked && conf[.accentFromPhoto] ? profiles.active?.photo:nil
        let source=photo.flatMap{ id in media.first{$0.id==id && $0.isImage} }.flatMap{colorSource.pick(Files.path($0))}
        let palette=MonetPalette(seed:source?.hex ?? look.seed,dark:look.scheme==2 || look.scheme==0 && systemDark,amoled:look.scheme==3,contrast:look.contrast)
        if self.palette != palette {self.palette=palette}
    }
    func preset(_ i:Int){
        conf.look.seed=MonetPalette.presets[i];conf[.accentFromPhoto]=false
        if i==4 || i==5 {conf.look.scheme=2}
        if demo==nil {StudioLog.add(.theme)}
    }
    func persistSoon(){
        guard loaded,demo==nil else{return}
        saveTask?.cancel()
        let task=DispatchWorkItem{[weak self] in self?.flush()}
        saveTask=task
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45,execute:task)
    }
    func flush(){
        guard loaded,demo==nil else{return}
        saveTask?.cancel();saveTask=nil
        do{
            try Files.prefs(conf)
            try SafeFiles.save(JSONEncoder().encode(usage),to:Files.stats)
            if conf[.resume] {UserDefaults.standard.set(activeID?.uuidString,forKey:Files.currentKey)}
            else{UserDefaults.standard.removeObject(forKey:Files.currentKey)}
            NotificationCenter.default.post(name:Notification.Name("ASTPreferencesChanged"),object:nil)
            #if AST_TWEAK
            ASTTickerRefresh()
            #endif
        }catch{StudioLog.add(.resourceError);notify(t("Ошибка записи","Could not save"))}
    }
    func saveCatalog(){
        guard demo==nil else{return}
        do {try SafeFiles.save(JSONEncoder().encode(media),to:Files.catalog,backup:true)}
        catch{StudioLog.add(.resourceError);notify(t("Не удалось сохранить список","Could not save library"))}
    }
    func setProfiles(_ cards:AccountStore){
        guard authorized,unlocked else{return}
        do{
            if demo==nil {try CardFiles.write(cards);StudioLog.add(.profileChanged)}
            profiles=cards;refreshPalette()
        }catch{notify(t("Не удалось сохранить карточки","Could not save profile cards"))}
    }
    func choose(_ id:UUID){var p=profiles;if p.choose(id){setProfiles(p);touch()}}
    func previousProfile(){var p=profiles;if p.back(){setProfiles(p);touch()}}
    func openProfiles(_ enabling:Bool=false){
        let la=LAContext()
        la.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:t("Локальные профили Astolfotok","Local Astolfotok profiles")){ [weak self] ok,_ in
            DispatchQueue.main.async {
                guard let self=self else{return}
                if ok {
                    self.unlocked=true
                    if enabling{
                        self.conf[.biometrics].toggle()
                        if self.demo==nil {UserDefaults.standard.set(self.conf[.biometrics],forKey:Files.profileLockKey)}
                        self.flush()
                    }
                }
                else {self.notify(self.t("Доступ не подтверждён","Access not confirmed"))}
            }
        }
    }
    func changeFlag(_ f:Flag){
        if f == .biometrics {openProfiles(true);return}
        conf[f].toggle()
        if f == .accentFromPhoto {refreshPalette()}
        if f == .safeMode && conf[f] {var copy=conf;copy.check();conf=copy}
        if f == .loop && conf[f] {conf[.autoNext]=false}
        if f == .autoNext && conf[f] {conf[.loop]=false}
        if f == .keepHistory && !conf[f] {clearSeen()}
        touch()
    }
    func touch(){if conf[.haptics]{UIImpactFeedbackGenerator(style:.light).impactOccurred()}}
    func pat(_ count:Int=1){conf.pats+=count;touch();if conf[.mascotSound]{effect?.currentTime=0;effect?.play()}}
    func cheer(){burst+=1;pat(conf.ticks.count)}
    func notify(_ message:String){
        let n=Note(text:message);toast=n
        DispatchQueue.main.asyncAfter(deadline:.now()+2.8){[weak self] in if self?.toast?.id==n.id{self?.toast=nil}}
    }
    func go(_ target:Page){
        menu=false;query="";touch()
        withAnimation(.spring(response:0.36,dampingFraction:0.87)){
            if page != target && (page.rawValue<5 || page == .tiktok) {previous=page}
            page=target
        }
    }
    func updateMedia(_ id:UUID,_ body:(inout Medium)->Void){
        if let i=media.firstIndex(where:{$0.id==id}){body(&media[i]);saveCatalog()}
    }
    func favorite(_ m:Medium){updateMedia(m.id){$0.favorite.toggle()};if conf[.react]{burst+=1};touch()}
    func viewed(_ item:Medium?){
        usage.record(Files.today,view:true)
        if let item=item {activeID=item.id;if conf[.keepHistory]{updateMedia(item.id){$0.seen=true}}}
        persistSoon()
    }
    func clearSeen(){for n in media.indices{media[n].seen=false;media[n].position=0};saveCatalog()}
    func shift(_ by:Int){
        let list=available
        guard !list.isEmpty else{return}
        let current=list.firstIndex{$0.id==activeID} ?? 0
        activeID=list[(current+by+list.count)%list.count].id
    }
    func chooseMedia(_ m:Medium){activeID=m.id;go(.feed)}
    func remove(_ ids:Set<UUID>){
        let old=media
        if demo==nil {
            for m in old where ids.contains(m.id) && Files.valid(m){
                let file=Files.path(m)
                do{try Files.manager.removeItem(at:file)}catch{notify(t("Файл занят","File unavailable"));continue}
                try? Files.manager.removeItem(at:file.appendingPathExtension("json"))
                media.removeAll{$0.id==m.id}
            }
        }else{media.removeAll{ids.contains($0.id)}}
        saveCatalog()
    }
    func present(_ item:Dialog){
        if dialog==nil {dialog=item;return}
        dialog=nil;DispatchQueue.main.asyncAfter(deadline:.now()+0.42){self.dialog=item}
    }
}
final class ColorSampler {
    var cache:[URL:Ink]=[:]
    func pick(_ file:URL)->Ink?{
        if let ink=cache[file]{return ink}
        guard let src=CGImageSourceCreateWithURL(file as CFURL,nil),
              let image=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:56] as CFDictionary) else{return nil}
        var bytes=[UInt8](repeating:0,count:32*32*4)
        bytes.withUnsafeMutableBytes{ptr in
            let cg=CGContext(data:ptr.baseAddress,width:32,height:32,bitsPerComponent:8,bytesPerRow:128,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
            cg?.draw(image,in:CGRect(x:0,y:0,width:32,height:32))
        }
        var votes=[Int:Int]()
        for n in stride(from:0,to:bytes.count,by:4) where bytes[n+3]>215{
            let a=Int(bytes[n]),b=Int(bytes[n+1]),c=Int(bytes[n+2])
            let key=(a & 224)*65536+(b & 224)*256+(c & 224)+0x101010
            votes[key,default:0]+=1+(max(a,b,c)-min(a,b,c))/8
        }
        guard let best=votes.max(by:{$0.value<$1.value})?.key else{return nil}
        let ink=Ink(best);cache[file]=ink;return ink
    }
}
