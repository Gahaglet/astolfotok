import SwiftUI
import Combine
import AVFoundation

private final class FilmLayer:UIView{
    override class var layerClass:AnyClass {AVPlayerLayer.self}
    var film:AVPlayerLayer {layer as! AVPlayerLayer}
}
private struct FilmSurface:UIViewRepresentable{
    let player:AVPlayer
    func makeUIView(context:Context)->FilmLayer{let v=FilmLayer();v.film.videoGravity = .resizeAspect;v.film.player=player;return v}
    func updateUIView(_ uiView:FilmLayer,context:Context){if uiView.film.player !== player {uiView.film.player=player}}
}
struct FeedPage:View{
    @EnvironmentObject var s:Studio
    @Environment(\.scenePhase) var phase
    @State private var player=AVPlayer()
    @State private var current:UUID?
    @State private var paused=false
    @State private var timer=0
    @State private var position=0.0
    @State private var seeking=false
    @State private var heart=false
    @State private var ended=false
    @State private var showTitle=false
    private let second=Timer.publish(every:1,on:.main,in:.common).autoconnect()
    var suspended:Bool{s.menu || s.confirm != nil || s.dialog != nil || s.showPicker || s.busy || phase != .active}
    var body:some View {
        ZStack{
            Color.black.ignoresSafeArea()
            if let m=s.active{
                surface(m).id(m.id)
                    .frame(maxWidth:.infinity,maxHeight:.infinity).clipped().contentShape(Rectangle())
                    .onTapGesture(count:2){if s.conf[.gestures]{like(m,true)}else{toggle()}}
                    .onTapGesture{toggle()}
                    .onLongPressGesture{if s.conf[.gestures]{s.menu=true}}
                    .simultaneousGesture(DragGesture(minimumDistance:35).onEnded{v in
                        let d=v.translation
                        if abs(d.height)>max(45,abs(d.width)*1.16){s.shift(d.height<0 ? 1:-1)}
                    })
                    .accessibilityAction(named:s.t("Далее","Next")){s.shift(1)}
                if !s.conf[.clean] {
                    LinearGradient(colors:[.black.opacity(0.54),.clear,.clear,.black.opacity(0.8)],startPoint:.top,endPoint:.bottom).ignoresSafeArea().allowsHitTesting(false)
                    controls(m)
                    if s.conf[.fab]{FeedShortcut()}
                    if paused {
                        Button{toggle()}label:{Image(systemName:"play.fill").font(.system(size:29)).frame(width:68,height:68).background(.black.opacity(0.45),in:Circle())}
                            .accessibilityLabel(s.t("Смотреть","Play"))
                    }
                }
                if heart{HeartBadge(selected:true,size:97).shadow(color:.black.opacity(0.25),radius:12).transition(.scale.combined(with:.opacity)).allowsHitTesting(false)}
            }else{
                Skyline().ignoresSafeArea()
                VStack(spacing:16){
                    header
                    Spacer()
                    Portrait(size:143)
                    Text(s.t("Соберите свою ленту","Build your own feed")).font(s.font(26,.bold)).multilineTextAlignment(.center)
                    if !s.media.isEmpty{Text(s.t("Проверьте фильтры просмотра или добавьте ещё файлы.","Check feed filters or add more media.")).multilineTextAlignment(.center)}
                    Press(s.t("Из Файлов","Import from Files"),"folder.badge.plus",.filled,small:true){s.pick(.files)}
                    Spacer();Spacer()
                }.padding(20)
            }
        }.foregroundColor(.white).onAppear{load()}
            .onChange(of:s.active?.id){_ in load()}
            .onChange(of:suspended){wait in
                if wait{let now=player.currentTime().seconds;s.playTime=now.isFinite ? now:position;remember()}
                sync()
            }.onChange(of:s.conf.rate){_ in sync()}
            .onReceive(second){_ in tick()}
            .onReceive(NotificationCenter.default.publisher(for:.AVPlayerItemDidPlayToEndTime)){note in
                guard let item=note.object as? AVPlayerItem,item === player.currentItem else{return}
                if s.conf[.loop] {seek(0);sync()}
                else if s.conf[.autoNext] && s.available.count>1 {s.shift(1)}
                else{ended=true;paused=true;sync()}
            }
            .onDisappear{remember();player.pause();player.replaceCurrentItem(with:nil);current=nil;s.flush()}
    }
    @ViewBuilder func surface(_ m:Medium)->some View {
        if m.kind == .video {FilmSurface(player:player)}
        else if m.kind == .audio {
            ZStack{
                Skyline()
                StarFlower().fill(s.c(.primaryContainer)).frame(width:219,height:219)
                Portrait(size:189)
            }
        }else{AnimatedImage(file:Files.path(m))}
    }
    var header:some View{
        HStack(spacing:12){
            action("chevron.left",s.t("Назад","Back")){s.go(s.previous)}
            if s.conf[.profileChip] && s.unlocked {
                Text("@"+s.person).font(s.font(15,.semibold)).lineLimit(1).padding(.horizontal,14).frame(height:38)
                    .background(.black.opacity(0.38),in:Capsule())
                    .onTapGesture(count:2){s.previousProfile()}
                    .onTapGesture{s.go(.accounts)}
            }
            Spacer()
            action("ellipsis",s.t("Действия","Actions")){s.menu=true}
        }
    }
    func action(_ icon:String,_ label:String,_ act:@escaping ()->Void)->some View{
        Button(action:act){
            Image(systemName:icon).font(.system(size:20,weight:.semibold)).frame(width:45,height:45).background(.black.opacity(0.36),in:Circle())
        }.buttonStyle(PulseStyle()).accessibilityLabel(label)
    }
    func controls(_ m:Medium)->some View {
        VStack(spacing:8){
            header
            Spacer(minLength:0)
            HStack(alignment:.bottom){
                if s.conf[.titles]{
                    VStack(alignment:.leading,spacing:9){
                        HStack{
                            Text("@"+m.author).font(s.font(20,.bold)).lineLimit(1)
                            if s.conf[.markSeen] && m.seen {Image(systemName:"checkmark.circle.fill")}
                        }
                        Text(m.caption).lineLimit(showTitle ? 6:2).font(s.font(16,.medium)).onTapGesture{showTitle.toggle()}
                        Text((m.isMovie ? String(format:"%g×",s.conf.rate)+"   ·   ":"")+Files.path(m).pathExtension.uppercased()+"   ·   "+s.count(m.bytes))
                            .font(s.font(12,.medium)).foregroundColor(.white.opacity(0.82))
                    }.shadow(color:.black.opacity(0.63),radius:3).padding(.bottom,5)
                }
                Spacer(minLength:0)
                VStack(spacing:12){
                    Button{like(m,false)}label:{HeartBadge(selected:m.favorite,size:31).frame(width:49,height:49).background(.black.opacity(0.42),in:Circle())}
                    action("square.and.arrow.up",s.t("Поделиться","Share")){s.present(.share([Files.path(m)]))}
                    action("viewfinder",s.t("Без кнопок","Hide controls")){s.conf[.clean]=true}
                    if s.available.count>1{action("chevron.down",s.t("Далее","Next")){s.shift(1)}}
                }
            }
            if m.isMovie && m.duration>0{
                HStack{
                    Text(s.duration(position)).font(s.font(12,.medium)).monospacedDigit()
                    Slider(value:$position,in:0...m.duration,onEditingChanged:{moving in seeking=moving;if !moving{seek(position)}})
                        .tint(s.buttonColor)
                    Text(s.duration(m.duration)).font(s.font(12,.medium)).monospacedDigit()
                }
            }
        }.padding(.horizontal,16).padding(.top,5).padding(.bottom,s.conf.ticks.count>0 && s.conf.ticks.placement<2 ? CGFloat(s.conf.ticks.size)+18:15)
    }
    func like(_ m:Medium,_ doubleTap:Bool){
        if !doubleTap || !m.favorite{s.favorite(m)}
        if (doubleTap || !m.favorite) && s.conf[.react]{
            withAnimation(.spring(response:0.23,dampingFraction:0.64)){heart=true}
            DispatchQueue.main.asyncAfter(deadline:.now()+0.58){withAnimation(.easeOut(duration:0.2)){heart=false}}
        }
    }
    func toggle(){
        if s.conf[.clean]{s.conf[.clean]=false;return}
        if ended {seek(0)}
        paused.toggle();sync()
    }
    func remember(){
        guard let id=current,s.conf[.resume],player.currentItem != nil else{return}
        let value=player.currentTime().seconds
        if value.isFinite{s.updateMedia(id){$0.position=ended ? 0:max(0,value)}}
    }
    func load(){
        guard s.active?.id != current else{return}
        remember();player.pause();player.replaceCurrentItem(with:nil)
        current=s.active?.id;position=0;timer=0;ended=false;seeking=false;showTitle=false
        guard let item=s.active else{return}
        paused=item.isMovie && !s.conf[.autoplay]
        if item.isMovie{
            player.replaceCurrentItem(with:AVPlayerItem(url:Files.path(item)))
            if s.conf[.resume] && item.position>0 && item.position<item.duration-0.4 {seek(item.position)}
        }
        s.viewed(item);sync()
    }
    func sync(){
        if suspended || paused || player.currentItem==nil{player.pause()}
        else{player.playImmediately(atRate:Float(s.conf.rate))}
    }
    func seek(_ new:Double){
        ended=false;position=new
        player.seek(to:CMTime(seconds:new,preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero)
    }
    func tick(){
        guard !suspended,!paused,!seeking,let m=s.active else{return}
        if player.currentItem?.status == .failed{paused=true;s.notify(s.t("Ошибка воспроизведения","Playback failed"));return}
        if m.isMovie{
            let time=player.currentTime().seconds
            if time.isFinite{position=time.clamped(0,m.duration)}
            if player.timeControlStatus == .waitingToPlayAtSpecifiedRate {return}
        }
        timer+=1
        s.usage.record(Files.today,seconds:1)
        if timer%10==0{s.persistSoon()}
        if s.conf[.reminder] && s.usage.needsBreak(minutes:s.conf.reminderMinutes){s.confirm = .breakTime;return}
        if s.conf[.autoNext] && timer>=s.conf.autoSeconds && s.available.count>1 {timer=0;s.shift(1)}
    }
}
struct FeedShortcut:View{
    @EnvironmentObject var s:Studio
    @State private var right=true
    @State private var y:CGFloat=0.24
    @GestureState private var delta:CGSize = .zero
    var body:some View{
        GeometryReader{geo in
            let w=geo.size.width,h=geo.size.height
            let cx=right ? w-40:40
            let cy=max(80,min(h-92,y*h))
            Button{s.menu=true}label:{
                Portrait(size:49).padding(5).background(s.buttonColor,in:RoundedRectangle(cornerRadius:20))
                    .shadow(color:.black.opacity(0.21),radius:7,x:0,y:4)
            }.buttonStyle(PulseStyle()).accessibilityLabel(s.t("Быстрые действия","Quick actions"))
                .position(x:cx+delta.width,y:cy+delta.height)
                .simultaneousGesture(DragGesture(minimumDistance:8).updating($delta){v,offset,_ in offset=v.translation}
                    .onEnded{v in withAnimation(.spring(response:0.3,dampingFraction:0.8)){right=cx+v.translation.width>w/2;y=(cy+v.translation.height)/max(1,h)}})
        }
    }
}
struct QuickSheet:View{
    @EnvironmentObject var s:Studio
    @GestureState var pull:CGFloat=0
    var body:some View{
        GeometryReader{geo in
            ZStack(alignment:.bottom){
                Color.black.opacity(0.45).ignoresSafeArea().onTapGesture{s.menu=false}
                VStack(spacing:10){
                    Capsule().fill(s.muted).frame(width:39,height:4).padding(.vertical,9)
                    HStack{
                        Medal(size:42)
                        Text(s.t("Быстрые действия","Quick actions")).font(s.font(21,.bold))
                        Spacer()
                        Orb("xmark",s.t("Закрыть","Close")){s.menu=false}
                    }
                    ScrollView(showsIndicators:false){
                        VStack(alignment:.leading,spacing:14){
                            if let m=s.active{
                                if m.isMovie {
                                    Eyebrow(s.t("Скорость","Playback speed"))
                                    Tags(labels:Preferences.rates.map{String(format:"%g×",$0)},selected:Preferences.rates.firstIndex(of:s.conf.rate) ?? 2){s.conf.rate=Preferences.rates[$0]}
                                }
                                HStack{
                                    Press(s.t("Экспорт","Export"),"square.and.arrow.up"){s.menu=false;s.export(m)}
                                    Press(s.t("Описание","Copy text"),"doc.on.doc",.tonal){s.menu=false;s.copy(m.postText)}
                                }
                                if m.kind == .video{
                                    HStack{
                                        Press(s.t("Кадр","Frame"),"camera",.tonal){s.menu=false;s.saveFrame(m,s.playTime)}
                                        Press(s.t("Звук","Audio"),"waveform",.tonal){s.menu=false;s.export(m,audio:true)}
                                    }
                                }
                                Jump("info.circle",m.caption,s.t("Детали и QR-код","Details and QR code")){s.menu=false;s.present(.inspect(m))}
                            }
                            Tile(.surfaceContainerLow,spacing:6,space:13){
                                FeatureSwitch(.clean)
                                FeatureSwitch(.loop)
                                FeatureSwitch(.autoNext)
                                if s.conf[.autoNext]{Meter(s.t("Интервал, с","Interval, s"),Double(s.conf.autoSeconds),3...30){s.conf.autoSeconds=Int($0)}}
                            }
                            HStack{
                                Press(s.name(.style),"paintpalette.fill",.tonal){s.go(.style)}
                                Press(s.name(.tickers),"sparkles",.tonal){s.go(.tickers)}
                            }
                            Jump("folder",s.name(.downloads)){s.go(.downloads)}
                            Jump("person.2",s.name(.accounts)){s.go(.accounts)}
                            Jump("house",s.name(.home)){s.go(.home)}
                        }.padding(.bottom,23)
                    }
                }.padding(.horizontal,18).frame(maxWidth:580).frame(height:min(625,geo.size.height*0.79))
                    .background(s.c(.surface),in:RoundedRectangle(cornerRadius:s.radius(30),style:.continuous))
                    .background(VStack{Spacer();s.c(.surface).frame(height:45).ignoresSafeArea(edges:.bottom)})
                    .offset(y:pull)
                    .simultaneousGesture(DragGesture(minimumDistance:12).updating($pull){v,offset,_ in
                        if v.startLocation.y<94{offset=max(0,v.translation.height)}
                    }.onEnded{v in if v.startLocation.y<94 && v.translation.height>68{s.menu=false}})
            }
        }.transition(.move(edge:.bottom))
    }
}
