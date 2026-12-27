"""Build the miniature atlas from the supplied RGBA WebP. No network or external assets."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageChops
from math import sin,cos,pi,exp
import hashlib, json, struct,wave
root=Path(__file__).resolve().parents[1]
out=root/'Resources'
original=out/'astolfo.webp'
sha='9e3560a4c1568f097dbaf67495898b7910a90080b7d890518d31bf2e55e41035'
assert hashlib.sha256(original.read_bytes()).hexdigest()==sha
art=Image.open(original).convert('RGBA')
assert art.size==(640,640) and art.getpixel((0,0))[3]==0
S=192
moves={'run':8,'wave':4,'jump':4,'sit':4,'sleep':4,'heart':4,'dance':6}
atlas=Image.new('RGBA',(8*S,7*S))
info={'original':original.name,'sha256':sha,'tile':S,'actions':{}}
# The two shoes, leg segments and braid are separate rotating pieces.
core=art.copy()
def segment(points):
    mask=Image.new('L',core.size)
    ImageDraw.Draw(mask).polygon(points,255)
    part=art.copy()
    part.putalpha(ImageChops.multiply(part.getchannel('A'),mask))
    core.putalpha(ImageChops.subtract(core.getchannel('A'),mask))
    return part
legA=segment([(219,498),(256,504),(270,513),(290,508),(305,513),(324,517),(320,652),(215,644)])
legB=segment([(326,517),(347,508),(366,516),(388,504),(427,583),(409,632),(320,640)])
braid=segment([(415,391),(456,360),(506,328),(611,337),(619,618),(476,610),(448,427)])
def turn(im,center,angle):
    return im.rotate(angle,center=center,resample=Image.Resampling.BICUBIC)
def sparkle(d,x,y,r,col):
    d.polygon([(x,y-r),(x+.27*r,y-.25*r),(x+r,y),(x+.27*r,y+.26*r),(x,y+r),(x-.27*r,y+.25*r),(x-r,y),(x-.27*r,y-.25*r)],col)
def love(d,x,y,r):
    col=(248,62,136,255)
    for s in [-1,1]:
        a=x+s*r*.47
        d.ellipse((a-r*.57,y-r*.60,a+r*.57,y+r*.54),col)
    d.polygon([(x-r,y+.2*r),(x+r,y+.2*r),(x,y+1.35*r)],col)
for row,(action,num) in enumerate(moves.items()):
    frames=[]
    for f in range(num):
        t=f*2*pi/num
        left=right=tilt=up=0
        tail=sin(t-.7)*7
        if action=='run':
            left=22*sin(t)-10;right=-22*sin(t)+12
            tilt=3.0+1.8*cos(2*t);up=11*abs(cos(t));tail=-6+6*cos(t)
        elif action=='wave':
            tilt=5*sin(t);left=-10;right=8
        elif action=='jump':
            left=17*sin(t);right=-15*sin(t);up=26*(1-cos(t));tilt=5*cos(t)
        elif action in ['sit','sleep']:
            left=-54+2*sin(t);right=48+2*sin(t);up=-31
            tilt=14+2*cos(t) if action=='sleep' else 3*sin(t)
        elif action=='heart':
            up=8*(1-cos(t));tilt=6*cos(t);right=11
        else:
            tilt=12*sin(t);left=-18*max(0,sin(t));right=15*min(0,sin(t));up=12*abs(sin(t))
        pose=Image.new('RGBA',art.size)
        for part in [turn(braid,(442,385),tail),turn(legA,(291,506),left),turn(legB,(356,505),right),core]:
            pose.alpha_composite(part)
        tile=Image.new('RGBA',(720,720))
        tile.alpha_composite(pose,(40,66-round(up)))
        tile=turn(tile,(360,398),tilt)
        d=ImageDraw.Draw(tile)
        if action=='heart':
            love(d,602,115-18*sin(t),53)
            love(d,96,260+26*sin(t),38)
        elif action=='wave':
            for j in range(3): d.arc((505,210-j*18,641+j*22,336+j*12),264,342,fill='#9B498B',width=12)
        elif action=='sleep':
            for j in range(2):
                x,y=515+j*62,148-j*55+14*sin(t);d.line([(x,y),(x+50,y),(x,y+52),(x+50,y+52)],'#7652AE',width=13,joint='curve')
        elif action in ['dance','jump']:
            sparkle(d,86,392+62*sin(t),35,'#E88425');sparkle(d,595,172-31*cos(t),49,'#F68FB7')
        frame=tile.resize((S,S),Image.Resampling.LANCZOS)
        assert frame.getbbox() and frame.getpixel((0,0))[3]==0
        atlas.alpha_composite(frame,(f*S,row*S))
        frames.append([f*S,row*S,S,S])
    info['actions'][action]=frames
atlas.save(out/'astolfo-atlas.png',optimize=True)
(out/'astolfo-atlas.json').write_text(json.dumps(info,indent=2),encoding='utf8')
# The App Store icon is opaque. The transparent original is kept separately.
icon=Image.new('RGBA',(1024,1024),'#FFE0EC')
d=ImageDraw.Draw(icon)
d.ellipse((58,58,966,966),'#FFB8D3')
sparkle(d,844,167,84,'#FFF6DB');sparkle(d,115,713,70,'#FFF6DB')
icon.alpha_composite(art.resize((1040,1040),Image.Resampling.LANCZOS),(-8,-8))
icons=root/'PreviewApp'/'Assets.xcassets'/'AppIcon.appiconset';icons.mkdir(parents=True,exist_ok=True)
icon.convert('RGB').save(icons/'Astolfotok.png')
(icons/'Contents.json').write_text(json.dumps({'images':[{'size':'1024x1024','idiom':'universal','platform':'ios','filename':'Astolfotok.png'}],'info':{'version':1,'author':'xcode'}}))
(icons.parent/'Contents.json').write_text('{"info":{"version":1,"author":"xcode"}}')
with wave.open(str(out/'pat.wav'),'wb') as w:
    w.setparams((1,2,24000,0,'NONE','not compressed'))
    for i in range(3600):
        s=i/24000
        a=min(1,s*100)*exp(-23*s)*sin(2*pi*(530*s+3400*s*s))
        w.writeframesraw(struct.pack('<h',int(12000*a)))
print('OK',sum(moves.values()),'sprites, original',sha)
