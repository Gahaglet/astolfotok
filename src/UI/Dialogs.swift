import SwiftUI
import UIKit

private struct ShareView:UIViewControllerRepresentable{
    let urls:[URL]
    func makeUIViewController(context:Context)->UIActivityViewController{
        let sheet=UIActivityViewController(activityItems:urls,applicationActivities:nil)
        if let source=sheet.popoverPresentationController{
            source.sourceView=sheet.view
            source.sourceRect=CGRect(x:sheet.view.bounds.midX,y:sheet.view.bounds.midY,width:1,height:1)
            source.permittedArrowDirections=[]
        }
        return sheet
    }
    func updateUIViewController(_ uiViewController:UIActivityViewController,context:Context){}
}
struct SheetContent:View{
    @EnvironmentObject var s:Studio
    let panel:Dialog
    var body:some View {
        if case .share(let urls)=panel{ShareView(urls:urls)}
        else{
            VStack(spacing:4){
                HStack{
                    Medal(size:35)
                    Text("Astolfotok").font(s.font(19,.bold))
                    Spacer()
                    Orb("xmark",s.t("Закрыть","Close")){s.dialog=nil}
                }.padding(.horizontal,18).padding(.vertical,12)
                ScrollView(showsIndicators:false){
                    VStack(alignment:.leading,spacing:15){
                        switch panel{
                        case .edit(let card):if s.unlocked{CardEditor(model:card)}
                        case .exportCards:if s.unlocked{ArchivePanel(bytes:nil)}
                        case .importCards(let data):if s.unlocked{ArchivePanel(bytes:data)}
                        case .inspect(let item):InspectPanel(item:item)
                        case .download:DownloadForm()
                        case .qr(let value):QRPanel(value:value)
                        case .share:EmptyView()
                        }
                    }.frame(maxWidth:580,alignment:.leading).padding(20).frame(maxWidth:.infinity)
                }
                if let t=s.toast{Text(t.text).foregroundColor(s.c(.inverseOnSurface)).padding(16).background(s.c(.inverseSurface),in:Capsule())}
            }.foregroundColor(s.foreground).tint(s.c(.primary)).background(s.c(.surface).ignoresSafeArea())
        }
    }
}
struct QRPanel:View{
    @EnvironmentObject var s:Studio
    let value:String
    var body:some View{
        if let image=ArtCache.qr(value){
            Image(uiImage:image).interpolation(.none).resizable().scaledToFit().padding(25).background(Color.white,in:RoundedRectangle(cornerRadius:20))
            Text(value).font(s.font(15)).textSelection(.enabled)
            Press(s.t("Поделиться QR","Share QR"),"square.and.arrow.up"){
                if let png=image.pngData(){s.share("QR.png",png)}
            }
        }else{Text(s.t("Слишком длинный текст","Text too long"))}
    }
}
struct InspectPanel:View{
    @EnvironmentObject var s:Studio
    let item:Medium
    @State var zoom:CGFloat=1
    @State var start:CGFloat=1
    var body:some View{
        if item.isImage{
            AnimatedImage(file:Files.path(item)).scaleEffect(zoom).frame(maxWidth:.infinity).frame(height:330).clipped()
                .background(s.c(.surfaceContainer),in:RoundedRectangle(cornerRadius:23))
                .gesture(MagnificationGesture().onChanged{v in zoom=min(5,max(1,start * v))}.onEnded{_ in start=zoom})
                .onTapGesture(count:2){zoom=1;start=1}
        }else{
            Button{s.dialog=nil;s.chooseMedia(item)}label:{HStack{Thumbnail(item:item,dimension:84);Image(systemName:"play.circle.fill");Text(s.t("Смотреть в ленте","Play in feed"))}}
        }
        HStack{
            Text(item.caption).font(s.font(21,.bold)).lineLimit(4)
            Spacer()
            Button{s.favorite(item)}label:{HeartBadge(selected:s.media.first(where:{$0.id==item.id})?.favorite ?? false)}
        }
        Text("@"+item.author+" · "+s.count(item.bytes)+" · "+Files.path(item).pathExtension.uppercased()).foregroundColor(s.muted).font(s.font(14))
        HStack{
            Press(s.t("Поделиться","Share"),"square.and.arrow.up"){s.present(.share([Files.path(item)]))}
            if item.kind != .audio {Orb("photo",s.t("В Фото","Photos")){s.savePhoto(item)}}
            Orb("qrcode","QR"){s.present(.qr(item.source ?? item.postText))}
        }
        Jump("doc.on.doc",s.t("Скопировать описание","Copy caption")){s.copy(item.postText)}
        if item.kind == .video || item.kind == .photo {
            Jump("film",s.t("Экспорт с настройками","Export with settings")){s.dialog=nil;s.export(item)}
        }
        if item.kind == .avatar && s.unlocked && s.profiles.active != nil {
            Press(s.t("Выбрать для профиля","Use for profile"),"person.crop.circle",.tonal){
                if var p=s.profiles.active{p.photo=item.id;var next=s.profiles;next.save(p);s.setProfiles(next);s.dialog=nil}
            }
        }
        Press(s.t("Удалить из медиатеки","Remove from library"),"trash",.outline){s.dialog=nil;s.confirm = .delete([item.id])}
    }
}
struct AskPanel:View{
    @EnvironmentObject var s:Studio
    func prompt(_ ask:Confirm)->String{
        switch ask{
        case .delete(let ids):return s.t("Удалить из медиатеки файлов — ","Remove files from library — ")+String(ids.count)+"?"
        case .removeProfile:return s.t("Удалить карточку профиля?","Delete profile card?")
        case .reset:return s.t("Сбросить настройки? Профили, защита и файлы сохранятся.","Reset settings? Profiles, lock and files will remain.")
        case .breakTime:return s.t("Время передохнуть. Выйти из ленты?","Time for a break. Leave the feed?")
        case .replace(let cards):return s.t("Заменить текущие карточки данными из архива? Профилей в архиве — ","Replace existing cards? Profiles in archive — ")+String(cards.profiles.count)
        case .clearSeen:return s.t("Очистить историю и позиции просмотра?","Clear history and playback positions?")
        }
    }
    func apply(_ ask:Confirm){
        s.confirm=nil
        switch ask{
        case .delete(let ids):s.remove(ids)
        case .removeProfile(let id):var next=s.profiles;if next.remove(id){s.setProfiles(next)}
        case .reset:
            var defaults=Preferences()
            defaults.onboarding=false;defaults[.biometrics]=s.conf[.biometrics]
            s.conf=defaults;s.refreshPalette();s.flush();s.go(.home)
        case .breakTime:s.usage.later();s.go(.home)
        case .replace(let cards):s.setProfiles(cards)
        case .clearSeen:s.clearSeen()
        }
    }
    var body:some View{
        if let ask=s.confirm{
            let pause:Bool={if case .breakTime=ask{return true};return false}()
            ZStack{
                Color.black.opacity(0.52).ignoresSafeArea()
                Tile(.surfaceContainerHigh,spacing:17,space:23){
                    if pause{Portrait(size:78)}
                    Text(prompt(ask)).font(s.font(20,.semibold)).fixedSize(horizontal:false,vertical:true)
                    HStack{
                        Press(pause ? s.t("Ещё 5 мин","5 min later"):s.t("Отмена","Cancel"),"",.tonal){
                            if pause{s.usage.later()};s.confirm=nil
                        }
                        Press(pause ? s.t("Выйти","Leave"):s.t("Подтвердить","Confirm"),"",pause ? .filled:.destructive){apply(ask)}
                    }
                }.frame(maxWidth:420).padding(23)
            }.transition(.opacity).accessibilityAddTraits(.isModal)
        }
    }
}
