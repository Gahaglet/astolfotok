"""Pack a self-contained, unsigned application. No post-install scripts."""
from pathlib import Path
import sys,tarfile,io
root=Path(sys.argv[1])
assert root.name=="Astolfotok.app"
epoch=1704067200
def tgz(directory,content):
    buf=io.BytesIO()
    with tarfile.open(fileobj=buf,mode='w:gz',format=tarfile.GNU_FORMAT,compresslevel=5) as tf:
        if content:
            info=tarfile.TarInfo('./control')
            info.mode=0o644;info.size=len(content);info.mtime=epoch
            tf.addfile(info,io.BytesIO(content))
        else:
            for path in sorted(root.rglob('*')):
                key='./'+directory+'/'+str(path.relative_to(root))
                meta=tf.gettarinfo(str(path),arcname=key)
                meta.uid=meta.gid=0;meta.uname=meta.gname='root';meta.mtime=epoch
                if path.name in ('Astolfotok','AstolfotokKit') or path.suffix=='.dylib' or path.is_dir():meta.mode=0o755
                else:meta.mode=0o644
                if path.is_file():
                    with path.open('rb') as f: tf.addfile(meta,f)
                else: tf.addfile(meta)
    return buf.getvalue()
Path('Dist').mkdir(exist_ok=True)
for suffix,prefix,arch in [('', 'Applications','iphoneos-arm'),('-rootless','var/jb/Applications','iphoneos-arm64')]:
    control=('Package: ru.astolfotok.app\nVersion: 1.0.0\nArchitecture: '+arch+
             '\nMaintainer: Astolfotok\nName: Astolfotok\nSection: Applications\nDescription: Local iOS media companion. Unsigned development payload.\n').encode()
    file=Path('Dist/AstolfotokApp'+suffix+'.deb')
    with file.open('wb') as out:
        out.write(b'!<arch>\n')
        for label,data in [('debian-binary',b'2.0\n'),('control.tar.gz',tgz('',control)),('data.tar.gz',tgz(prefix+'/'+root.name,None))]:
            header=f'{label:<16}{epoch:<12}{0:<6}{0:<6}{"100644":<8}{len(data):<10}'+chr(96)+'\n'
            assert len(header)==60
            out.write(header.encode());out.write(data)
            if len(data)%2:out.write(b'\n')
    assert file.stat().st_size>10000
    print('Packed',file)
