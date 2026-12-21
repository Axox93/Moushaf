import XCTest
import SwiftData
import AVFoundation
@testable import Moushaf

@MainActor final class PersonalRecordingTests:XCTestCase {
    func testWriterProducesPlayableLocalAudioAndBackupRestoreIsIdempotent()throws {
        let format=try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate:44100,channels:1))
        let buffer=try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:22050));buffer.frameLength=22050
        let samples=try XCTUnwrap(buffer.floatChannelData)[0]
        for i in 0..<22050 {samples[i]=Float(sin(Double(i)*2*Double.pi*440/44100)*0.05)}
        let writer=RecitationRecordingWriter();writer.append(buffer)
        let take=try XCTUnwrap(writer.finish()),url=try XCTUnwrap(RecitationFiles.url(take.filename))
        defer {try? FileManager.default.removeItem(at:url)}
        let file=try AVAudioFile(forReading:url);XCTAssertGreaterThan(file.length,0);XCTAssertEqual(take.seconds,0.5,accuracy:0.02)
        let data=try Data(contentsOf:url)
        try FileManager.default.removeItem(at:url)
        let archive=PersonalArchive(annotations:[],bookmarks:[],collections:[],days:[],recordings:[.init(filename:take.filename,data:data)])
        let container=try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV2.self),configurations:[ModelConfiguration(isStoredInMemoryOnly:true)])
        let context=container.mainContext
        defer {withExtendedLifetime(container) {}}
        let encoded=try JSONEncoder().encode(archive)
        try PersonalArchive.restore(encoded,into:context);try PersonalArchive.restore(encoded,into:context)
        XCTAssertEqual(try Data(contentsOf:url),data)
    }
    func testInvalidAudioPathIsRejectedBeforePersonalDataMutation()throws {
        let container=try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV2.self),configurations:[ModelConfiguration(isStoredInMemoryOnly:true)])
        let context=container.mainContext
        defer {withExtendedLifetime(container) {}}
        let marker=Bookmark(page:520);context.insert(marker);try context.save()
        let archive=PersonalArchive(annotations:[],bookmarks:[],collections:[],days:[],recordings:[.init(filename:"../other.m4a",data:Data(repeating:0,count:20))])
        XCTAssertThrowsError(try PersonalArchive.restore(JSONEncoder().encode(archive),into:context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Bookmark>()),1)
    }
}
