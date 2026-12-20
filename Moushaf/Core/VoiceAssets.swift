import Foundation
import CryptoKit

enum VoiceAssets {
    struct Asset:Sendable { let path:String;let bytes:Int;let sha256:String }
    static let files:[Asset]=[
        .init(path:"tilawa-v3-full-c16-l256-int8@1/model.onnx",bytes:68114094,sha256:"411d8e8b2767953c456bb0fe1daa937b7de8631f8e88e8fbed647c3b09c4f6b0"),
        .init(path:"tilawa-v3-lite-c16-l256-int8@1/model.onnx",bytes:24869045,sha256:"532f6195f75e4801ce4f99797de891debc5dc6bde27d9cfc4d9a8ab87409533a"),
        .init(path:"reference/ref-v3.json",bytes:8517268,sha256:"9e9cdfa8e6cf394306b0980d9a0db33040aa187fbb1ad2c797271eaf555ed077"),
        .init(path:"tilawa-v5-word-microscope-int8@1/model.onnx",bytes:2293351,sha256:"419d9d508b8898e015043e64611961d63cbcee956f963f965b62f63827058013")
    ]
    /// Validate every reuse, supplementing the SDK's size-only cached-file check.
    static func verifyCache(root:URL,discardCorrupt:Bool)throws->[String] {
        var verified:[String]=[]
        for asset in files {
            let file=root.appendingPathComponent(asset.path)
            guard FileManager.default.fileExists(atPath:file.path) else { continue }
            let data=try Data(contentsOf:file,options:.mappedIfSafe)
            let digest=SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
            guard data.count==asset.bytes,digest==asset.sha256 else {
                if discardCorrupt { try FileManager.default.removeItem(at:file);continue }
                throw CorpusError.database("La ressource vocale \(asset.path) n’a pas passé son contrôle d’intégrité.")
            }
            verified.append(asset.path)
        }
        return verified
    }
}
