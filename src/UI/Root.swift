import SwiftUI
import Combine

public struct AstolfotokView:View {
    @StateObject private var studio=Studio()
    public init(){}
    public var body:some View {
        Root().environmentObject(studio).preferredColorScheme(studio.scheme)
    }
}
private struct TopOffset:PreferenceKey {
    static var defaultValue:CGFloat=0
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat){value=nextValue()}
}
struct Root:View {
    @EnvironmentObject var s:Studio
    @Environment(\.colorScheme) var osMode
    @Environment(\.scenePhase) var phase
    @Environment(\.horizontalSizeClass) var size
    @State var keyboard=false
    @State var compact=false
    var wide:Bool { size == .regular }
    var wantsTrack:Bool{
        let mode=s.conf.ticks.placement
        if s.conf.ticks.count==0 || s.conf[.safeMode] || mode==3 || (keyboard && !s.conf[.showKeyboard]){return false}
        if s.page == .style || s.page == .tickers || s.conf.onboarding{return false}
        if s.page == .feed{return mode != 2 && !s.conf[.clean]}
        return mode != 1
    }
    var body:some View{
        ZStack{
            s.c(.surface).ignoresSafeArea()
            if s.conf.onboarding {Welcome().transition(.opacity)}
            else if s.page == .feed {FeedPage().transition(.opacity)}
            else {
                HStack(spacing:0){
                    if wide {MenuBar(vertical:true)}
                    VStack(spacing:0){
                        header
                        panel
                        if !wide{MenuBar(vertical:false)}
                    }
                }
            }
            if wantsTrack && !s.menu{
                VStack(spacing:0){
                    Spacer()
                    Track().frame(height:CGFloat(s.conf.ticks.size)*1.4)
                        .padding(.bottom,s.page == .feed ? 3:wide ? 0:70)
                }.allowsHitTesting(true)
            }
            if s.menu{QuickSheet().zIndex(4)}
            if s.confirm != nil{AskPanel().zIndex(5)}
            if s.busy {
                s.c(.scrim).opacity(0.35).ignoresSafeArea()
                VStack(spacing:9){Medal(size:62);ProgressView().tint(s.c(.primary));Text(s.t("Обработка…","Working…")).font(s.font(14,.medium))}
                    .padding(22).background(s.c(.surface),in:RoundedRectangle(cornerRadius:28)).zIndex(6)
            }
            if let toast=s.toast{
                VStack{Spacer();Text(toast.text).font(s.font(15,.medium)).foregroundColor(s.c(.inverseOnSurface))
                    .padding(15).background(s.c(.inverseSurface),in:RoundedRectangle(cornerRadius:18)).padding(.horizontal,18)
                    .padding(.bottom,94)}.transition(.move(edge:.bottom).combined(with:.opacity)).allowsHitTesting(false).zIndex(7)
            }
        }
        .foregroundColor(s.foreground).font(s.font()).tint(s.c(.primary))
        .animation(.easeOut(duration:0.23),value:s.toast?.id)
        .onAppear{
            s.activate(osMode == .dark)
            s.makeDemoIfNeeded()
            #if targetEnvironment(simulator)
            s.signalPreview()
            #endif
        }
        .onChange(of:osMode){s.activate($0 == .dark)}
        .onChange(of:s.page){_ in compact=false;UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)}
        .onChange(of:phase){ state in
            if state == .background{
                s.flush()
                if s.conf[.biometrics]{s.unlocked=false;s.dialog=nil}
            }
        }
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillShowNotification)){_ in keyboard=true}
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillHideNotification)){_ in keyboard=false}
        .onOpenURL{s.openFile($0)}
        .sheet(item:$s.dialog){item in SheetContent(panel:item).environmentObject(s).preferredColorScheme(s.scheme)}
        .fileImporter(isPresented:$s.showPicker,allowedContentTypes:s.types,allowsMultipleSelection:[FileAction.files,.mine,.sticker,.avatar].contains(s.action)){s.importItems($0)}
    }
    var header:some View {
        HStack(spacing:10){
            if s.page.rawValue>=5 {
                Orb("chevron.left",s.t("Назад","Back")){s.go(s.previous)}
            }else if s.page == .home {Medal(size:42)}
            Text(s.page == .home ? "Astolfotok":s.name(s.page))
                .font(s.font(compact ? 21:s.page == .home ? 28:29,.bold)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength:0)
            if s.page == .home {
                Orb("magnifyingglass",s.t("Поиск","Search")){s.go(.features)}
            }
            if s.page == .settings {Orb("info",s.t("Диагностика","Diagnostics")){s.go(.about)}}
            else if s.page.rawValue<5 || s.page == .tiktok {
                Orb("gearshape",s.t("Настройки","Settings")){s.go(.settings)}
            }
        }.padding(.horizontal,18).frame(height:compact ? 61:77)
            .background((compact ? s.c(.surfaceContainerLow):s.c(.surface)).ignoresSafeArea(edges:.top))
            .animation(.easeInOut(duration:0.21),value:compact)
    }
    var panel:some View {
        ScrollView(showsIndicators:false){
            GeometryReader{proxy in
                Color.clear.preference(key:TopOffset.self,value:proxy.frame(in:.named("studio-scroll")).minY)
            }.frame(height:0)
            VStack(alignment:.leading,spacing:15){
                switch s.page {
                case .home:HomePage()
                case .features:FeaturesPage()
                case .downloads:DownloadsPage()
                case .accounts:AccountsPage()
                case .style:StylePage()
                case .tickers:TickersPage()
                case .collection:CollectionPage()
                case .about:DiagnosticPage()
                case .settings:SettingsPage()
                case .history:HistoryPage()
                case .tiktok:TikTokPage()
                case .feed:EmptyView()
                }
            }.frame(maxWidth:720,alignment:.leading).padding(.horizontal,18).padding(.bottom,wantsTrack ? CGFloat(s.conf.ticks.size)+35:28)
                .frame(maxWidth:.infinity)
        }.coordinateSpace(name:"studio-scroll")
            .onPreferenceChange(TopOffset.self){value in
                if value < -48 && !compact {compact=true}
                if value > -9 && compact {compact=false}
            }
            .id(s.page).transition(.opacity.combined(with:.offset(x:9)))
    }
}
struct MenuBar:View{
    @EnvironmentObject var s:Studio
    let vertical:Bool
    @Namespace var dock
    var items:some View{
        ForEach([Page.home,.features,.downloads,.accounts,.style],id:\.self){page in
            let active=(s.page.rawValue<5 ? s.page:s.previous)==page
            Button{
                s.go(page)
            }label:{
                VStack(spacing:4){
                    ZStack{
                        if active {Capsule().fill(Color(s.tabInk)).matchedGeometryEffect(id:"tab",in:dock)}
                        Image(systemName:page.symbol).font(.system(size:18,weight:active ? .semibold:.medium))
                            .foregroundColor(active ? s.tabText:s.muted)
                            .overlay(alignment:.topTrailing){
                                if page == .downloads && s.queue.active>0 {Circle().fill(s.c(.error)).frame(width:9,height:9).offset(x:4,y:-3)}
                            }
                    }.frame(width:54,height:31)
                    Text(s.name(page)).font(s.font(11,active ? .bold:.medium)).lineLimit(1).minimumScaleFactor(0.83)
                        .foregroundColor(active ? s.foreground:s.muted)
                }.frame(maxWidth:.infinity,minHeight:56).contentShape(Rectangle())
            }.buttonStyle(PulseStyle())
        }
    }
    var body:some View{
        if vertical {VStack(spacing:20){Medal().padding(.top,18);items;Spacer()}.frame(width:90).background(s.c(.surfaceContainerLow).ignoresSafeArea())}
        else {HStack(spacing:0){items}.padding(.horizontal,6).frame(height:70).background(s.c(.surfaceContainerLow).ignoresSafeArea(edges:.bottom))}
    }
}

struct Welcome:View{
    @EnvironmentObject var s:Studio
    @State var step=0
    var headings:[String]{s.english ? ["Meet Astolfotok","Your local feed","Choose your colors","Tiny companions","Ready to watch"]:["Привет, я Астольфо!","Своя лента","Выберите палитру","Астольфики","Всё готово"]}
    var captions:[String]{s.english ? ["Your videos, profiles and favorite images in one place.","Import a video from Files and personalize its controls. Files stay on this device.","Adjust each accent later, including hearts and navigation.","Tap one to give it a heart. Set the count to zero to hide the track.","Choose your first file or explore the style studio."]:["Соберите видео, любимые картинки и стикеры в своей медиатеке.","Откройте видео из Файлов и настройте просмотр. Коллекция хранится на этом устройстве.","Цвет лайков, кнопок и вкладок можно менять по отдельности.","Коснитесь миниатюры, чтобы погладить. Ноль отключает дорожку.","Добавьте первый файл или загляните в раздел «Стиль»."]}
    func finish(){
        withAnimation(.easeOut(duration:0.24)){s.conf.onboarding=false;s.page = s.landing}
        s.flush()
    }
    var body:some View{
        VStack(spacing:12){
            HStack{
                Image(systemName:"sparkles").foregroundColor(s.c(.primary))
                Text("Astolfotok").font(s.font(21,.bold))
                Spacer()
                Press(s.t("Пропустить","Skip"),"",.plain,small:true){finish()}
            }.padding(.horizontal,22).padding(.top,8)
            TabView(selection:$step){
                ForEach(0..<5,id:\.self){i in
                    GeometryReader{g in
                        ScrollView(showsIndicators:false){
                            VStack(spacing:17){
                                ZStack{
                                    StarFlower(lobes:11).fill(s.c(.primaryContainer))
                                    Circle().fill(s.c(.surface).opacity(0.35)).padding(30)
                                    Portrait(size:min(275,g.size.height*0.47))
                                    Image(systemName:"sparkles").font(.system(size:37)).foregroundColor(s.c(.tertiary)).offset(x:-95,y:-92)
                                    Image(systemName:"heart.fill").font(.system(size:27)).foregroundColor(Color(s.heartInk)).rotationEffect(.degrees(18)).offset(x:108,y:67)
                                }.frame(width:min(307,g.size.width-60),height:min(310,g.size.height*0.5))
                                Text(headings[i]).font(s.font(30,.bold)).minimumScaleFactor(0.86).multilineTextAlignment(.center)
                                Text(captions[i]).font(s.font(17)).foregroundColor(s.muted).multilineTextAlignment(.center).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
                                if i==2{PresetRow().padding(.horizontal,6)}
                                if i==3{MascotLane(height:80);Meter(s.t("На экране","On screen"),Double(s.conf.ticks.count),0...20){s.conf.ticks.count=Int($0)}}
                            }.frame(maxWidth:506,minHeight:g.size.height).padding(.horizontal,23).frame(maxWidth:.infinity)
                        }
                    }.tag(i)
                }
            }.tabViewStyle(.page(indexDisplayMode:.never))
            HStack(spacing:6){ForEach(0..<5,id:\.self){i in
                Capsule().fill(i==step ? s.buttonColor:s.c(.outlineVariant)).frame(width:i==step ? 28:7,height:7)
            }}
            HStack{
                if step>0{Orb("chevron.backward",s.t("Назад","Back")){withAnimation{step-=1}}}
                Press(step==4 ? s.t("Поехали!","Let's go!"):s.t("Далее","Next"),"arrow.right"){
                    if step==4{finish()}else{withAnimation{step+=1}}
                }
            }.frame(maxWidth:468).padding(.horizontal,25).padding(.bottom,19).padding(.top,9)
        }
    }
}
