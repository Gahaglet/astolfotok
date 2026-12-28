import SwiftUI
import UIKit

extension Color {
    init(_ ink:Ink){self.init(.sRGB,red:ink.r,green:ink.g,blue:ink.b,opacity:1)}
}
extension Studio {
    func c(_ role:ToneRole)->Color{Color(palette[role])}
    var foreground:Color { c(.onSurface) }
    var muted:Color { c(.onSurfaceVariant) }
    var accentInk:Ink {conf.look.buttonHex.isEmpty ? palette[.primary]:Ink(hex:conf.look.buttonHex)}
    var buttonColor:Color {Color(accentInk)}
    var labelColor:Color {Color(accentInk.readable)}
    var heartInk:Ink {conf.look.likeHex.isEmpty ? Ink(0xe83e76):Ink(hex:conf.look.likeHex)}
    var tabInk:Ink {conf.look.tabHex.isEmpty ? palette[.primaryContainer]:Ink(hex:conf.look.tabHex)}
    var tabText:Color {conf.look.tabHex.isEmpty ? c(.onPrimaryContainer):Color(tabInk.readable)}
    func radius(_ r:CGFloat)->CGFloat{r*CGFloat(conf.look.radius)}
    func font(_ n:CGFloat=15,_ weight:Font.Weight = .regular)->Font{
        .system(size:n,weight:weight,design:conf[.roundFont] ? .rounded:.default)
    }
    func name(_ p:Page)->String{
        let ru=["Главная","Функции","Загрузки","Профили","Стиль","Астольфики","Стикеры и аватарки","Диагностика","Лента","Настройки","История","TikTok"]
        let en=["Home","Features","Library","Profiles","Style","Mascots","Stickers & avatars","Diagnostics","Feed","Settings","History","TikTok"]
        return (english ? en:ru)[p.rawValue]
    }
    var presets:[String] {
        english ? ["Rose","Sakura","Lavender","Mint","Night neon","Kamensk–09","Mono"]:["Роза","Сакура","Лаванда","Мята","Ночной неон","Каменск-09","Ч/Б"]
    }
    func count(_ value:Int64)->String{ByteCountFormatter.string(fromByteCount:value,countStyle:.file)}
    func duration(_ t:Double)->String{String(format:"%d:%02d",Int(t)/60,Int(t)%60)}
    func binding<T>(_ key:WritableKeyPath<Preferences,T>)->Binding<T>{
        Binding(get:{self.conf[keyPath:key]},set:{self.conf[keyPath:key]=$0})
    }
}
enum ActionStyle {case filled,tonal,outline,plain,raised,destructive}
struct PulseStyle:ButtonStyle {
    var radius:CGFloat=30
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .overlay(GeometryReader { proxy in
                Circle().fill(Color.primary.opacity(configuration.isPressed ? 0.13:0))
                    .frame(width:proxy.size.width*1.6,height:proxy.size.width*1.6)
                    .scaleEffect(configuration.isPressed ? 1:0.02)
                    .position(x:proxy.size.width/2,y:proxy.size.height/2)
            }.clipShape(RoundedRectangle(cornerRadius:radius,style:.continuous)).allowsHitTesting(false))
            .scaleEffect(configuration.isPressed ? 0.97:1)
            .animation(.spring(response:0.27,dampingFraction:0.87),value:configuration.isPressed)
    }
}
struct StarFlower:Shape{
    var lobes=12
    func path(in r:CGRect)->Path{
        var p=Path()
        for i in 0...300{
            let a=Double(i)*Double.pi*2/300
            let k=0.93+0.07*cos(a*Double(lobes))
            let q=CGPoint(x:r.midX+r.width*0.5*CGFloat(k*cos(a)),y:r.midY+r.height*0.5*CGFloat(k*sin(a)))
            if i==0{p.move(to:q)}else{p.addLine(to:q)}
        }
        p.closeSubpath();return p
    }
}
struct Portrait:View{
    var size:CGFloat=60
    var body:some View {
        Image(uiImage:Files.mascot).resizable().interpolation(.high).scaledToFit()
            .frame(width:size,height:size).accessibilityLabel("Astolfo")
    }
}
struct Medal:View{
    @EnvironmentObject var s:Studio
    var size:CGFloat=55
    var body:some View {
        StarFlower().fill(s.c(.primaryContainer))
            .frame(width:size,height:size).overlay(Portrait(size:size*0.99))
    }
}
struct Tile<Content:View>:View {
    @EnvironmentObject var s:Studio
    let role:ToneRole,spacing:CGFloat,space:CGFloat
    let border:Bool
    let content:Content
    init(_ role:ToneRole = .surfaceContainerLow,spacing:CGFloat=13,space:CGFloat=17,border:Bool=false,@ViewBuilder content:()->Content){
        self.role=role;self.spacing=spacing;self.space=space;self.border=border;self.content=content()
    }
    var body:some View{
        VStack(alignment:.leading,spacing:spacing){ content }
            .frame(maxWidth:.infinity,alignment:.leading).padding(space)
            .background(s.c(role),in:RoundedRectangle(cornerRadius:s.radius(24),style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:s.radius(24),style:.continuous).stroke(s.c(.outlineVariant).opacity(border ? 1:0)))
    }
}
struct Press:View{
    @EnvironmentObject var s:Studio
    let text:String,icon:String,variant:ActionStyle,compact:Bool
    let block:()->Void
    init(_ text:String,_ icon:String="",_ variant:ActionStyle = .filled,small:Bool=false,_ block:@escaping()->Void){
        self.text=text;self.icon=icon;self.variant=variant;self.compact=small;self.block=block
    }
    var background:Color{
        switch variant{case .filled:return s.buttonColor;case .tonal:return s.c(.secondaryContainer)
        case .raised:return s.c(.surfaceContainerLowest);case .destructive:return s.c(.error)
        case .outline,.plain:return .clear}
    }
    var ink:Color{
        switch variant{case .filled:return s.labelColor;case .tonal:return s.c(.onSecondaryContainer)
        case .destructive:return s.c(.onError);default:return s.c(.primary)}
    }
    var body:some View{
        Button(action:block){
            HStack(spacing:7){
                if !icon.isEmpty{Image(systemName:icon).accessibilityHidden(true)}
                Text(text).font(s.font(14,.semibold)).lineLimit(2).minimumScaleFactor(0.82)
            }
            .foregroundColor(ink).padding(.horizontal,compact ? 14:12)
            .frame(maxWidth:compact ? nil:.infinity,minHeight:compact ? 40:48)
            .background(background,in:Capsule())
            .overlay(Capsule().stroke(s.c(.outline).opacity(variant == .outline ? 1:0)))
            .contentShape(Capsule())
        }.buttonStyle(PulseStyle())
    }
}
struct Orb:View{
    @EnvironmentObject var s:Studio
    var icon:String,hint:String
    var selected:Bool
    var act:()->Void
    init(_ icon:String,_ hint:String,on:Bool=false,_ act:@escaping()->Void){
        self.icon=icon;self.hint=hint;self.selected=on;self.act=act
    }
    var body:some View{
        Button(action:act){
            Image(systemName:icon).font(.system(size:17,weight:.semibold))
                .foregroundColor(selected ? s.labelColor:s.foreground)
                .frame(width:44,height:44)
                .background(selected ? s.buttonColor:s.c(.surfaceContainer),in:Circle())
        }.buttonStyle(PulseStyle()).accessibilityLabel(hint).help(hint)
    }
}
struct Mark:View{
    @EnvironmentObject var s:Studio
    let text:String
    let bright:Bool
    init(_ text:String,_ bright:Bool=true){ self.text=text;self.bright=bright }
    var body:some View{
        Text(text).font(s.font(12,.semibold)).lineLimit(1).minimumScaleFactor(0.86)
            .foregroundColor(s.c(bright ? .onTertiaryContainer:.onSurfaceVariant))
            .padding(.horizontal,10).padding(.vertical,6)
            .background(s.c(bright ? .tertiaryContainer:.surfaceContainerHighest),in:Capsule())
    }
}
struct Eyebrow:View{
    @EnvironmentObject var s:Studio
    var text:String
    init(_ text:String){self.text=text}
    var body:some View{
        Text(text).font(s.font(15,.bold)).foregroundColor(s.c(.primary))
            .frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,5).padding(.top,5)
    }
}
struct Flip:View {
    @EnvironmentObject var s:Studio
    var on:Bool
    var body:some View{
        ZStack(alignment:on ? .trailing:.leading){
            Capsule().fill(on ? s.buttonColor:s.c(.surfaceContainerHighest))
                .overlay(Capsule().stroke(on ? .clear:s.c(.outline),lineWidth:1.6))
            Circle().fill(on ? s.labelColor:s.c(.outline)).frame(width:on ? 24:17,height:on ? 24:17)
                .overlay(Group{if on{Image(systemName:"checkmark").font(.system(size:12,weight:.bold)).foregroundColor(s.buttonColor)}})
                .padding(.horizontal,on ? 4:7)
        }.frame(width:51,height:32).animation(.spring(response:0.26,dampingFraction:0.75),value:on)
        .accessibilityValue(on ? s.t("Включено","On"):s.t("Выключено","Off"))
    }
}
struct FeatureSwitch:View{
    @EnvironmentObject var s:Studio
    let flag:Flag
    init(_ flag:Flag){self.flag=flag}
    var body:some View{
        Button{ s.changeFlag(flag) }label:{
            HStack{Text(s.flagText(flag).0).font(s.font(15,.medium)).multilineTextAlignment(.leading)
                Spacer();Flip(on:s.conf[flag])}.foregroundColor(s.foreground).frame(minHeight:42)
        }.buttonStyle(PulseStyle(radius:12))
    }
}
struct Jump:View{
    @EnvironmentObject var s:Studio
    let icon:String,title:String,detail:String
    let action:()->Void
    init(_ icon:String,_ title:String,_ detail:String="",_ action:@escaping()->Void){
        self.icon=icon;self.title=title;self.detail=detail;self.action=action
    }
    var body:some View{
        Button(action:action){
            HStack(spacing:13){
                Image(systemName:icon).font(.system(size:19,weight:.medium))
                    .foregroundColor(s.c(.onPrimaryContainer)).frame(width:43,height:43)
                    .background(s.c(.primaryContainer),in:RoundedRectangle(cornerRadius:s.radius(15),style:.continuous))
                VStack(alignment:.leading,spacing:4){
                    Text(title).font(s.font(16,.semibold)).foregroundColor(s.foreground)
                    if !detail.isEmpty{Text(detail).font(s.font(13)).foregroundColor(s.muted).fixedSize(horizontal:false,vertical:true)}
                }
                Spacer(minLength:4);Image(systemName:"chevron.right").font(s.font(13,.semibold)).foregroundColor(s.muted)
            }.frame(minHeight:48).contentShape(Rectangle()).multilineTextAlignment(.leading)
        }.buttonStyle(PulseStyle(radius:14))
    }
}
struct Tags:View{
    @EnvironmentObject var s:Studio
    let labels:[String],selected:Int
    let choose:(Int)->Void
    var body:some View{
        ScrollView(.horizontal,showsIndicators:false){
            HStack(spacing:7){
                ForEach(labels.indices,id:\.self){ i in
                    Button{choose(i)}label:{
                        HStack(spacing:5){
                            if i==selected {Image(systemName:"checkmark").font(.system(size:12,weight:.bold))}
                            Text(labels[i])
                        }.font(s.font(14,.semibold)).foregroundColor(i==selected ? s.tabText:s.foreground)
                            .padding(.horizontal,13).frame(height:37)
                            .background(i==selected ? Color(s.tabInk):s.c(.surface),in:RoundedRectangle(cornerRadius:s.radius(12),style:.continuous))
                            .overlay(RoundedRectangle(cornerRadius:s.radius(12),style:.continuous).stroke(i==selected ? Color.clear:s.c(.outlineVariant)))
                    }.buttonStyle(PulseStyle(radius:12))
                }
            }.padding(.vertical,2)
        }
    }
}
struct Meter:View{
    @EnvironmentObject var s:Studio
    let name:String,value:Double,range:ClosedRange<Double>,step:Double,format:String
    let changed:(Double)->Void
    init(_ name:String,_ value:Double,_ range:ClosedRange<Double>,_ step:Double=1,_ format:String="%.0f",change:@escaping(Double)->Void){
        self.name=name;self.value=value;self.range=range;self.step=step;self.format=format;self.changed=change
    }
    var body:some View{
        VStack(spacing:4){
            HStack{Text(name).font(s.font(14,.semibold));Spacer();Mark(String(format:format,value))}
            GeometryReader{g in
                let full=max(1,g.size.width-14)
                let x=CGFloat((value-range.lowerBound)/(range.upperBound-range.lowerBound))*full
                ZStack(alignment:.leading){
                    Capsule().fill(s.c(.surfaceContainerHighest)).frame(height:12)
                    Capsule().fill(s.buttonColor).frame(width:max(4,x+5),height:12)
                    HStack{Circle().frame(width:4,height:4);Spacer();Circle().frame(width:4,height:4)}
                        .padding(.horizontal,4).foregroundColor(s.muted)
                    Capsule().fill(s.buttonColor).frame(width:7,height:32).overlay(Capsule().stroke(s.c(.surface),lineWidth:2)).offset(x:x+3)
                }.frame(height:38).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onChanged{ p in
                    let q=Double((p.location.x-7)/full).clamped(0,1)
                    let v=range.lowerBound+step*(q*(range.upperBound-range.lowerBound)/step).rounded()
                    changed(v.clamped(range.lowerBound,range.upperBound))
                })
            }.frame(height:38)
        }.accessibilityElement(children:.combine).accessibilityLabel(name).accessibilityValue(String(format:format,value))
            .accessibilityAdjustableAction{d in changed((value+(d == .increment ? step:-step)).clamped(range.lowerBound,range.upperBound))}
    }
}

struct FieldSkin:ViewModifier {
    @EnvironmentObject var s:Studio
    func body(content:Content)->some View {
        content.font(s.font(16)).padding(.horizontal,14).frame(minHeight:49)
            .background(s.c(.surfaceContainerHighest),in:RoundedRectangle(cornerRadius:s.radius(15),style:.continuous))
            .foregroundColor(s.foreground).tint(s.c(.primary))
    }
}
extension View {func fieldSkin()->some View{modifier(FieldSkin())}}
