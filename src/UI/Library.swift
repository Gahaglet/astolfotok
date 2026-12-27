import SwiftUI
import UIKit
import ImageIO

struct Thumbnail:View{
    @EnvironmentObject var s:Studio
    var item:Medium
    var dimension:CGFloat=57
    @State var image:UIImage?
    var body:some View {
        ZStack{
            s.c(.tertiaryContainer)
            if let img=image{Image(uiImage:img).resizable().scaledToFill().frame(width:dimension,height:dimension).clipped()}
            else{Image(systemName:item.kind == .audio ? "waveform":"photo").font(.title2).foregroundColor(s.c(.onTertiaryContainer))}
        }.frame(width:dimension,height:dimension)
            .clipShape(RoundedRectangle(cornerRadius:s.radius(15),style:.continuous))
            .task(id:item.id) {
                let current=item
                let loaded=await Task.detached(priority:.utility){ArtCache.image(current)}.value
                if !Task.isCancelled {image=loaded}
            }
    }
}
struct LibraryRow:View{
    @EnvironmentObject var s:Studio
    var item:Medium
    var body:some View{
        HStack(spacing:11){
            Button{if [.video,.photo,.audio].contains(item.kind){s.chooseMedia(item)}else{s.present(.inspect(item))}}label:{
                HStack(spacing:12){
                    Thumbnail(item:item)
                    VStack(alignment:.leading,spacing:4){
                        Text(item.caption).font(s.font(15,.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        Text((item.duration>0 ? s.duration(item.duration)+" · ":"")+s.count(item.bytes)).font(s.font(13)).foregroundColor(s.muted)
                        if s.conf[.markSeen] && item.seen {Label(s.t("Просмотрено","Viewed"),systemImage:"checkmark").font(s.font(11,.medium)).foregroundColor(s.c(.primary))}
                    }
                    Spacer(minLength:0)
                }.foregroundColor(s.foreground).contentShape(Rectangle())
            }.buttonStyle(PulseStyle())
            Button{s.favorite(item)}label:{HeartBadge(selected:item.favorite,size:20).frame(width:36,height:38)}
                .buttonStyle(PulseStyle())
            Menu{
                Button(s.t("Открыть","Details")){s.present(.inspect(item))}
                Button(s.t("Поделиться","Share")){s.export(item)}
                if item.kind != .audio{Button(s.t("В Фото","Save to Photos")){s.savePhoto(item)}}
                if item.kind == .video {Button(s.t("Экспорт звука","Export audio")){s.export(item,audio:true)}}
                Button(s.t("Скопировать подпись","Copy caption")){s.copy(item.postText)}
                Button(role:.destructive){s.confirm = .delete([item.id])}label:{Text(s.t("Удалить","Delete"))}
            }label:{Image(systemName:"ellipsis").frame(width:31,height:42).foregroundColor(s.foreground)}
        }
    }
}
struct JobView:View {
    @EnvironmentObject var s:Studio
    var job:Job
    var body:some View{
        VStack(alignment:.leading,spacing:5){
            HStack{
                VStack(alignment:.leading){
                    Text(job.url.lastPathComponent).font(s.font(14,.semibold)).lineLimit(1)
                    Text(s.stateName(job.state)+" · "+s.count(job.received)).font(s.font(12)).foregroundColor(s.muted)
                }
                Spacer()
                if job.state == .running || job.state == .queued{
                    Orb("pause.fill",s.t("Пауза","Pause")){s.transfers.set(job,.paused)}
                }else if job.state != .done{
                    Orb("arrow.clockwise",s.t("Повторить","Retry")){s.transfers.set(job,.queued)}
                }
                if ![JobState.done,.cancelled].contains(job.state){Orb("xmark",s.t("Отмена","Cancel")){s.transfers.set(job,.cancelled)}}
            }
            if job.expected==0 && job.state == .running {ProgressView().tint(s.buttonColor)}
            else{ProgressView(value:job.progress).tint(s.buttonColor)}
            if job.state == .running{
                Text(s.count(Int64(max(0,job.rate)))+s.t("/с","/s")+(job.eta.map{" · \($0) "+s.t("сек.","sec")} ?? "")).font(s.font(12))
            }
        }
    }
}
struct DownloadsPage:View{
    @EnvironmentObject var s:Studio
    @State var options=false
    var items:[Medium] {s.media.filter{[MediaKind.photo,.video,.audio].contains($0.kind) && (s.query.isEmpty || $0.description.localizedCaseInsensitiveContains(s.query))}}
    var body:some View{
        Tile(.primaryContainer){
            HStack {
                VStack(alignment:.leading,spacing:5){
                    Text(s.count(s.media.reduce(Int64(0)){$0+$1.bytes})).font(s.font(30,.bold))
                    Text(s.t("На устройстве","On this device")+" · \(s.media.count)").font(s.font(14))
                }.foregroundColor(s.c(.onPrimaryContainer))
                Spacer()
                Orb("slider.horizontal.3",s.t("Параметры","Options"),on:options){withAnimation{options.toggle()}}
            }
            HStack{
                Press(s.t("Из Файлов","Files"),"folder.badge.plus"){s.pick(.files)}
                Press(s.t("По ссылке","From URL"),"link",.raised){s.present(.download)}
            }
        }
        if options {FileSettings()}
        if !s.queue.items.isEmpty{
            Tile{
                HStack{Text(s.t("Очередь","Queue")).font(s.font(18,.bold))
                    Spacer();Button(s.t("Очистить","Clear")){s.queue.clear()}}
                ForEach(s.queue.items){JobView(job:$0)}
            }
        }
        if !s.media.isEmpty{SearchBox(hint:s.t("Найти в медиатеке","Search library"))}
        if items.isEmpty{
            EmptyHint(title:s.t("Файлов пока нет","No files yet"),text:s.t("Добавьте свои фото, ролики и звук через «Из Файлов».","Use Files to add photos, videos and audio."))
        }else{
            Tile(.surfaceContainerLow,spacing:12,space:14){
                ForEach(items){m in
                    if m.id != items.first?.id{Divider()}
                    LibraryRow(item:m)
                }
            }
        }
        Press(s.t("Стикеры и аватарки","Stickers & avatars"),"square.grid.2x2",.tonal){s.go(.collection)}
    }
}
struct FileSettings:View{
    @EnvironmentObject var s:Studio
    var body:some View {
        Tile{
            Text(s.t("Качество экспортируемого видео","Video export size")).font(s.font(16,.bold))
            Tags(labels:[s.t("Исходное","Original"),"1080","720","480"],selected:Preferences.qualities.firstIndex(of:s.conf.quality) ?? 0){s.conf.quality=Preferences.qualities[$0]}
            FeatureSwitch(.metadata)
            FeatureSwitch(.logoStamp)
            FeatureSwitch(.savePhotos)
            Meter(s.t("Параллельные загрузки","Simultaneous transfers"),Double(s.conf.concurrent),1...3){s.conf.concurrent=Int($0);s.transfers.pump()}
            Meter(s.t("Файлов за раз","Batch limit"),Double(s.conf.bulk),1...200){s.conf.bulk=Int($0)}
            Text(s.t("Доступно","Free")+" · "+s.count(Files.capacity)).foregroundColor(s.muted).font(s.font(13))
            if let path=Files.user.path.addingPercentEncoding(withAllowedCharacters:.urlPathAllowed),let u=URL(string:"shareddocuments://"+path){
                Button(s.t("Открыть папку","Open folder")){
                    UIApplication.shared.open(u){ok in
                        if !ok{DispatchQueue.main.async{s.notify(s.t("Файлы → На iPhone → Astolfotok","Files → On My iPhone → Astolfotok"))}}
                    }
                }
            }
        }
    }
}
struct DownloadForm:View{
    @EnvironmentObject var s:Studio
    @State var lines=""
    @State var mode=0
    var body:some View{
        VStack(alignment:.leading,spacing:15){
            Text(s.t("Добавить по ссылке","Import from URL")).font(s.font(26,.bold))
            Text(s.t("Укажите прямые HTTPS-ссылки на фото и видео, которые вам разрешено скачивать. По одной на строку. Ссылки на страницы соцсетей не подходят.","Enter direct HTTPS links to photos and videos you may download, one per line. Social post pages are not direct files.")).font(s.font(15)).foregroundColor(s.muted)
            TextEditor(text:$lines).textInputAutocapitalization(.never).disableAutocorrection(true)
                .font(.system(size:14,design:.monospaced)).frame(height:146).padding(10)
                .background(s.c(.surfaceContainerLowest),in:RoundedRectangle(cornerRadius:16))
            Tags(labels:s.english ? ["Media","Stickers","Avatars"]:["Медиа","Стикеры","Аватарки"],selected:mode){mode=$0}
            let count=min(lines.split(whereSeparator:\.isNewline).filter{MediaRules.direct(String($0)) != nil}.count,s.conf.bulk)
            Press(s.t("Добавить в очередь","Queue files")+"  ·  \(count)","arrow.down.circle"){
                s.transfers.begin(lines,kind:[MediaKind.photo,.sticker,.avatar][mode]);s.dialog=nil
            }.disabled(count==0).opacity(count==0 ? 0.47:1)
        }
    }
}
struct CollectionPage:View{
    @EnvironmentObject var s:Studio
    @State var chosen=Set<UUID>()
    @State var picking=false
    @State var liked=false
    var group:MediaKind{[.sticker,.avatar,.mine][s.collectionTab]}
    var matches:[Medium]{s.media.filter{$0.kind==group && (!liked || $0.favorite) && (s.query.isEmpty || $0.description.localizedCaseInsensitiveContains(s.query))}}
    var body:some View{
        Tags(labels:s.english ? ["Stickers","Avatars","My own"]:["Стикеры","Аватарки","Мои"],selected:s.collectionTab){i in s.collectionTab=i;chosen=[];picking=false}
        SearchBox(hint:s.t("Найти в коллекции","Search collection"))
        HStack{
            Press(s.t("Добавить","Import"),"plus",.filled,small:true){s.pick([FileAction.sticker,.avatar,.mine][s.collectionTab])}
            Spacer()
            Orb(liked ? "heart.fill":"heart",s.t("Избранное","Favorites"),on:liked){liked.toggle()}
            Orb("checkmark.circle",s.t("Выбрать","Select"),on:picking){picking.toggle();chosen=[]}
        }
        HStack{
            Mark("\(matches.count) · "+s.count(matches.reduce(Int64(0)){$0+$1.bytes}))
            if let top=Dictionary(grouping:matches,by:{$0.author}).max(by:{$0.value.count<$1.value.count})?.key {Mark("@"+top,false)}
        }
        if picking {
            HStack {
                Text("\(chosen.count)").font(s.font(18,.bold));Spacer()
                Orb("checkmark.circle",s.t("Все","All")){chosen=Set(matches.prefix(s.conf.bulk).map(\.id))}
                Group{
                    Orb("archivebox","ZIP"){s.zip(chosen)}
                    Orb("square.and.arrow.up",s.t("Поделиться","Share")){s.present(.share(matches.filter{chosen.contains($0.id)}.map(Files.path)))}
                    Orb("trash",s.t("Удалить","Delete")){s.confirm = .delete(chosen);chosen=[];picking=false}
                }.disabled(chosen.isEmpty).opacity(chosen.isEmpty ? 0.45:1)
            }
        }
        if matches.isEmpty {EmptyHint(title:s.t("Пока пусто","Nothing here yet"),text:s.t("Импортируйте PNG, GIF, WebP или фото.","Import PNG, GIF, WebP or a photo."))}
        LazyVGrid(columns:[GridItem(.adaptive(minimum:94,maximum:146),spacing:9)],spacing:9){
            ForEach(matches){item in
                Button{
                    if picking{if !chosen.insert(item.id).inserted{chosen.remove(item.id)}}
                    else{s.present(.inspect(item))}
                }label:{
                    ZStack(alignment:.topTrailing){
                        RoundedRectangle(cornerRadius:s.radius(18)).fill(s.c(.surfaceContainer))
                            .aspectRatio(1,contentMode:.fit).overlay(Thumbnail(item:item,dimension:92))
                        if picking {
                            Image(systemName:chosen.contains(item.id) ? "checkmark.circle.fill":"circle")
                                .font(.system(size:21,weight:.bold)).background(s.c(.surface),in:Circle()).padding(7)
                        }else if item.favorite {HeartBadge(selected:true,size:15).padding(6)}
                    }
                }.buttonStyle(PulseStyle(radius:18)).accessibilityLabel(item.caption)
            }
        }
    }
}
struct HistoryPage:View{
    @EnvironmentObject var s:Studio
    var body:some View{
        let history=s.media.filter{$0.seen && (s.query.isEmpty || $0.description.localizedCaseInsensitiveContains(s.query))}
        SearchBox(hint:s.t("Поиск по истории","Search viewing history"))
        if history.isEmpty{EmptyHint(title:s.t("Нет просмотров","No views"),text:s.t("В истории появятся файлы из вашей ленты.","Viewed files from your own feed appear here."))}
        else {
            Tile{ForEach(history){LibraryRow(item:$0)}}
            Press(s.t("Очистить историю","Clear history"),"trash",.outline){s.confirm = .clearSeen}
        }
    }
}
struct AnimatedImage:UIViewRepresentable{
    var file:URL
    func makeUIView(context:Context)->UIImageView{
        let view=UIImageView();view.contentMode = .scaleAspectFit
        view.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        view.setContentCompressionResistancePriority(.defaultLow,for:.vertical)
        return view
    }
    func updateUIView(_ view:UIImageView,context:Context){
        guard view.accessibilityIdentifier != file.lastPathComponent else{return}
        view.accessibilityIdentifier=file.lastPathComponent
        guard let src=CGImageSourceCreateWithURL(file as CFURL,nil) else{return}
        let n=CGImageSourceGetCount(src),side=n>1 ? 384:1920
        let opts:[CFString:Any]=[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:side,kCGImageSourceCreateThumbnailWithTransform:true]
        var frames=[UIImage](),length=0.0
        for i in 0..<min(n,72){
            if let cg=CGImageSourceCreateThumbnailAtIndex(src,i,opts as CFDictionary){
                frames.append(UIImage(cgImage:cg))
                let props=CGImageSourceCopyPropertiesAtIndex(src,i,nil) as? [CFString:Any]
                let gif=props?[kCGImagePropertyGIFDictionary] as? [CFString:Any]
                length+=max(0.02,gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.08)
            }
        }
        view.image=frames.count>1 ? UIImage.animatedImage(with:frames,duration:length):frames.first
    }
}
