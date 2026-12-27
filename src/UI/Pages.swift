import SwiftUI
import Foundation

struct HomePage:View{
    @EnvironmentObject var s:Studio
    var body:some View {
        VStack(spacing:16){
            ZStack(alignment:.bottomTrailing){
                RoundedRectangle(cornerRadius:s.radius(32),style:.continuous).fill(s.c(.primaryContainer))
                StarFlower(lobes:11).fill(s.c(.surface).opacity(0.39)).frame(width:182,height:182).offset(x:13,y:16)
                Portrait(size:165).offset(x:6,y:1)
                HStack{
                    VStack(alignment:.leading,spacing:9){
                        HStack(spacing:6){
                            Circle().fill(s.c(.primary)).frame(width:7,height:7)
                            Text(s.t("СЕГОДНЯ","TODAY")).font(s.font(11,.heavy)).tracking(1.3)
                        }
                        Text("\(s.usage.seconds/60) "+s.t("мин","min")).font(s.font(36,.bold)).lineLimit(1).minimumScaleFactor(0.75)
                        Text(s.t("В ленте","In your feed")+" · \(s.usage.swipes)").font(s.font(14,.medium))
                        Press(s.t("В ленту","Open feed"),"play.fill",.filled,small:true){s.go(.feed)}
                    }.foregroundColor(s.c(.onPrimaryContainer))
                    Spacer(minLength:0)
                }.padding(20)
            }.frame(height:183).clipShape(RoundedRectangle(cornerRadius:s.radius(32),style:.continuous))
            HStack(spacing:11){
                quick(.downloads,"arrow.down.to.line",s.t("Загрузки","Library"),"\(s.media.count) "+s.t("файлов","files"),.tertiaryContainer,.onTertiaryContainer)
                quick(.accounts,"person.crop.circle",s.t("Профиль","Profile"),s.unlocked ? "@"+s.person:s.t("Закрыт","Locked"),.secondaryContainer,.onSecondaryContainer)
            }
        }
        Eyebrow(s.t("Быстрый доступ","Shortcuts"))
        Tile(.surfaceContainerLow,spacing:12,space:15){
            Jump("paintpalette.fill",s.t("Студия цвета","Color studio"),s.t("Лайки, кнопки, вкладки","Hearts, buttons and tabs")){s.go(.style)}
            Divider().padding(.leading,56)
            Jump("sparkles",s.t("Астольфики","Mascots"),s.t("На экране","On screen")+" · \(s.conf.ticks.placement==3 ? 0:s.conf.ticks.count)"){s.go(.tickers)}
            Divider().padding(.leading,56)
            Jump("square.on.square",s.name(.collection),s.t("Собрать свою коллекцию","Build your collection")){s.go(.collection)}
        }
        ScrollView(.horizontal,showsIndicators:false){
            HStack(spacing:9){
                Press(s.t("Из Файлов","Import files"),"folder.badge.plus",.tonal,small:true){s.pick(.files)}
                Press(s.t("История","History"),"clock",.tonal,small:true){s.go(.history)}
                Press(s.t("Диагностика","Diagnostics"),"stethoscope",.tonal,small:true){s.go(.about)}
            }
        }
        if s.demo != nil{Text(s.t("Витрина · демонстрационные данные","Preview · sample data")).foregroundColor(s.muted).font(s.font(12))}
    }
    func quick(_ target:Page,_ icon:String,_ title:String,_ detail:String,_ fill:ToneRole,_ text:ToneRole)->some View {
        Button{s.go(target)}label:{
            VStack(alignment:.leading,spacing:6){
                HStack{Image(systemName:icon).font(.system(size:20,weight:.semibold));Spacer()
                    Image(systemName:"arrow.up.right").font(.system(size:13,weight:.bold))}
                Text(title).font(s.font(17,.bold)).padding(.top,3)
                Text(detail).font(s.font(13,.medium)).lineLimit(1).minimumScaleFactor(0.8)
            }.foregroundColor(s.c(text)).padding(16).frame(maxWidth:.infinity,alignment:.leading)
                .background(s.c(fill),in:RoundedRectangle(cornerRadius:s.radius(22),style:.continuous))
        }.buttonStyle(PulseStyle(radius:22))
    }
}
struct SearchBox:View{
    @EnvironmentObject var s:Studio
    var hint:String
    var body:some View{
        HStack(spacing:10){
            Image(systemName:"magnifyingglass").foregroundColor(s.muted)
            TextField(hint,text:$s.query).textInputAutocapitalization(.never).disableAutocorrection(true)
            if !s.query.isEmpty{Button{s.query=""}label:{Image(systemName:"xmark.circle.fill").foregroundColor(s.muted)}}
        }.frame(height:52).padding(.horizontal,18).background(s.c(.surfaceContainer),in:Capsule())
    }
}
struct FeaturesPage:View{
    @EnvironmentObject var s:Studio
    @State var open:Flag?
    var filtered:[Flag]{s.conf.features(s.query,filter:s.filter){f in let v=s.flagText(f);return v.0+" "+v.1}}
    var body:some View{
        SearchBox(hint:s.t("Поиск по функциям","Find a feature"))
        Tags(labels:s.english ? ["All","On","Off","Pinned"]:["Все","Вкл.","Выкл.","Избранное"],selected:s.filter){s.filter=$0}
        if filtered.isEmpty{EmptyHint(title:s.t("Совпадений нет","No matches"),text:s.t("Измените запрос или фильтр.","Change your query or filters."))}
        ForEach(0..<5,id:\.self){section in
            let flags=filtered.filter{$0.section==section}
            if !flags.isEmpty{
                Eyebrow((s.english ? ["Feed","Mascots","Privacy","Library","Interface"]:["Лента","Астольфики","Приватность","Медиатека","Интерфейс"])[section])
                Tile(.surfaceContainerLow,spacing:12,space:15){
                    ForEach(flags,id:\.self){f in
                        if f != flags.first{Divider()}
                        row(f)
                    }
                }
            }
        }
    }
    func row(_ f:Flag)->some View{
        VStack(alignment:.leading,spacing:9){
            HStack(spacing:11){
                Button{withAnimation{open=open==f ? nil:f}}label:{
                    VStack(alignment:.leading,spacing:4){
                        HStack(spacing:4){
                            if s.conf.favorites.contains(f.rawValue){Image(systemName:"star.fill").font(.system(size:12)).foregroundColor(s.c(.primary))}
                            Text(s.flagText(f).0).font(s.font(16,.semibold)).foregroundColor(s.foreground)
                        }
                        Text(s.flagText(f).1).foregroundColor(s.muted).font(s.font(13)).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
                    }.multilineTextAlignment(.leading).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }.buttonStyle(PulseStyle(radius:12))
                Button{s.changeFlag(f)}label:{Flip(on:s.conf[f])}.buttonStyle(PulseStyle()).accessibilityLabel(s.flagText(f).0)
            }
            if open==f{
                let starred=s.conf.favorites.contains(f.rawValue)
                HStack{
                    Mark(f.risk ? s.t("Личные данные","Personal data"):s.t("На устройстве","On device"))
                    Spacer()
                    Orb(starred ? "star.fill":"star",s.t("В избранное","Pin"),on:starred){
                        if starred{s.conf.favorites.remove(f.rawValue)}else{s.conf.favorites.insert(f.rawValue)}
                    }
                }
                if f == .autoNext{Meter(s.t("Секунды","Seconds"),Double(s.conf.autoSeconds),3...30){s.conf.autoSeconds=Int($0)}}
                if f == .reminder{Meter(s.t("Минуты","Minutes"),Double(s.conf.reminderMinutes),5...180,5){s.conf.reminderMinutes=Int($0)}}
            }
        }
    }
}
struct EmptyHint:View{
    @EnvironmentObject var s:Studio
    let title:String,text:String
    var body:some View{
        VStack(spacing:7){
            Medal(size:91)
            Text(title).font(s.font(20,.bold))
            Text(text).font(s.font(15)).foregroundColor(s.muted).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
        }.padding(18).frame(maxWidth:.infinity)
    }
}
struct SettingsPage:View {
    @EnvironmentObject var s:Studio
    var body:some View{
        Tile{
            Text(s.t("Язык приложения","Language")).font(s.font(17,.bold))
            Tags(labels:[s.t("Системный","System"),"Русский","English"],selected:s.conf.language){s.conf.language=$0}
            HStack {
                Text(s.t("Регион метки","Region label")).font(s.font(15,.semibold));Spacer()
                Menu {ForEach(Preferences.regions,id:\.self){region in Button(region){s.conf.region=region}}} label:{Label(s.conf.region,systemImage:"globe").font(s.font(15,.bold))}
            }
            Text(s.t("Метка применяется к новым карточкам этого приложения. Регион TikTok не меняется.","The label applies to new profile cards here. Your TikTok region is unchanged.")).font(s.font(13)).foregroundColor(s.muted)
        }
        Tile{
            Text(s.t("Просмотр","Playback")).font(s.font(17,.bold))
            Tags(labels:Preferences.rates.map{String(format:"%g×",$0)},selected:Preferences.rates.firstIndex(of:s.conf.rate) ?? 2){s.conf.rate=Preferences.rates[$0]}
            FeatureSwitch(.autoNext)
            if s.conf[.autoNext]{Meter(s.t("Через, сек.","Seconds"),Double(s.conf.autoSeconds),3...30){s.conf.autoSeconds=Int($0)}}
            FeatureSwitch(.reminder)
            if s.conf[.reminder]{Meter(s.t("Через, мин.","Minutes"),Double(s.conf.reminderMinutes),5...180,5){s.conf.reminderMinutes=Int($0)}}
            TextField(s.t("Скрыть слова через запятую","Hide words, comma-separated"),text:$s.conf.blocked).fieldSkin()
        }
        Tile{
            Jump("arrow.down.doc",s.t("Импорт настроек","Import settings"),"JSON"){s.pick(.config)}
            Jump("square.and.arrow.up",s.t("Экспорт настроек","Export settings"),"JSON"){s.shareSettings(theme:false)}
            FeatureSwitch(.safeMode)
            Press(s.t("Сбросить настройки","Reset settings"),"arrow.counterclockwise",.outline){s.confirm = .reset}
        }
        Press(s.t("О приложении","About"),"info.circle",.tonal){s.go(.about)}
    }
}
struct DiagnosticPage:View {
    @EnvironmentObject var s:Studio
    @State var status:[Bool]=[]
    @State var events=[String]()
    var labels:[String]{s.english ? ["Original WebP","Local storage","Configuration","Color contrast","Animation","Sprite atlas"]:["Оригинальный WebP","Запись файлов","Конфигурация","Контраст темы","Движение","Атлас миниатюр"]}
    func run(){status=Files.verify();if s.demo==nil{StudioLog.add(.verified)};events=StudioLog.lines}
    var body:some View {
        Tile(.primaryContainer){
            HStack{
                Medal(size:71)
                VStack(alignment:.leading,spacing:5){
                    Text("Astolfotok").font(s.font(26,.bold))
                    Text("1.0.0   /   iOS 15+").font(s.font(14))
                }.foregroundColor(s.c(.onPrimaryContainer))
            }
            Text(s.t("Личная медиатека с локальными профилями. Приложение не имеет доступа к сессиям TikTok.","A personal library with local profiles. The app cannot access your TikTok sessions.")).font(s.font(14)).foregroundColor(s.c(.onPrimaryContainer))
        }
        Tile{
            ForEach(labels.indices,id:\.self){i in
                let ok=status.indices.contains(i) && status[i]
                HStack{Image(systemName:ok ? "checkmark.circle.fill":"exclamationmark.triangle.fill").foregroundColor(ok ? s.c(.tertiary):s.c(.error))
                    Text(labels[i]);Spacer();Mark(ok ? "OK":s.t("Проверить","Check"),ok)}
            }
            Press(s.t("Самопроверка","Run checks"),"checkmark.shield"){run();s.touch()}
        }
        Tile{
            HStack{Text(s.t("Журнал","Log")).font(s.font(18,.bold));Spacer()
                Orb("square.and.arrow.up",s.t("Экспорт журнала","Share log")){s.present(.share([Files.logFile]))}}
            Text(events.isEmpty ? s.t("Нет событий","No events"):events.prefix(10).joined(separator:"\n"))
                .font(.system(size:11,design:.monospaced)).foregroundColor(s.muted).textSelection(.enabled)
            if let url=URL(string:"https://github.com/Gahaglet/astolfotok"){Link("GitHub  ↗  Gahaglet/astolfotok",destination:url)}
        }.onAppear{run()}
    }
}
