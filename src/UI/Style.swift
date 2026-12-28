import SwiftUI
import UIKit

private extension Color {
    var rgb:Ink{
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        UIColor(self).getRed(&r,green:&g,blue:&b,alpha:&a)
        return Ink(Double(r).clamped(0,1),Double(g).clamped(0,1),Double(b).clamped(0,1))
    }
}
struct PresetRow:View{
    @EnvironmentObject var s:Studio
    var body:some View {
        HStack(spacing:4){
            ForEach(0..<7,id:\.self){ i in
                let color=Ink(hex:MonetPalette.presets[i])
                let selected=color.hex==s.conf.look.seed
                Button{ s.preset(i);s.touch() }label:{
                    ZStack{
                        Circle().fill(Color(color)).padding(4)
                        if selected {
                            Circle().stroke(s.foreground,lineWidth:1.75).padding(1)
                            Image(systemName:"checkmark").font(.system(size:14,weight:.heavy)).foregroundColor(Color(color.readable))
                        }
                    }.frame(maxWidth:.infinity).aspectRatio(1,contentMode:.fit)
                }.accessibilityLabel(s.presets[i]).buttonStyle(PulseStyle())
            }
        }
    }
}
struct HeartBadge:View{
    @EnvironmentObject var s:Studio
    let selected:Bool
    var size:CGFloat=23
    var body:some View{
        ZStack{
            if selected{
                Image(systemName:"heart.fill").resizable().scaledToFit()
                    .foregroundColor(Color(s.heartInk.readable)).frame(width:size+3)
                Image(systemName:"heart.fill").resizable().scaledToFit().foregroundColor(Color(s.heartInk)).frame(width:size)
            }else{
                Image(systemName:"heart").font(.system(size:size*0.88,weight:.medium))
            }
        }.frame(width:size+5,height:size+5)
            .accessibilityLabel(selected ? s.t("В любимых","Liked"):s.t("Нравится","Like"))
    }
}
struct AccentPanel:View{
    @EnvironmentObject var s:Studio
    @State var part=0
    @State var draft=""
    @FocusState var typing:Bool
    var chosen:String{
        switch part{
        case 0:return s.conf.look.likeHex.isEmpty ? s.heartInk.hex:s.conf.look.likeHex
        case 1:return s.accentInk.hex
        case 2:return s.tabInk.hex
        default:return s.conf.look.seed
        }
    }
    func apply(_ value:String){
        let cleaned=Look.custom(value)
        if !value.isEmpty && cleaned.isEmpty {s.notify(s.t("Нужны шесть цифр HEX","Enter six hex digits"));return}
        var look=s.conf.look
        if part==0 {look.likeHex=cleaned}
        else if part==1 {look.buttonHex=cleaned}
        else if part==2 {look.tabHex=cleaned}
        else {look.seed=cleaned.isEmpty ? MonetPalette.presets[0]:cleaned;s.conf[.accentFromPhoto]=false}
        s.conf.look=look
        draft=chosen;typing=false
    }
    var body:some View{
        Tile(.surfaceContainerLow,spacing:13){
            HStack{
                Text(s.t("Цвет акцента","Accent color")).font(s.font(21,.bold))
                Spacer()
                Button{apply("")}label:{Text(s.t("Авто","Auto")).font(s.font(14,.bold)).foregroundColor(s.c(.primary))}
            }
            Tags(labels:s.english ? ["Likes","Buttons","Tabs","Theme"]:["Лайки","Кнопки","Вкладки","Тема"],selected:part){index in
                part=index;draft="";typing=false
            }
            HStack(spacing:11){
                ColorPicker("",selection:Binding(get:{Color(Ink(hex:chosen))},set:{apply($0.rgb.hex)}),supportsOpacity:false)
                    .labelsHidden().frame(width:44,height:44).background(s.c(.surfaceContainerLowest),in:Circle())
                    .accessibilityLabel(s.t("Выбрать цвет","Choose color"))
                TextField(chosen,text:$draft).textInputAutocapitalization(.characters).disableAutocorrection(true)
                    .focused($typing).submitLabel(.done).onSubmit{apply(draft)}
                    .fieldSkin().accessibilityLabel("HEX")
                Orb("checkmark",s.t("Применить","Apply"),on:true){apply(draft.isEmpty ? chosen:draft)}
            }
            HStack{
                Text(s.t("Серые оттенки","Neutral grays")).font(s.font(13,.medium)).foregroundColor(s.muted)
                Spacer()
                Text(chosen).font(.system(size:13,weight:.bold,design:.monospaced))
            }
            HStack(spacing:4){
                ForEach(Look.grays,id:\.self){ hex in
                    Button{apply(hex);s.touch()}label:{
                        Circle().fill(Color(Ink(hex:hex))).padding(3)
                            .overlay(Circle().stroke(hex==chosen ? s.foreground:Color.clear,lineWidth:1.8))
                            .overlay(Group{if hex==chosen {Image(systemName:"checkmark").font(s.font(14,.bold)).foregroundColor(Color(Ink(hex:hex).readable))}})
                            .aspectRatio(1,contentMode:.fit).frame(maxWidth:44)
                    }.buttonStyle(PulseStyle()).accessibilityLabel(hex)
                }
            }
            HStack(spacing:10){
                HeartBadge(selected:true,size:26).frame(width:46,height:46).background(s.c(.surfaceContainerLowest),in:Circle())
                Text(s.t("Кнопка","Button")).font(s.font(13,.bold)).foregroundColor(s.labelColor)
                    .frame(maxWidth:.infinity,minHeight:42).background(s.buttonColor,in:Capsule())
                Image(systemName:"house.fill").font(.system(size:17)).foregroundColor(s.tabText)
                    .frame(width:65,height:37).background(Color(s.tabInk),in:Capsule())
            }.padding(9).background(s.c(.surfaceContainer),in:RoundedRectangle(cornerRadius:s.radius(21)))
            HStack(spacing:9){
                Press(s.t("Ко всем","Apply to all"),"paintbrush",.tonal){
                    let color=draft.isEmpty ? chosen:Look.custom(draft)
                    if !color.isEmpty{
                        var next=s.conf.look;next.setAll(color);next.seed=color
                        s.conf[.accentFromPhoto]=false;s.conf.look=next
                        s.refreshPalette();draft=color;typing=false;s.touch()
                    }
                    else{s.notify(s.t("Проверьте HEX","Check the HEX value"))}
                }
                Press(s.t("Сбросить","Reset"),"arrow.uturn.backward",.outline){
                    s.conf.look.setAll("");part=0;draft="";typing=false
                }
            }
        }
    }
}
struct StylePage:View{
    @EnvironmentObject var s:Studio
    var body:some View{
        Tile(.primaryContainer,spacing:12){
            HStack{
                VStack(alignment:.leading,spacing:4){
                    Text(s.t("Палитра","Palette")).font(s.font(22,.bold))
                    let i=MonetPalette.presets.firstIndex(of:s.conf.look.seed)
                    Text((i.map{s.presets[$0]} ?? s.t("Своя","Custom"))+" · "+s.conf.look.seed).font(s.font(14,.medium))
                }.foregroundColor(s.c(.onPrimaryContainer))
                Spacer()
                Portrait(size:73)
            }
            PresetRow()
            Tags(labels:s.english ? ["Auto","Light","Dark","AMOLED"]:["Авто","Свет","Тьма","AMOLED"],selected:s.conf.look.scheme){s.conf.look.scheme=$0}
        }
        AccentPanel()
        Tile(.surfaceContainerLow){
            Text(s.t("Контраст","Contrast")).font(s.font(17,.bold))
            Tags(labels:s.english ? ["Standard","Medium","High"]:["Обычный","Средний","Высокий"],selected:s.conf.look.contrast){s.conf.look.contrast=$0}
            Meter(s.t("Округлость","Roundness"),s.conf.look.radius,0.5...1.5,0.05,"%.2f ×"){s.conf.look.radius=$0}
            FeatureSwitch(.roundFont)
            FeatureSwitch(.accentFromPhoto)
            Press(s.t("Взять цвет из фото","Extract color from a photo"),"eyedropper",.tonal){s.pick(.seed)}
        }
        Tile{
            HStack(spacing:6){
                ForEach([ToneRole.primary,.onPrimary,.primaryContainer,.secondary,.tertiary,.error,.surfaceVariant],id:\.self){ role in
                    Circle().fill(s.c(role)).overlay(Circle().stroke(s.c(.outlineVariant))).aspectRatio(1,contentMode:.fit).accessibilityLabel(role.rawValue)
                }
            }
            Text(s.t("Контраст кнопки","Button contrast")+"  "+String(format:"%.1f : 1",s.accentInk.ratio(s.accentInk.readable))).font(s.font(14,.medium))
            HStack {
                Press(s.t("Экспорт","Export"),"square.and.arrow.up",.tonal){s.shareSettings(theme:true)}
                Press(s.t("Импорт","Import"),"square.and.arrow.down",.outline){s.pick(.theme)}
            }
        }
        MascotLane()
        Press(s.t("Настроить астольфиков","Customize mascots"),"sparkles"){s.go(.tickers)}
    }
}
struct TickersPage:View{
    @EnvironmentObject var s:Studio
    var body:some View{
        MascotLane(height:192)
        HStack {
            Mark(s.t("Поглаживаний","Pets")+" · \(s.conf.pats)")
            Spacer()
            Press(s.t("Погладить всех","Pet all"),"heart.fill",.tonal,small:true){s.cheer()}
        }
        if s.conf[.safeMode] { Tile { FeatureSwitch(.safeMode);Text(s.t("Чтобы включить анимацию, выйдите из безопасного режима.","Turn off safe mode to enable motion.")) } }
        Tile(.surfaceContainerLow,spacing:8) {
            Meter(s.t("Количество","Count"),Double(s.conf.ticks.count),0...20){s.conf.ticks.count=Int($0)}
            Meter(s.t("Размер","Size"),Double(s.conf.ticks.size),24...96,1,"%.0f pt"){s.conf.ticks.size=Int($0)}
            Meter(s.t("Скорость","Speed"),s.conf.ticks.speed,0.2...3,0.1,"%.1f ×"){s.conf.ticks.speed=$0}
            Meter(s.t("Непрозрачность","Opacity"),Double(s.conf.ticks.opacity),20...100,5,"%.0f %%"){s.conf.ticks.opacity=Int($0)}
        }
        HStack(spacing:6){
            ForEach(0..<3,id:\.self){i in Press((s.english ? ["Party","Calm","None"]:["Праздник","Спокойно","Ноль"])[i],"",.tonal){s.conf.ticks.preset(i)}}
        }
        Tile{
            Text(s.t("Направление","Direction")).font(s.font(15,.bold))
            Tags(labels:s.english ? ["Right","Left","Bounce","Random"]:["Вправо","Влево","Туда-сюда","Случайно"],selected:s.conf.ticks.direction){s.conf.ticks.direction=$0}
            Text(s.t("Поведение","Behavior")).font(s.font(15,.bold))
            Tags(labels:s.english ? ["Mix","Run","Sit","Sleep","Dance","Jump"]:["Микс","Бег","Сидят","Спят","Танец","Прыжки"],selected:s.conf.ticks.behavior){s.conf.ticks.behavior=$0}
            Text(s.t("Где показывать","Show on")).font(s.font(15,.bold))
            Tags(labels:s.english ? ["Everywhere","Feed","Menu","Off"]:["Везде","Лента","Меню","Выкл."],selected:s.conf.ticks.placement){s.conf.ticks.placement=$0}
        }
        Tile{
            ForEach([Flag.react,.energy,.mascotSound,.showKeyboard,.pauseIdle],id:\.self){FeatureSwitch($0)}
            if s.conf[.pauseIdle]{
                Meter(s.t("До паузы, сек.","Idle seconds"),Double(s.conf.ticks.idleAfter),10...300,5){s.conf.ticks.idleAfter=Int($0)}
            }
        }
    }
}
