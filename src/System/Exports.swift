import UIKit
import AVFoundation
import SwiftUI
import CoreImage.CIFilterBuiltins

enum ArtCache{
    static let thumbs=NSCache<NSString,UIImage>()
    static func image(_ m:Medium,limit:Int=512)->UIImage? {
        let id=(m.id.uuidString+"-"+String(limit)) as NSString
        if let result=thumbs.object(forKey:id){return result}
        let url=Files.path(m)
        var pic:UIImage?
        if m.kind == .video {
            let g=AVAssetImageGenerator(asset:AVURLAsset(url:url));g.appliesPreferredTrackTransform=true
            g.maximumSize=CGSize(width:limit,height:limit)
            if let cg=try? g.copyCGImage(at:.zero,actualTime:nil){pic=UIImage(cgImage:cg)}
        }else if m.kind != .audio,let src=CGImageSourceCreateWithURL(url as CFURL,nil){
            let options:[CFString:Any]=[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:limit]
            if let cg=CGImageSourceCreateThumbnailAtIndex(src,0,options as CFDictionary){pic=UIImage(cgImage:cg)}
        }
        if let img=pic{thumbs.totalCostLimit=40*1024*1024;thumbs.setObject(img,forKey:id,cost:Int(img.size.width*img.size.height)*4)}
        return pic
    }
    static func qr(_ text:String)->UIImage?{
        let f=CIFilter.qrCodeGenerator();f.message=Data(text.utf8);f.correctionLevel="M"
        guard let output=f.outputImage?.transformed(by:CGAffineTransform(scaleX:9,y:9)),
              let cg=CIContext().createCGImage(output,from:output.extent) else{return nil}
        return UIImage(cgImage:cg)
    }
}
enum VideoAction {case sound,frame,movie}
extension Studio {
    func copy(_ text:String){
        UIPasteboard.general.setItems([[UTTypePlain:text]],options:[.localOnly:true])
        notify(t("Скопировано","Copied"))
    }
    private var UTTypePlain:String {"public.utf8-plain-text"}
    func saveFrame(_ m:Medium,_ time:Double){
        let g=AVAssetImageGenerator(asset:AVURLAsset(url:Files.path(m)))
        g.appliesPreferredTrackTransform=true
        let t=CMTime(seconds:max(0,time),preferredTimescale:600)
        g.requestedTimeToleranceAfter=CMTime(value:1,timescale:30)
        g.requestedTimeToleranceBefore=g.requestedTimeToleranceAfter
        busy=true
        DispatchQueue.global(qos:.userInitiated).async{
            let image=try? g.copyCGImage(at:t,actualTime:nil)
            let data=image.flatMap{UIImage(cgImage:$0).pngData()}
            DispatchQueue.main.async{
                self.busy=false
                if let data=data{self.share("frame-"+String(m.id.uuidString.prefix(8))+".png",data)}
                else{self.notify(self.t("Кадр недоступен","Frame unavailable"))}
            }
        }
    }
    func exportImage(_ m:Medium){
        guard conf[.logoStamp],let image=ArtCache.image(m,limit:4096) else{present(.share([Files.path(m)]));return}
        let size=image.size
        let stamp=min(size.width,size.height)*0.19
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let result=UIGraphicsImageRenderer(size:size,format:format).pngData{_ in
            image.draw(in:CGRect(origin:.zero,size:size))
            Files.mascot.draw(in:CGRect(x:size.width-stamp*1.1,y:size.height-stamp*1.1,width:stamp,height:stamp),blendMode:.normal,alpha:0.75)
        }
        share("Astolfotok-"+String(m.id.uuidString.prefix(8))+".png",result)
    }
    func export(_ m:Medium,audio:Bool=false){
        guard Files.valid(m) else{return}
        if m.isImage {exportImage(m);return}
        if m.kind == .audio || !audio && !conf[.logoStamp] && conf.quality==0 {present(.share([Files.path(m)]));return}
        let asset=AVURLAsset(url:Files.path(m))
        if audio && asset.tracks(withMediaType:.audio).isEmpty {notify(t("Нет аудиодорожки","No audio track"));return}
        let requested=[1080:AVAssetExportPreset1920x1080,720:AVAssetExportPreset1280x720,480:AVAssetExportPreset640x480]
        let candidates=AVAssetExportSession.exportPresets(compatibleWith:asset)
        let chosen=audio ? AVAssetExportPresetAppleM4A:requested[conf.quality] ?? AVAssetExportPresetHighestQuality
        let preset=candidates.contains(chosen) ? chosen:audio ? AVAssetExportPresetAppleM4A:AVAssetExportPresetHighestQuality
        guard let session=AVAssetExportSession(asset:asset,presetName:preset) else{notify(t("Этот формат не поддерживается","Unsupported format"));return}
        let ext=audio ? "m4a":"mp4"
        let url=Files.user.appendingPathComponent("Exports").appendingPathComponent(UUID().uuidString+"."+ext)
        session.outputURL=url;session.outputFileType=audio ? .m4a:.mp4
        if conf[.logoStamp] && !audio,let track=asset.tracks(withMediaType:.video).first{
            let composition=AVMutableVideoComposition()
            let transform=track.preferredTransform
            let frame=CGRect(origin:.zero,size:track.naturalSize).applying(transform)
            let size=frame.size
            composition.renderSize=size
            let frames=Int32(max(1,min(60,track.nominalFrameRate.rounded())))
            composition.frameDuration=CMTime(value:1,timescale:frames)
            let layer=AVMutableVideoCompositionLayerInstruction(assetTrack:track)
            layer.setTransform(transform.concatenating(CGAffineTransform(translationX:-frame.minX,y:-frame.minY)),at:.zero)
            let instruction=AVMutableVideoCompositionInstruction()
            instruction.timeRange=CMTimeRange(start:.zero,duration:asset.duration);instruction.layerInstructions=[layer]
            composition.instructions=[instruction]
            let outer=CALayer(),video=CALayer(),mascot=CALayer()
            outer.frame=CGRect(origin:.zero,size:size);video.frame=outer.frame
            let side=min(size.width,size.height)*0.19
            mascot.frame=CGRect(x:size.width-side*1.1,y:side*0.1,width:side,height:side)
            mascot.contents=Files.mascot.cgImage;mascot.opacity=0.75
            outer.addSublayer(video);outer.addSublayer(mascot)
            composition.animationTool=AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer:video,in:outer)
            session.videoComposition=composition
        }
        busy=true
        session.exportAsynchronously {
            DispatchQueue.main.async {
                self.busy=false
                if session.status == .completed {self.present(.share([url]));StudioLog.add(.exported)}
                else{self.notify(self.t("Не удалось создать копию","Export failed"))}
            }
        }
    }

    // Sample records are created only when the simulator is launched with -screen.
    func makeDemoIfNeeded(){
        #if targetEnvironment(simulator)
        guard demo != nil,media.isEmpty else{return}
        let names=["Закат над Каменском","Вечерняя смена","Старая электричка","Розовое небо","Утро у реки","Архив двора"]
        for i in 0..<6{
            let kind:MediaKind=page == .collection ? .sticker:.photo
            var card=Medium(filename:"demo-\(i).png",kind:kind,author:"kamensk_09",caption:names[i],favorite:i%3==0)
            let rect=CGRect(x:0,y:0,width:390,height:720)
            let format=UIGraphicsImageRendererFormat();format.scale=1
            let data=UIGraphicsImageRenderer(size:rect.size,format:format).pngData{ctx in
                let g=ctx.cgContext
                let skies=[0x34255e,0x19526d,0x73335b,0x625dbd,0x08605d,0x812d49]
                let first=UIColor(Color(Ink(skies[i]))).cgColor
                let colors=[first,UIColor(Color(Ink(0xff9d93))).cgColor] as CFArray
                if let fade=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors,locations:nil){g.drawLinearGradient(fade,start:.zero,end:CGPoint(x:0,y:533),options:.drawsAfterEndLocation)}
                g.setFillColor(UIColor(Color(Ink(0xffddbe))).cgColor)
                g.fillEllipse(in:CGRect(x:199-i*16,y:208+i*7,width:149,height:149))
                for n in 0..<40{g.fillEllipse(in:CGRect(x:(n*139)%390,y:(n*79)%289,width:n%3+1,height:n%3+1))}
                for k in 0..<2{
                    for j in 0..<10{
                        let x=j*44-24-k*18
                        let y=330+k*98+(j*127+i*89+k*111)%108
                        g.setFillColor(UIColor(Color(Ink(k==0 ? 0x684568:0x312947))).cgColor)
                        g.fill(CGRect(x:x,y:y,width:46,height:410))
                        g.fill(CGRect(x:x+9,y:y-14,width:8,height:15))
                        g.setFillColor(UIColor(Color(Ink(0xffce88))).cgColor)
                        for t in 0..<31 where (t*41+j*33)%8<3 {g.fill(CGRect(x:x+6+(t%3)*12,y:y+8+t/3*15,width:5,height:7))}
                    }
                }
                if kind == .sticker {
                    g.clear(rect)
                    if let atlas=UIImage(named:"astolfo-atlas.png")?.cgImage?.cropping(to:CGRect(x:0,y:i*192,width:192,height:192)){
                        UIImage(cgImage:atlas).draw(in:CGRect(x:0,y:160,width:390,height:390))
                    }
                }
            }
            if (try? SafeFiles.save(data,to:Files.path(card))) != nil {card.bytes=Int64(data.count);media.append(card)}
        }
        #endif
    }
}
