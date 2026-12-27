import UIKit
import SwiftUI
import Combine

private final class ClockBridge:NSObject {
    weak var scene:SpriteView?
    @objc func update(_ link:CADisplayLink){scene?.tick(link)}
}
final class SpriteView:UIView {
    private static let atlas:CGImage?={
        guard let url=Bundle.main.url(forResource:"astolfo-atlas",withExtension:"png") else{return nil}
        return UIImage(contentsOfFile:url.path)?.cgImage
    }()
    private var clock:CADisplayLink?
    private var engine=TickerEngine()
    private var pieces=[CALayer]()
    private var lastTime:Double=0
    var idleSince=CACurrentMediaTime()
    var options=TickerOptions()
    var pet:()->Void={}
    var burst=0
    var lowPower=true,idle=false
    override init(frame:CGRect){
        super.init(frame:frame)
        clipsToBounds=true;backgroundColor = .clear
        addGestureRecognizer(UITapGestureRecognizer(target:self,action:#selector(tapped(_:))))
    }
    required init?(coder:NSCoder){return nil}
    override func didMoveToWindow(){
        super.didMoveToWindow();clock?.invalidate();clock=nil
        if window != nil {
            let bridge=ClockBridge();bridge.scene=self
            let link=CADisplayLink(target:bridge,selector:#selector(ClockBridge.update(_:)))
            link.preferredFramesPerSecond=60;link.add(to:.main,forMode:.common);clock=link
            lastTime=0
        }
    }
    deinit{clock?.invalidate()}
    func configure(_ opts:TickerOptions,burst value:Int){
        if options != opts {options=opts;idleSince=CACurrentMediaTime()}
        if value != burst{burst=value;idleSince=CACurrentMediaTime();engine.petAll()}
        clock?.isPaused=options.count==0
        if options.count==0{for piece in pieces{piece.removeFromSuperlayer()};pieces=[]}
    }
    func tick(_ link:CADisplayLink){
        let now=link.timestamp
        let delta=lastTime==0 ? 0:max(0,now-lastTime);lastTime=now
        guard bounds.width>0,window != nil else{return}
        if pieces.count==options.count {
            if UIApplication.shared.applicationState != .active {return}
            if lowPower && ProcessInfo.processInfo.isLowPowerModeEnabled || UIAccessibility.isReduceMotionEnabled {return}
            if idle && now-idleSince>Double(options.idleAfter) {return}
        }
        engine.advance(dt:delta,width:Double(bounds.width),options:options)
        CATransaction.begin();CATransaction.setDisableActions(true)
        while pieces.count>engine.sprites.count{pieces.removeLast().removeFromSuperlayer()}
        while pieces.count<engine.sprites.count{
            let part=CALayer();part.contents=Self.atlas;part.contentsGravity = .resize
            part.magnificationFilter = .linear;part.minificationFilter = .trilinear
            layer.addSublayer(part);pieces.append(part)
        }
        for (i,sprite) in engine.sprites.enumerated(){
            let part=pieces[i]
            let size=CGFloat(options.size)*(i%3==0 ? 1:i%3==1 ? 0.87:0.76)
            let row=Act.allCases.firstIndex(of:sprite.act) ?? 0
            part.contentsRect=CGRect(x:CGFloat(sprite.frame)/8,y:CGFloat(row)/7,width:1.0/8,height:1.0/7)
            part.bounds=CGRect(x:0,y:0,width:size,height:size)
            part.opacity=Float(options.opacity)/100
            part.position=CGPoint(x:CGFloat(sprite.x),y:bounds.height-size*0.49-CGFloat(sprite.y))
            part.setAffineTransform(CGAffineTransform(scaleX:sprite.direction>0 ? -1:1,y:1))
        }
        CATransaction.commit()
    }
    func hit(_ p:CGPoint)->Int?{pieces.indices.reversed().first{pieces[$0].frame.contains(p)}}
    override func point(inside point:CGPoint,with event:UIEvent?)->Bool {hit(point) != nil}
    @objc func tapped(_ g:UITapGestureRecognizer) {
        if let n=hit(g.location(in:self)){idleSince=CACurrentMediaTime();engine.pat(n);pet()}
    }
}
struct Track: UIViewRepresentable {
    @EnvironmentObject var s:Studio
    func makeUIView(context:Context)->SpriteView{SpriteView(frame:.zero)}
    func updateUIView(_ ui:SpriteView,context:Context){
        var opt=s.conf.ticks
        if s.conf[.safeMode]{opt.count=0}
        ui.configure(opt,burst:s.burst);ui.lowPower=s.conf[.energy];ui.idle=s.conf[.pauseIdle]
        ui.pet={ [weak s] in s?.pat() }
    }
}
struct MascotLane:View{
    @EnvironmentObject var s:Studio
    var height:CGFloat=105
    var body:some View {
        ZStack(alignment:.bottom){
            Skyline(night:s.palette.dark).frame(height:height).opacity(0.82)
            Rectangle().fill(s.c(.surfaceContainerHighest)).frame(height:8)
            Track().padding(.bottom,5)
            if s.conf.ticks.count==0 || s.conf[.safeMode]{
                Text(s.t("Дорожка выключена","Track is off")).font(s.font(14,.bold))
                    .foregroundColor(s.foreground).padding(10).background(s.c(.surface),in:Capsule()).padding(.bottom,16)
            }
        }.frame(height:height).clipShape(RoundedRectangle(cornerRadius:s.radius(21),style:.continuous))
    }
}
// Original skyline doubles as the local feed's empty state.
struct Skyline:View{
    var night:Bool=true
    var body:some View{
        Canvas { ctx,sz in
            let top=Color(Ink(night ? 0x241d4f:0xe9c5e0)),edge=Color(Ink(night ? 0xb36391:0xffd5b9))
            let rect=CGRect(origin:.zero,size:sz)
            ctx.fill(Path(rect),with:.linearGradient(Gradient(colors:[top,edge]),startPoint:.zero,endPoint:CGPoint(x:0,y:sz.height*0.7)))
            let r=min(sz.width,sz.height)*0.16
            let x=sz.width*0.64,y=sz.height*0.32
            ctx.fill(Path(ellipseIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2)),with:.color(Color(Ink(0xffdfb6))))
            for k in 0..<38 {
                let xx=sz.width*CGFloat((k*79+14)%113)/113,yy=sz.height*CGFloat((k*23+19)%97)/149
                ctx.fill(Path(ellipseIn:CGRect(x:xx,y:yy,width:2,height:2)),with:.color(.white.opacity(0.74)))
            }
            for level in 0..<3{
                let b=sz.width/CGFloat(13-level*3)
                for k in -1...14{
                    let left=CGFloat(k)*b+b*CGFloat(level)*0.24
                    let h=sz.height*(0.12+CGFloat(2-level)*0.145)+min(sz.width,sz.height)*CGFloat((k*17+level*5+56)%11)*0.014
                    let roof=sz.height-h
                    let rgb=night ? [0x835487,0x523e72,0x271f4c]:[0xeaa9b6,0xc086ad,0x956c9b]
                    let ink=Color(Ink(rgb[level]))
                    ctx.fill(Path(CGRect(x:left,y:roof,width:b+0.7,height:h)),with:.color(ink))
                    ctx.fill(Path(CGRect(x:left+b*0.24,y:roof-8,width:b*0.2,height:8)),with:.color(ink))
                    for j in 0..<7{for m in 0..<3 where (j*17+m*13+k*23+level)%5 != 0{
                        let lite=(j*31+m*127+k*41)%4==0
                        let win=CGRect(x:left+b*(0.15+CGFloat(m)*0.27),y:roof+CGFloat(j+1)*b*0.31,width:b*0.115,height:b*0.16)
                        ctx.fill(Path(win),with:.color(lite ? Color(Ink(0xFFCB89)):.white.opacity(0.13)))
                    }}
                }
            }
        }
    }
}
