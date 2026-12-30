import AVFoundation
import Foundation

enum GardenAudio {
    static let times:[String:[[Int]]] = {
        guard let url=Bundle.main.url(forResource:"GardenTimes",withExtension:"json",subdirectory:"Library"),
              let data=try? Data(contentsOf:url) else{return [:]}
        return (try? JSONDecoder().decode([String:[[Int]]].self,from:data)) ?? [:]
    }()
    static func fetch(_ chapter:Int,_ verse:Int)async throws->URL {
        let name=String(format:"%03d%03d",chapter,verse)
        if let file=Bundle.main.url(forResource:"Garden"+name,withExtension:"m4a",subdirectory:"Library"){return file}
        let folder=URL.applicationSupportDirectory.appendingPathComponent("GardenAudio",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let dest=folder.appendingPathComponent(name+".m4a")
        if FileManager.default.fileExists(atPath:dest.path){return dest}
        let address="https://huggingface.co/datasets/zaibihassan/Quranic-Recitation-Data/resolve/main/Muhammad%20Siddiq%20Al%20Minshawi%20%28Kids%29/Verses/\(name.prefix(3))/\(name).opus"
        guard let url=URL(string:address) else{throw URLError(.badURL)}
        let (data,response)=try await URLSession.shared.data(from:url)
        guard (response as? HTTPURLResponse)?.statusCode==200 else{throw URLError(.badServerResponse)}
        try Task.checkCancellation()
        let temp=folder.appendingPathComponent(UUID().uuidString+".m4a")
        defer{try? FileManager.default.removeItem(at:temp)}
        try decode(data,to:temp)
        try Task.checkCancellation()
        if !FileManager.default.fileExists(atPath:dest.path){try FileManager.default.moveItem(at:temp,to:dest)}
        return dest
    }
    // Read Ogg lacing, including packets split across pages, before handing mono Opus to Core Audio.
    static func packets(_ data:Data)throws->[Data] {
        let error=CocoaError(.fileReadCorruptFile)
        guard data.count<32_000_000 else{throw error}
        var packets=[Data](),part=Data(),i=0
        while i<data.count {
            guard i+27<=data.count,data[i..<i+4].elementsEqual("OggS".utf8) else{throw error}
            let start=i+27,end=start+Int(data[i+26])
            guard end<=data.count else{throw error}
            i=end
            for n in data[start..<end] {
                guard i+Int(n)<=data.count,part.count<65536 else{throw error}
                part.append(data[i..<(i+Int(n))]);i+=Int(n)
                if n<255 {packets.append(part);part=Data()}
            }
        }
        guard part.isEmpty,packets.count>2,packets[0].starts(with:"OpusHead".utf8),packets[0].count>=19,packets[0][9]==1,packets[1].starts(with:"OpusTags".utf8) else{throw error}
        return packets
    }
    static func decode(_ data:Data,to url:URL)throws {
        let packets=try packets(data)
        let failure=CocoaError(.fileReadCorruptFile)
        var desc=AudioStreamBasicDescription(mSampleRate:48000,mFormatID:kAudioFormatOpus,mFormatFlags:0,mBytesPerPacket:0,mFramesPerPacket:960,mBytesPerFrame:0,mChannelsPerFrame:1,mBitsPerChannel:0,mReserved:0)
        guard let src=AVAudioFormat(streamDescription:&desc),let pcm=AVAudioFormat(standardFormatWithSampleRate:48000,channels:1),let converter=AVAudioConverter(from:src,to:pcm),
              let output=AVAudioPCMBuffer(pcmFormat:pcm,frameCapacity:9600) else{throw failure}
        let file=try AVAudioFile(forWriting:url,settings:[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:48000,AVNumberOfChannelsKey:1,AVEncoderBitRateKey:80000])
        var i=2
        let input=AVAudioCompressedBuffer(format:src,packetCapacity:1,maximumPacketSize:65536)
        var empty=0
        while true {
            try Task.checkCancellation()
            var error:NSError?
            let status=converter.convert(to:output,error:&error){_,out in
                guard i<packets.count else{out.pointee = .endOfStream;return nil}
                let bytes=packets[i];i+=1
                bytes.copyBytes(to:input.data.assumingMemoryBound(to:UInt8.self),count:bytes.count)
                input.packetCount=1;input.byteLength=UInt32(bytes.count)
                input.packetDescriptions?.pointee=AudioStreamPacketDescription(mStartOffset:0,mVariableFramesInPacket:960,mDataByteSize:UInt32(bytes.count))
                out.pointee = .haveData;return input
            }
            if let error {throw error}
            if status == .error {throw failure}
            if output.frameLength>0 {try file.write(from:output);empty=0}else{empty+=1}
            if status == .endOfStream {break}
            if empty>2 {throw failure}
        }
        guard file.length>0 else{throw failure}
    }
}
