import SwiftUI
import UIKit

struct AccountsPage:View{
    @EnvironmentObject var s:Studio
    var body:some View {
        if !s.unlocked || !s.authorized {
            Tile {
                Medal(size:76)
                Text(s.t("Локальные профили","Local profiles")).font(s.font(23,.bold))
                if s.authorized {
                    Press(s.t("Открыть доступ","Unlock"),"lock.open.fill"){s.openProfiles()}
                } else {
                    Text(s.t("Карточки недоступны. После разблокировки устройства откройте приложение снова. Данные не перезаписаны.","Profiles unavailable. Unlock the device and reopen the app. No data was overwritten."))
                }
            }
        } else {
            Tile(.primaryContainer){
                HStack{
                    Text(s.t("На этом устройстве","On this device")).font(s.font(19,.bold))
                    Spacer();Mark("\(s.profiles.profiles.count) / 100")
                }
                Text(s.t("Ник и аватар для ваших файлов. Медиатека общая для всех карточек.","Names and avatars for your files. All cards share the same library.")).foregroundColor(s.muted).font(s.font(14))
                HStack{
                    Press(s.t("Создать","New profile"),"plus"){s.dialog = .edit(Profile(nickname:"",region:s.conf.region))}
                        .disabled(s.profiles.profiles.count>=100)
                    if s.profiles.previous != nil {Orb("arrow.uturn.backward",s.t("Предыдущий","Previous")){s.previousProfile()}}
                }
            }
            ForEach(s.profiles.profiles){p in ProfileRow(model:p)}
            Eyebrow(s.t("Защита карточек","Profile protection"))
            Tile{
                FeatureSwitch(.biometrics)
                if s.conf[.biometrics]{Press(s.t("Закрыть доступ","Lock now"),"lock.fill",.tonal){s.unlocked=false}}
                Jump("square.and.arrow.up",s.t("Экспорт .astf","Export .astf"),s.t("Зашифрованные карточки без медиа","Encrypted cards without media")){s.dialog = .exportCards}
                Jump("square.and.arrow.down",s.t("Импорт .astf","Import .astf")){s.pick(.archive)}
            }
        }
    }
}
struct ProfileRow:View{
    @EnvironmentObject var s:Studio
    let model:Profile
    var chosen:Bool{s.profiles.selected==model.id}
    var body:some View{
        Tile(chosen ? .secondaryContainer:.surfaceContainerLow,space:15,border:!chosen){
            HStack(spacing:11){
                Button{s.choose(model.id)} label:{
                    HStack(spacing:11){
                        if let id=model.photo,let pic=s.media.first(where:{$0.id==id && $0.isImage}){
                            Thumbnail(item:pic,dimension:48).clipShape(Circle())
                        }else{
                            Circle().fill(Color(Ink(hex:model.color))).frame(width:48,height:48)
                                .overlay(Text(String(model.nickname.prefix(1)).uppercased()).font(s.font(22,.bold)).foregroundColor(Color(Ink(hex:model.color).readable)))
                        }
                        VStack(alignment:.leading,spacing:4){
                            HStack{Text("@"+model.nickname).font(s.font(16,.bold)).lineLimit(1);if chosen{Image(systemName:"checkmark.seal.fill").foregroundColor(s.c(.primary))}}
                            Text([model.region,model.tag].filter{!$0.isEmpty}.joined(separator:"  ·  ")).font(s.font(13,.medium)).foregroundColor(s.muted)
                        };Spacer(minLength:0)
                    }.contentShape(Rectangle())
                }.buttonStyle(PulseStyle())
                Menu{
                    Button(s.t("Изменить","Edit")){s.dialog = .edit(model)}
                    Button(s.t("Скопировать ник","Copy username")){s.copy("@"+model.nickname)}
                    if s.profiles.profiles.count>1{Button(role:.destructive){s.confirm = .removeProfile(model.id)}label:{Text(s.t("Удалить","Remove"))}}
                }label:{Image(systemName:"ellipsis").frame(width:40,height:44).contentShape(Rectangle())}
                .accessibilityLabel(s.t("Действия","Actions"))
            }
            if !model.note.isEmpty {Text(model.note).lineLimit(3).foregroundColor(s.muted).font(s.font(14))}
        }
    }
}
struct CardEditor:View {
    @EnvironmentObject var s:Studio
    @State var model:Profile
    @State var error=false
    var body:some View{
        Eyebrow(s.t("Локальный профиль","Local profile"))
        TextField(s.t("Имя","Name"),text:$model.nickname).autocapitalization(.none).disableAutocorrection(true).fieldSkin()
        TextField(s.t("Метка","Label"),text:$model.tag).fieldSkin()
        TextField(s.t("Заметка","Note"),text:$model.note).fieldSkin()
        Eyebrow(s.t("Метка региона","Region label"))
        Tags(labels:Preferences.regions,selected:Preferences.regions.firstIndex(of:model.region) ?? 0){model.region=Preferences.regions[$0]}
        ColorPicker(s.t("Фон аватара","Avatar background"),selection:Binding(get:{Color(Ink(hex:model.color))},set:{v in
            var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
            if UIColor(v).getRed(&r,green:&g,blue:&b,alpha:&a){model.color=String(format:"#%02X%02X%02X",Int((255*r).rounded()),Int((255*g).rounded()),Int((255*b).rounded()))}
        }),supportsOpacity:false).fieldSkin()
        let avatars=s.media.filter{$0.kind == .avatar}
        if !avatars.isEmpty {
            ScrollView(.horizontal,showsIndicators:false){
                HStack{
                    Orb("person",s.t("Без фото","No image"),on:model.photo==nil){model.photo=nil}
                    ForEach(avatars){m in
                        Button{model.photo=m.id}label:{Thumbnail(item:m).clipShape(Circle()).overlay(Circle().stroke(model.photo==m.id ? s.buttonColor:.clear,lineWidth:3))}
                    }
                }
            }
        }else{Text(s.t("Аватарки можно добавить в разделе «Стикеры и аватарки».","Import avatars in Stickers & avatars.")).foregroundColor(s.muted)}
        if error {Text(s.t("Проверьте имя и количество профилей","Check name and profile count")).foregroundColor(s.c(.error))}
        Press(s.t("Сохранить","Save"),"checkmark"){
            var next=s.profiles
            if next.save(model){s.setProfiles(next);if next==s.profiles{s.dialog=nil}}else{error=true}
        }
    }
}

struct ArchivePanel:View{
    @EnvironmentObject var s:Studio
    let bytes:Data?
    @State var pass=""
    @State var again=""
    @State var message=""
    @State var running=false
    var body:some View{
        Image(systemName:"lock.doc.fill").font(.system(size:45)).foregroundColor(s.c(.primary))
        Text(bytes == nil ? s.t("Экспорт карточек","Export cards"):s.t("Импорт карточек","Import cards")).font(s.font(25,.bold))
        Text(s.t("Нужен отдельный пароль архива от восьми символов. Не вводите пароль от соцсетей.","Use a separate archive password of at least eight characters. Do not enter a social account password.")).font(s.font(15)).foregroundColor(s.muted)
        SecureField(s.t("Пароль архива","Archive password"),text:$pass).fieldSkin()
        if bytes==nil{SecureField(s.t("Повторите пароль","Repeat password"),text:$again).fieldSkin()}
        if !message.isEmpty{Text(message).foregroundColor(s.c(.error))}
        if running{ProgressView()}else{
            Press(bytes==nil ? s.t("Создать архив","Create archive"):s.t("Открыть архив","Open archive"),"lock.shield"){process()}
                .disabled(pass.count<8 || (bytes==nil && pass != again))
                .opacity(pass.count<8 || (bytes==nil && pass != again) ? 0.5:1)
        }
    }
    func process(){
        let password=pass,list=s.profiles,data=bytes
        running=true
        DispatchQueue.global(qos:.userInitiated).async{
            do {
                if let data=data {
                    let cards=try VaultBox.read(data,password:password)
                    DispatchQueue.main.async{
                        guard s.unlocked,case .importCards?=s.dialog else{return}
                        s.dialog=nil;s.confirm = .replace(cards)
                    }
                } else {
                    let archive=try VaultBox.pack(list,password:password)
                    DispatchQueue.main.async{
                        guard s.unlocked,case .exportCards?=s.dialog else{return}
                        s.share("Astolfotok-profiles.astf",archive)
                    }
                }
            }catch{ DispatchQueue.main.async{running=false;message=s.t("Проверьте пароль и файл","Check the password and file")} }
        }
    }
}
