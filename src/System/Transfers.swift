import Foundation
import UIKit
import Photos
import AVFoundation
import UniformTypeIdentifiers
import ImageIO

final class Transfers:NSObject,URLSessionDownloadDelegate,@unchecked Sendable {
    weak var owner:Studio?
    private var running=[UUID:URLSessionDownloadTask]()
    private var started=[UUID:Date]()
    private lazy var session:URLSession={
        let options=URLSessionConfiguration.ephemeral
        options.httpCookieStorage=nil;options.httpShouldSetCookies=false;options.urlCredentialStorage=nil
        options.timeoutIntervalForRequest=35;options.timeoutIntervalForResource=1200
        return URLSession(configuration:options,delegate:self,delegateQueue:.main)
    }()
    init(owner:Studio){ self.owner=owner }
    private func key(_ task:URLSessionTask)->UUID?{task.taskDescription.flatMap(UUID.init(uuidString:))}
    func begin(_ lines:String,kind:MediaKind){
        guard let s=owner else{return}
        var n=0
        for line in lines.split(whereSeparator:\.isNewline).prefix(s.conf.bulk){
            guard let u=MediaRules.direct(String(line)),let type=MediaRules.classify(u.pathExtension) else{continue}
            let src=MediaRules.canonical(u)
            if s.media.contains(where:{$0.source==src}){continue}
            if s.queue.add(u,kind:type == .video ? .video:kind){n+=1}
        }
        s.notify(n==0 ? s.t("Нужна новая прямая HTTPS-ссылка","Add a new direct HTTPS URL"):s.t("В очереди","Queued")+" · \(n)")
        pump()
    }
    func pump(){
        guard let s=owner else{return}
        let jobs=s.queue.run(limit:s.conf.concurrent,space:Files.capacity)
        for j in jobs {
            if let task=running[j.id] {task.resume();continue}
            let task=session.downloadTask(with:j.url)
            task.taskDescription=j.id.uuidString;started[j.id]=Date()
            running[j.id]=task;task.resume()
        }
    }
    func set(_ job:Job,_ state:JobState){
        guard let s=owner,s.queue.change(job.id,to:state) else{return}
        if state == .cancelled {
            let item=running.removeValue(forKey:job.id)
            item?.cancel();started[job.id]=nil
        }
        if state == .paused{running[job.id]?.suspend()}
        pump()
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void) {
        guard let url=request.url,MediaRules.direct(url.absoluteString) != nil else{completionHandler(nil);return}
        completionHandler(request)
    }
    func urlSession(_ session:URLSession,downloadTask task:URLSessionDownloadTask,didWriteData bytesWritten:Int64,totalBytesWritten current:Int64,totalBytesExpectedToWrite total:Int64) {
        guard let s=owner,let id=key(task),running[id]===task else{return}
        if max(total,current)>768*1024*1024 || max(0,total-current)+DownloadQueue.reserve>Files.capacity {
            task.cancel();return
        }
        let seconds=Date().timeIntervalSince(started[id] ?? Date())
        s.queue.update(id,bytes:current,total:total,seconds:seconds)
    }
    func urlSession(_ session:URLSession,downloadTask task:URLSessionDownloadTask,didFinishDownloadingTo location:URL){
        guard let s=owner,let id=key(task),running[id]===task,
              let item=s.queue.items.first(where:{$0.id==id}) else{return}
        let ok=(task.response as? HTTPURLResponse).map{(200..<300).contains($0.statusCode)} ?? false
        let ext=item.url.pathExtension.lowercased()
        let copy=Files.manager.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
        var success=false
        if ok {
            do {
                try Files.manager.moveItem(at:location,to:copy)
                defer{try? Files.manager.removeItem(at:copy)}
                try s.ingest(copy,kind:item.kind,remote:MediaRules.canonical(item.url))
                success=true
            }catch{success=false}
        }
        running[id]=nil;started[id]=nil
        s.queue.change(id,to:success ? .done:.failed)
        if !success{StudioLog.add(.transferFailed);s.notify(s.t("Сервер не вернул медиафайл","No media file received"))}
        pump()
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,didCompleteWithError failure:Error?){
        guard failure != nil,let s=owner,let id=key(task),running[id]===task else{return}
        running[id]=nil;started[id]=nil;s.queue.change(id,to:.failed);StudioLog.add(.transferFailed);pump()
    }
}

extension Studio {
    var types:[UTType]{
        switch action {
        case .config,.theme:return [.json]
        case .archive:return [.data]
        case .files:return [.image,.movie,.audio]
        default:return [.image]
        }
    }
    func pick(_ type:FileAction){
        action=type;menu=false;showPicker=true
    }
    func importItems(_ result:Result<[URL],Error>){
        guard let urls=try? result.get(),!urls.isEmpty else{return}
        let how=action
        var bad=0,ok=0
        for url in urls.prefix(conf.bulk){
            let scope=url.startAccessingSecurityScopedResource()
            defer {if scope{url.stopAccessingSecurityScopedResource()}}
            do{
                switch how{
                case .config:
                    guard var p=Files.data(url,max:100000).flatMap(Preferences.parse) else{throw VaultError.invalid}
                    p.onboarding=false;p[.biometrics]=conf[.biometrics];conf=p;refreshPalette()
                case .theme:
                    guard let d=Files.data(url,max:8192) else{throw VaultError.invalid}
                    var l=try JSONDecoder().decode(Look.self,from:d);l.validate();conf.look=l
                    conf[.roundFont]=l.rounded;conf[.accentFromPhoto]=false;refreshPalette()
                case .seed:
                    guard let ink=colorSource.pick(url) else{throw VaultError.invalid}
                    conf[.accentFromPhoto]=false;conf.look.seed=ink.hex;refreshPalette()
                case .archive:
                    guard unlocked,let data=Files.data(url) else{throw VaultError.invalid}
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.32){self.present(.importCards(data))};return
                default:
                    let kind:MediaKind=how == .avatar ? .avatar:how == .mine ? .mine:how == .sticker ? .sticker:.photo
                    try ingest(url,kind:kind)
                }
                ok+=1
            }catch{bad+=1}
        }
        notify(t("Добавлено","Added")+" · \(ok)"+(bad>0 ? t("   Пропущено ","   Skipped ")+String(bad):""))
    }
    func openFile(_ file:URL){
        guard file.isFileURL else{return}
        if file.pathExtension.lowercased()=="astf" && !unlocked { go(.accounts);return }
        action=file.pathExtension.lowercased()=="astf" ? .archive:.files
        importItems(.success([file]))
        if action == .files {go(.downloads)}
    }
    func ingest(_ file:URL,kind:MediaKind,remote:String?=nil,customTitle:String?=nil)throws{
        let ext=file.pathExtension.lowercased()
        guard file.isFileURL, let type=MediaRules.classify(ext),
              let size=try file.resourceValues(forKeys:[.fileSizeKey]).fileSize,size>0,
              Int64(size)<Files.capacity-DownloadQueue.reserve else{throw VaultError.invalid}
        var mediaKind=type == .photo ? kind:type
        if type == .photo && mediaKind == .video { mediaKind = .photo }
        let rawName=customTitle ?? file.deletingPathExtension().lastPathComponent
        var item=Medium(filename:"",kind:mediaKind,author:person,caption:String(rawName.prefix(100)))
        item.bytes=Int64(size);item.source=remote
        if type == .photo{
            guard let source=CGImageSourceCreateWithURL(file as CFURL,nil),CGImageSourceGetCount(source)>0,
                  let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
                  let w=props[kCGImagePropertyPixelWidth] as? Int,let h=props[kCGImagePropertyPixelHeight] as? Int,
                  w>0,h>0,w<=20000,h<=20000,w*h<=90000000 else{throw VaultError.invalid}
            item.quality=max(w,h)
        }else{
            let asset=AVURLAsset(url:file)
            guard asset.isPlayable else{throw VaultError.invalid}
            let duration=asset.duration.seconds
            if duration.isFinite {item.duration=max(0,duration)}
            if type == .video{
                guard let track=asset.tracks(withMediaType:.video).first else{throw VaultError.invalid}
                item.quality=Int(min(track.naturalSize.width,track.naturalSize.height))
            }
        }
        item.filename=MediaRules.filename(author:person,day:Files.today,id:String(item.id.uuidString.prefix(12)),ext:ext)
        let dest=Files.path(item)
        try Files.manager.copyItem(at:file,to:dest)
        if conf[.metadata] {try? SafeFiles.save(JSONEncoder().encode(item),to:dest.appendingPathExtension("json"))}
        if !conf[.keepHistory]{item.seen=false}
        media.insert(item,at:0);saveCatalog();StudioLog.add(.imported)
        if conf[.savePhotos] && type != .audio {savePhoto(item)}
    }
    func share(_ name:String,_ data:Data){
        do {let file=try Files.export(name,data);present(.share([file]));StudioLog.add(.exported)}
        catch{notify(t("Не удалось записать файл","Unable to write file"))}
    }
    func shareSettings(theme:Bool){
        var look=conf.look;look.rounded=conf[.roundFont]
        guard let data=try? (theme ? JSONEncoder().encode(look):conf.encode()) else{return}
        share(theme ? "Astolfotok-theme.json":"Astolfotok-settings.json",data)
    }
    func savePhoto(_ m:Medium){
        guard m.kind != .audio,Files.valid(m) else{return}
        let file=Files.path(m)
        PHPhotoLibrary.requestAuthorization(for:.addOnly){status in
            guard status == .authorized || status == .limited else{
                DispatchQueue.main.async {self.notify(self.t("Доступ к Фото закрыт. Файл в медиатеке","Photos unavailable. Saved in library"))};return
            }
            PHPhotoLibrary.shared().performChanges({
                if m.kind == .video{PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL:file)}
                else {PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL:file)}
            }){ok,_ in DispatchQueue.main.async{self.notify(ok ? self.t("Сохранено в Фото","Saved to Photos"):self.t("Файл остался в медиатеке","Kept in library"))}}
        }
    }
    func zip(_ ids:Set<UUID>){
        let files=media.filter{ids.contains($0.id) && Files.valid($0)}.map(Files.path)
        guard !files.isEmpty else{return}
        busy=true
        DispatchQueue.global(qos:.userInitiated).async{
            let url=Files.user.appendingPathComponent("Exports/Astolfotok.zip")
            let ok=(try? StoredZip.make(files,target:url)) != nil
            DispatchQueue.main.async {self.busy=false;if ok{self.present(.share([url]))}else{self.notify(self.t("Архив не записан. Лимит 100 МБ","Archive failed. Limit 100 MB"))}}
        }
    }
}
