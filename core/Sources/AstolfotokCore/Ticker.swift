import Foundation

struct Runner: Equatable {
    var x:Double
    var y=0.0
    var pace:Double
    var direction:Double
    var phase:Double
    var act=Act.run
    var timer=0.0
    var next:Double
    var frame:Int { Int(phase*Double(act == .run ? 12 : 7)) % act.frames }
}
struct TickerEngine: Equatable {
    var sprites=[Runner]()
    private var seed:UInt64
    init(seed:UInt64=92){self.seed=seed}
    private mutating func random()->Double {
        seed=seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed>>32)/4294967296
    }
    private var lastDirection = -1
    mutating func pat(_ i:Int) {
        guard sprites.indices.contains(i) else{return}
        sprites[i].act = .heart;sprites[i].phase=0;sprites[i].timer=1.02
    }
    mutating func petAll(){ for i in sprites.indices {pat(i)} }
    mutating func advance(dt:Double,width:Double,options:TickerOptions){
        var opt=options;opt.adjust()
        guard width.isFinite,width>0,dt.isFinite,dt>=0 else{return}
        let delta=min(dt,0.12),speed=opt.speed
        if sprites.count>opt.count {sprites.removeLast(sprites.count-opt.count)}
        while sprites.count<opt.count {
            let index=sprites.count
            let x=(Double(index)+0.4)*width/Double(opt.count)
            let pace=0.8+0.4*random(),dir=random()<0.5 ? -1.0:1.0
            let phase=random(),next=2.4+random()*5.6
            sprites.append(Runner(x:x,pace:pace,direction:dir,phase:phase,next:next))
        }
        let edge=Double(opt.size)*0.46
        for i in sprites.indices {
            var a=sprites[i]
            if opt.direction==0 {a.direction=1}
            else if opt.direction==1 {a.direction = -1}
            else if opt.direction != lastDirection {a.direction=random()<0.5 ? -1:1}
            a.timer -= delta; a.next -= delta
            if a.timer<=0 {
                if opt.behavior==0 && a.next<=0 {
                    let tricks:[Act]=[.jump,.wave,.sit,.dance]
                    a.act=tricks[Int(random()*4)];a.next=2.2+random()*6.0
                    a.phase=0;a.timer=0.52+random()*0.5
                } else {
                    let actions:[Act]=[.run,.run,.sit,.sleep,.dance,.jump]
                    if a.act != actions[opt.behavior] {a.act=actions[opt.behavior];a.phase=0}
                }
            }
            a.phase=(a.phase+delta*(a.act == .run ? speed*a.pace:1)).truncatingRemainder(dividingBy:120)
            if a.act == .run || a.act == .jump {
                a.x += a.direction*speed*a.pace*delta*59
            }
            if opt.direction==2 {
                let left=min(width/2,edge),right=max(left,width-edge)
                if a.x<=left {a.x=left;a.direction=1}
                if a.x>=right {a.x=right;a.direction = -1}
            } else {
                let span=width+2*edge
                a.x=(a.x+edge).truncatingRemainder(dividingBy:span)
                if a.x<0 {a.x+=span}
                a.x-=edge
            }
            switch a.act {
            case .run:a.y=abs(sin(a.phase*9.425))*2
            case .jump,.heart:a.y=abs(sin(a.phase*5.5))*Double(opt.size)*0.31
            case .dance:a.y=abs(sin(a.phase*7))*5
            default:a.y=0
            }
            sprites[i]=a
        }
        lastDirection=opt.direction
    }
}
