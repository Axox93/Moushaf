import Foundation
import CryptoKit

enum VoiceAssets {
    struct Asset:Sendable { let path:String;let bytes:Int;let sha256:String }
    static let files:[Asset]=[
        .init(path:"tilawa-v6-lite-int8@2/model.onnx",bytes:25730001,sha256:"fa3afec750979740f4477cee9837f9fbe07290eea239e11743baddb06f19d8a0"),
        .init(path:"tilawa-v6-verifier-int8@2/verifier.onnx",bytes:13692713,sha256:"292b3eb01361e3d6c43b4ab07f68770026708e74abd0f9b0a91fc95057299a2a"),
        .init(path:"reference/ref-v6-45.json",bytes:2274422,sha256:"09d628ac59dde4dd5f2c6cb159a3019f1ac95761c012d2eea347991aadc8ee08")
    ]
    /// Validate every reuse, in addition to the SDK’s SHA-256 verification.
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
