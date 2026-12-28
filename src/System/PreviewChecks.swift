#if targetEnvironment(simulator)
import UIKit

extension Studio {
    // CI launches each view in a separate process. A ready file belongs to one PID.
    func signalPreview() {
        guard let screen=demo,ProcessInfo.processInfo.arguments.contains("-verify-preview") else{return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.85){[weak self] in
            guard let self=self else{return}
            var checks=["samples":self.media.count==6,"webp":Files.imageOK(),"profiles":self.profiles.isValid]
            if screen=="gray" || screen=="gray_feed"{
                checks["heart"]=self.heartInk.hex=="#808080"
                checks["buttons"]=self.accentInk.hex=="#808080"
                checks["tabs"]=self.tabInk.hex=="#808080"
                checks["view"]=self.page==(screen=="gray" ? Page.style:Page.feed)
            }
            if screen=="gray_feed",let original=self.active{
                checks["liked"]=original.favorite
                checks["decoded"]=ArtCache.image(original) != nil
                self.favorite(original)
                checks["unlike"]=self.active?.favorite==false
                self.favorite(original)
                self.shift(1)
                checks["next"]=self.active?.id != original.id
                self.shift(-1)
                checks["previous"]=self.active?.id==original.id && self.active?.favorite==true
            }
            if screen=="about"{
                for (i,ok) in Files.verify().enumerated(){checks["diagnostic\(i)"]=ok}
            }
            if screen=="accounts",let next=self.profiles.profiles.last {
                let first=self.profiles.selected
                self.choose(next.id)
                checks["switch"]=self.profiles.selected==next.id
                self.previousProfile()
                checks["back"]=self.profiles.selected==first
            }
            let url=Files.manager.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("ready-\(ProcessInfo.processInfo.processIdentifier).json")
            if let data=try? JSONEncoder().encode(checks){try? data.write(to:url,options:.atomic)}
        }
    }
}
#endif
