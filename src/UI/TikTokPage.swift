import SwiftUI
import UIKit

final class ASTTweakState:ObservableObject {
    let defaults=UserDefaults.standard
    @Published var revision=0
    func flag(_ key:String)->Bool { defaults.object(forKey:key) as? Bool ?? (TweakConfig.defaults[key] as? Bool ?? false) }
    func text(_ key:String)->String { defaults.string(forKey:key) ?? (TweakConfig.defaults[key] as? String ?? "") }
    func number(_ key:String)->Int { defaults.object(forKey:key) as? Int ?? (TweakConfig.defaults[key] as? Int ?? 0) }
    func real(_ key:String)->Double { defaults.object(forKey:key) as? Double ?? (TweakConfig.defaults[key] as? Double ?? 1) }
    func set(_ key:String,_ value:Any){ defaults.set(value,forKey:key);bump() }
    func bump(){ revision &+= 1 }
    func register(){ defaults.register(defaults:TweakConfig.defaults) }
    func reset(){
        for key in TweakConfig.keys { defaults.removeObject(forKey:key) }
        defaults.set(TweakConfig.defaults[TweakConfig.regionCode],forKey:TweakConfig.regionCode)
        bump()
    }
}
struct ASTSwitchRow:View {
    @EnvironmentObject var s:Studio
    let title:String,on:Bool
    let change:(Bool)->Void
    var body:some View {
        Button{change(!on)}label:{
            HStack{Text(title).font(s.font(15,.medium)).multilineTextAlignment(.leading)
                Spacer();Flip(on:on)}.foregroundColor(s.foreground).frame(minHeight:42)
        }.buttonStyle(PulseStyle(radius:12))
    }
}
struct TikTokPage:View {
    @EnvironmentObject var s:Studio
    @StateObject var t=ASTTweakState()
    @State var hooks:[[String:Any]]=[]
    @State var jobs:[[String:Any]]=[]
    @State var logLines:[String]=[]
    @State var cacheNote=""
    var regionCodes:[String]{[RegionTable.autoCode]+RegionTable.codes}
    var selectedRegion:Int{regionCodes.firstIndex(of:t.text(TweakConfig.regionCode).uppercased()) ?? 1}
    var body:some View {
        let _=t.revision
        let ru = !s.english
        let code=t.text(TweakConfig.regionCode).uppercased()
        let active=t.flag(TweakConfig.regionEnabled) && RegionTable.isValidCode(code)
        Tile(.primaryContainer){
            HStack(spacing:13){
                Medal(size:64)
                VStack(alignment:.leading,spacing:4){
                    Text("Astolfotok × TikTok").font(s.font(22,.bold))
                    Text(s.t("Регион, загрузки без вотермарки и фишки ленты","Region, watermark-free downloads and feed extras")).font(s.font(13)).fixedSize(horizontal:false,vertical:true)
                }.foregroundColor(s.c(.onPrimaryContainer))
            }
            HStack(spacing:7){
                Mark(active ? s.t("Регион: ","Region: ")+code : s.t("Регион выключен","Region off"),active)
                Mark(s.t("Загрузки: ","Downloads: ")+(t.flag(TweakConfig.downloadsEnabled) ? s.t("вкл","on"):s.t("выкл","off")),t.flag(TweakConfig.downloadsEnabled))
                if !hooks.isEmpty {Mark(s.t("Хуки: ","Hooks: ")+"\(hooks.filter{($0["ok"] as? Bool) ?? false}.count)/\(hooks.count)",true)}
            }
        }.onAppear{refreshHooks()}
        Tile{
            Eyebrow(s.t("Регион TikTok","TikTok region"))
            ASTSwitchRow(title:s.t("Подменять регион","Spoof region"),on:t.flag(TweakConfig.regionEnabled)){on in
                t.set(TweakConfig.regionEnabled,on)
                #if AST_TWEAK
                ASTRegionApply(code)
                #endif
                refreshHooks()
            }
            Tags(labels:regionCodes.map{ $0==RegionTable.autoCode ? (ru ? "Авто (не менять)" : "Auto (keep)") : $0+" · "+RegionTable.name($0,russian:ru) },selected:selectedRegion){i in
                let pick=regionCodes[i]
                t.set(TweakConfig.regionCode,pick)
                if pick != RegionTable.autoCode {t.set(TweakConfig.regionEnabled,true)}
                #if AST_TWEAK
                ASTRegionApply(pick)
                #endif
                s.touch();refreshHooks()
            }
            let r=RegionTable.region(code)
            HStack(spacing:8){
                VStack(alignment:.leading,spacing:3){
                    Text(r?.name(russian:ru) ?? s.t("Регион не меняется","Region is not changed")).font(s.font(16,.bold))
                    Text(r.map{$0.detail} ?? s.t("Будут использоваться настоящие данные сети.","Real network values will be used.")).font(s.font(13)).foregroundColor(s.muted).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:4)
                Mark(active ? "MCC \(r?.mcc ?? "—") · MNC \(r?.mnc ?? "—")" : "—",active)
            }
            Text(s.t("TikTok может проверить регион аккаунта и запросить вход заново. Меняйте регион до входа; если лента стала пустой — перезайдите в аккаунт.","TikTok may check the account region and ask you to sign in again. Switch the region before signing in; if the feed goes empty, sign in again."))
                .font(s.font(13)).foregroundColor(s.c(.onSurfaceVariant)).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:8){
                Press(s.t("Сбросить кэш региона","Reset region cache"),"arrow.triangle.2.circlepath",.tonal){resetCache()}
                if !cacheNote.isEmpty{Text(cacheNote).font(s.font(12,.semibold)).foregroundColor(s.muted).lineLimit(2)}
            }
            if !hooks.isEmpty{
                ForEach(hooks.indices,id:\.self){i in
                    let h=hooks[i]
                    HStack(spacing:8){
                        Image(systemName:((h["ok"] as? Bool) ?? false) ? "checkmark.circle.fill":"minus.circle")
                            .foregroundColor(((h["ok"] as? Bool) ?? false) ? s.c(.tertiary):s.muted)
                        VStack(alignment:.leading,spacing:1){
                            Text((h["name"] as? String) ?? "").font(s.font(13,.semibold))
                            Text((h["detail"] as? String) ?? "").font(.system(size:10,design:.monospaced)).foregroundColor(s.muted).lineLimit(2)
                        }
                        Spacer(minLength:0)
                        Mark(((h["ok"] as? Bool) ?? false) ? "OK":s.t("Нет хука","No hook"),((h["ok"] as? Bool) ?? false))
                    }
                }
            }else if s.demo==nil{
                Text(s.t("Статусы хуков доступны внутри TikTok.","Hook statuses are available inside TikTok.")).font(s.font(12)).foregroundColor(s.muted)
            }
        }
        Tile{
            Eyebrow(s.t("Загрузки без вотермарки","Watermark-free downloads"))
            ASTSwitchRow(title:s.t("Перехватывать «Скачать» в TikTok","Intercept TikTok downloads"),on:t.flag(TweakConfig.downloadsEnabled)){t.set(TweakConfig.downloadsEnabled,$0)}
            ASTSwitchRow(title:s.t("Убирать вотермарку из ссылок","Strip watermark from links"),on:t.flag(TweakConfig.noWatermark)){t.set(TweakConfig.noWatermark,$0)}
            ASTSwitchRow(title:s.t("Спрашивать качество","Ask for quality"),on:t.flag(TweakConfig.askQuality)){t.set(TweakConfig.askQuality,$0)}
            Text(s.t("Качество по умолчанию","Default quality")).font(s.font(14,.semibold))
            Tags(labels:QualityPicker.labels,selected:Preferences.qualities.firstIndex(of:t.number(TweakConfig.quality)) ?? 0){i in
                t.set(TweakConfig.quality,Preferences.qualities[i])
            }
            Meter(s.t("Одновременных загрузок","Parallel downloads"),Double(t.number(TweakConfig.concurrent)),1...3,1,"%.0f"){t.set(TweakConfig.concurrent,Int($0))}
            ASTSwitchRow(title:s.t("Сохранять в Фото","Save to Photos"),on:t.flag(TweakConfig.savePhotos)){t.set(TweakConfig.savePhotos,$0)}
            ASTSwitchRow(title:s.t("Оставлять файл в «Файлах»","Keep file in Files"),on:t.flag(TweakConfig.saveFiles)){t.set(TweakConfig.saveFiles,$0)}
            ASTSwitchRow(title:s.t("Класть .json с описанием","Write .json metadata"),on:t.flag(TweakConfig.metadata)){t.set(TweakConfig.metadata,$0)}
            ASTSwitchRow(title:s.t("Водяной знак Astolfotok","Astolfotok watermark"),on:t.flag(TweakConfig.logoStamp)){t.set(TweakConfig.logoStamp,$0)}
            Text(s.t("Имена: @nick_ГГГГ-ММ-ДД_id.mp4, @nick_звук_<music_id>.m4a, фото — с номером.","Names: @nick_YYYY-MM-DD_id.mp4, @nick_звук_<music_id>.m4a, photos carry an index.")).font(s.font(12)).foregroundColor(s.muted).fixedSize(horizontal:false,vertical:true)
            if !jobs.isEmpty{
                ForEach(jobs.indices,id:\.self){i in
                    let j=jobs[i]
                    HStack{
                        VStack(alignment:.leading,spacing:2){Text((j["name"] as? String) ?? "").font(.system(size:11,design:.monospaced)).lineLimit(1)
                            Text((j["state"] as? String) ?? "").font(s.font(11)).foregroundColor(s.muted)}
                        Spacer();Mark((j["percent"] as? String) ?? "0%",true)
                    }
                }
            }
        }
        Tile{
            Eyebrow(s.t("Фишки и вход","Extras and entry"))
            ASTSwitchRow(title:s.t("Плавающая кнопка в TikTok","Floating button in TikTok"),on:t.flag(TweakConfig.fab)){t.set(TweakConfig.fab,$0)}
            ASTSwitchRow(title:s.t("Долгий тап по аватарке","Long press on avatars"),on:t.flag(TweakConfig.favatar)){t.set(TweakConfig.favatar,$0)}
            ASTSwitchRow(title:s.t("Жесты двумя пальцами","Two-finger gestures"),on:t.flag(TweakConfig.fgestures)){t.set(TweakConfig.fgestures,$0)}
            ASTSwitchRow(title:s.t("Шторка быстрых действий","Quick actions sheet"),on:t.flag(TweakConfig.fquick)){t.set(TweakConfig.fquick,$0)}
            ASTSwitchRow(title:s.t("Скрывать рекламу в ленте","Hide sponsored posts"),on:t.flag(TweakConfig.hideAds)){t.set(TweakConfig.hideAds,$0)}
            ASTSwitchRow(title:s.t("Чистая лента без лишних кнопок","Clean feed"),on:t.flag(TweakConfig.cleanFeed)){t.set(TweakConfig.cleanFeed,$0)}
            ASTSwitchRow(title:s.t("Режим невидимки","Invisible mode"),on:t.flag(TweakConfig.invisible)){t.set(TweakConfig.invisible,$0)}
            ASTSwitchRow(title:s.t("Не отправлять телеметрию","Block telemetry"),on:t.flag(TweakConfig.noTelemetry)){t.set(TweakConfig.noTelemetry,$0)}
            ASTSwitchRow(title:s.t("Не проверять обновления","Skip update checks"),on:t.flag(TweakConfig.noUpdates)){t.set(TweakConfig.noUpdates,$0)}
            ASTSwitchRow(title:s.t("Аватарки в HQ 1080","HQ 1080 avatars"),on:t.flag(TweakConfig.avatarHQ)){t.set(TweakConfig.avatarHQ,$0)}
            Meter(s.t("Скорость ленты","Feed speed"),t.real(TweakConfig.feedSpeed),0.5...3,0.25,"%.2f×"){t.set(TweakConfig.feedSpeed,Double($0))}
            Text(s.t("Жесты: двойной тап двумя пальцами по верху экрана и свайп двумя пальцами слева направо открывают меню.","Gestures: double tap with two fingers near the top and a two-finger swipe left to right open the menu.")).font(s.font(12)).foregroundColor(s.muted).fixedSize(horizontal:false,vertical:true)
        }
        Tile{
            Eyebrow(s.t("Астольфики поверх TikTok","Mascots over TikTok"))
            ASTSwitchRow(title:s.t("Показывать мини-астольфиков в TikTok","Show mascots in TikTok"),on:t.flag(TweakConfig.tickersOverlay)){t.set(TweakConfig.tickersOverlay,$0)}
            Tags(labels:[s.t("Везде","Everywhere"),s.t("Только лента","Feed only"),s.t("Кроме ленты","Outside feed"),s.t("Скрыть","Hidden")],selected:min(3,max(0,t.number(TweakConfig.tickerPlacement)))){t.set(TweakConfig.tickerPlacement,$0)}
            ASTSwitchRow(title:s.t("Пауза при низком заряде","Pause in Low Power Mode"),on:t.flag(TweakConfig.lowPowerPause)){t.set(TweakConfig.lowPowerPause,$0)}
            Text(s.t("Количество, размер, скорость и пресеты — в разделе «Астольфики».","Count, size, speed and presets live in the Mascots section.")).font(s.font(12)).foregroundColor(s.muted)
        }
        if !logLines.isEmpty{
            Tile{
                HStack{Text(s.t("Журнал твика","Tweak log")).font(s.font(17,.bold));Spacer()
                    Orb("square.and.arrow.up",s.t("Экспорт журнала","Share log")){s.present(.share([Files.logFile]))}}
                Text(logLines.prefix(8).joined(separator:"\n")).font(.system(size:10,design:.monospaced)).foregroundColor(s.muted).textSelection(.enabled)
            }
        }
        Press(s.t("Сбросить настройки твика","Reset tweak settings"),"arrow.counterclockwise",.outline){
            t.reset()
            #if AST_TWEAK
            ASTRegionApply(t.text(TweakConfig.regionCode))
            ASTTickerOverlayRefresh()
            #endif
            refreshHooks();s.notify(s.t("Настройки твика сброшены","Tweak settings reset"))
        }
    }
    func refreshHooks(){
        #if AST_TWEAK
        hooks=ASTHookList() as? [[String:Any]] ?? []
        jobs=ASTDownloadsSnapshot() as? [[String:Any]] ?? []
        logLines=ASTLogLines().reversed().map{$0}
        #endif
    }
    func resetCache(){
        var cleared=0
        #if AST_TWEAK
        cleared=Int(ASTRegionResetCache())
        #else
        let d=UserDefaults.standard
        let keys=RegionCacheReset.plan(existing:Array(d.dictionaryRepresentation().keys))
        for k in keys {d.removeObject(forKey:k);cleared+=1}
        #endif
        cacheNote=cleared>0 ? s.t("Очищено ключей: ","Cleared keys: ")+"\(cleared)" : s.t("Кэш уже чистый","Cache is already clean")
        s.touch();refreshHooks()
    }
}
