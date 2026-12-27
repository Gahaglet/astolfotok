import Foundation

// ZIP with stored entries. This keeps original GIF and WebP data intact.
enum StoredZip {
    enum Failure:Error {case tooLarge}
    private static let table:[UInt32]=(0...255).map { n in
        var v=UInt32(n)
        for _ in 0..<8 {v = v & 1 == 1 ? 0xedb88320 ^ (v>>1):v>>1}
        return v
    }
    static func crc(_ input:Data)->UInt32{
        ~input.reduce(UInt32.max){ v,b in (v>>8) ^ table[Int((v ^ UInt32(b)) & 255)] }
    }
    static func make(_ entries:[URL],target:URL)throws{
        guard entries.count<=200 else{throw Failure.tooLarge}
        var out=Data(),records=Data()
        func w(_ val:Int)->Data { Data([UInt8(truncatingIfNeeded:val),UInt8(truncatingIfNeeded:val>>8)]) }
        func l(_ val:Int)->Data { w(val)+w(val>>16) }
        for (i,file) in entries.enumerated(){
            let name=Data(("\(i+1)-"+file.lastPathComponent).utf8)
            let data=try Data(contentsOf:file,options:.mappedIfSafe)
            guard out.count+data.count<100*1024*1024,name.count<65000 else{throw Failure.tooLarge}
            let offset=out.count
            var shared=w(20)+w(0x800)+w(0)+w(0)+w(33)
            shared+=l(Int(crc(data)));shared+=l(data.count)+l(data.count)+w(name.count)+w(0)
            out+=l(0x04034b50)+shared+name;out+=data
            records+=l(0x02014b50)+w(20)+shared
            records+=w(0)+w(0)+w(0)+l(0)+l(offset)+name
        }
        let count=entries.count
        let start=out.count;out+=records
        out+=l(0x06054b50)+w(0)+w(0)+w(count)+w(count)
        out+=l(records.count)+l(start)+w(0)
        try SafeFiles.save(out,to:target)
    }
}
