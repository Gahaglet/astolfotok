import Foundation

struct Ink: Equatable, Hashable {
    let r,g,b: Double
    init(_ r: Double,_ g: Double,_ b: Double) { self.r=r; self.g=g; self.b=b }
    init(_ v: Int) { self.init(Double(v>>16 & 255)/255,Double(v>>8 & 255)/255,Double(v & 255)/255) }
    init(hex: String) {
        var h=hex.trimmingCharacters(in:.whitespacesAndNewlines)
        if h.first=="#" { h.removeFirst() }
        self.init(h.count==6 && h.allSatisfy(\.isHexDigit) ? Int(h,radix:16) ?? 0xF48FB1 : 0xF48FB1)
    }
    var hex: String { String(format:"#%02X%02X%02X",Int((255*r).rounded()),Int((255*g).rounded()),Int((255*b).rounded())) }
    var argb: UInt32 { 0xff000000 | (UInt32(hex.dropFirst(),radix:16) ?? 0) }
    static func lin(_ v: Double)->Double { v<=0.04045 ? v/12.92 : pow((v+0.055)/1.055,2.4) }
    var luminance: Double { 0.2126*Self.lin(r)+0.7152*Self.lin(g)+0.0722*Self.lin(b) }
    func ratio(_ other: Ink)->Double { (max(luminance,other.luminance)+0.05)/(min(luminance,other.luminance)+0.05) }
    var readable:Ink { ratio(Ink(0)) >= ratio(Ink(0xffffff)) ? Ink(0):Ink(0xffffff) }
    var polar: (hue: Double,chroma: Double) {
        let x=Self.lin(r),y=Self.lin(g),z=Self.lin(b)
        let l=cbrt(0.4122214708*x+0.5363325363*y+0.0514459929*z)
        let m=cbrt(0.2119034982*x+0.6806995451*y+0.1073969566*z)
        let s=cbrt(0.0883024619*x+0.2817188376*y+0.6299787005*z)
        let a=1.9779984951*l-2.428592205*m+0.4505937099*s
        let b=0.0259040371*l+0.7827717662*m-0.808675766*s
        return (atan2(b,a),hypot(a,b))
    }
    // Clip chroma, never lightness, when a colour leaves the sRGB gamut.
    static func oklch(_ t: Int,_ hue: Double,_ chroma: Double)->Ink {
        if t<=0 { return Ink(0) }
        if t>=100 { return Ink(0xffffff) }
        let light=Double(t)/100
        var lo=0.0,hi=chroma
        var rgb=Ink(light*light*light,light*light*light,light*light*light)
        func cube(_ v: Double)->Double { v*v*v }
        for i in 0..<13 {
            let c=i==0 ? hi : (lo+hi)/2
            let a=cos(hue)*c,b=sin(hue)*c
            let l=cube(light+0.3963377774*a+0.2158037573*b)
            let m=cube(light-0.1055613458*a-0.0638541728*b)
            let s=cube(light-0.0894841775*a-1.291485548*b)
            let p=Ink(4.0767416621*l-3.3077115913*m+0.2309699292*s,
                      -1.2684380046*l+2.6097574011*m-0.3413193965*s,
                      -0.0041960863*l-0.7034186147*m+1.707614701*s)
            if min(p.r,p.g,p.b)>=0 && max(p.r,p.g,p.b)<=1 {
                lo=c; rgb=p
                if i==0 {break}
            } else { hi=c }
        }
        func gamma(_ v: Double)->Double { v<=0.0031308 ? 12.92*v : 1.055*pow(v,1/2.4)-0.055 }
        return Ink(gamma(rgb.r),gamma(rgb.g),gamma(rgb.b))
    }
}

enum Swatch: Int, CaseIterable { case primary, secondary, tertiary, neutral, neutralVariant, error }
enum ToneRole: String,CaseIterable {
    case primary,onPrimary,primaryContainer,onPrimaryContainer
    case secondary,onSecondary,secondaryContainer,onSecondaryContainer
    case tertiary,onTertiary,tertiaryContainer,onTertiaryContainer
    case error,onError,errorContainer,onErrorContainer
    case background,onBackground,surface,onSurface,surfaceVariant,onSurfaceVariant
    case surfaceDim,surfaceBright,surfaceContainerLowest,surfaceContainerLow,surfaceContainer
    case surfaceContainerHigh,surfaceContainerHighest,surfaceTint,outline,outlineVariant
    case inverseSurface,inverseOnSurface,inversePrimary,scrim,shadow
}
struct MonetPalette: Equatable {
    static let presets=["#F48FB1","#FE857A","#B498FB","#3BC99D","#7578FF","#EAB946","#808080"]
    static let textPairs:[(ToneRole,ToneRole)] = [
        (.onPrimary,.primary),(.onSecondary,.secondary),(.onTertiary,.tertiary),(.onError,.error),
        (.onPrimaryContainer,.primaryContainer),(.onSecondaryContainer,.secondaryContainer),
        (.onTertiaryContainer,.tertiaryContainer),(.onErrorContainer,.errorContainer),
        (.onBackground,.background),(.onSurface,.surface),(.onSurfaceVariant,.surfaceVariant),
        (.inverseOnSurface,.inverseSurface),(.primary,.surface),(.onSurface,.surfaceContainerHigh)
    ]
    private let h,c:Double
    private(set) var colors:[ToneRole:Ink]=[:]
    let dark:Bool
    subscript(_ role:ToneRole)->Ink { colors[role] ?? Ink(0) }
    func tone(_ family: Swatch,_ level:Int)->Ink {
        let zero=c<0.003
        let hue=[h,h-0.36,h-1.26,h,h-0.19,0.48][family.rawValue]
        let amount=[max(0.131,min(0.19,c*1.35)),0.068,0.129,0.012,0.029,0.19][family.rawValue]
        return Ink.oklch(level,hue,zero && family != .error ? 0 : amount)
    }
    init(seed:String="#F48FB1",dark:Bool=false,amoled:Bool=false,contrast:Int=0) {
        let polar=Ink(hex:seed).polar;h=polar.hue;c=polar.chroma
        self.dark=dark || amoled
        let d=self.dark,k=max(0,min(2,contrast))
        let families:[[ToneRole]] = [[.primary,.onPrimary,.primaryContainer,.onPrimaryContainer],
                                      [.secondary,.onSecondary,.secondaryContainer,.onSecondaryContainer],
                                      [.tertiary,.onTertiary,.tertiaryContainer,.onTertiaryContainer],
                                      [.error,.onError,.errorContainer,.onErrorContainer]]
        for (i,p) in families.enumerated() {
            let f:[Swatch]=[.primary,.secondary,.tertiary,.error]
            let steps=d ? [82+k*5,19-k*6,34-k*4,94+k*3] : [49-k*6,100,92+k*2,27-k*7]
            for j in p.indices { colors[p[j]]=tone(f[i],steps[j]) }
        }
        let base=amoled ? 0 : d ? 17 : 98
        let scales:[(ToneRole,Int)] = [(.background,base),(.surface,base),(.surfaceDim,d ? 15:89),
             (.surfaceBright,d ? 33:99),(.onBackground,d ? 94+3*k:21-7*k),(.onSurface,d ? 94+3*k:21-7*k),
             (.surfaceContainerLowest,d ? (amoled ? 0:14):100),(.surfaceContainerLow,d ? 21:97),
             (.surfaceContainer,d ? 24:95),(.surfaceContainerHigh,d ? 27:93),
             (.surfaceContainerHighest,d ? 30:91),(.inverseSurface,d ? 92:24),(.inverseOnSurface,d ? 22:97)]
        for (r,t) in scales { colors[r]=tone(.neutral,t) }
        colors[.surfaceVariant]=tone(.neutralVariant,d ? 31:91)
        colors[.onSurfaceVariant]=tone(.neutralVariant,d ? 81+6*k:40-6*k)
        colors[.outline]=tone(.neutralVariant,d ? 65+5*k:55-5*k)
        colors[.outlineVariant]=tone(.neutralVariant,d ? 40+6*k:82-8*k)
        colors[.surfaceTint]=colors[.primary];colors[.inversePrimary]=tone(.primary,d ? 46:84)
        colors[.shadow]=Ink(0);colors[.scrim]=Ink(0)
    }
}
