import Foundation
import CryptoKit

func checkUpdates() throws {
    func latest(_ tag: String, prerelease: Bool = false) throws -> String? {
        let json = try JSONSerialization.data(withJSONObject:["tag_name":tag,"draft":false,"prerelease":prerelease])
        return try PeekUpdate.newer(json,than:"1.2.0")
    }
    let higher = try latest("v1.10.0"), equal = try latest("v1.2.0"), lower = try latest("v1.1.9")
    let beta = try latest("v1.3.0",prerelease:true)
    precondition(higher == "1.10.0" && equal == nil && lower == nil && beta == nil)
    for invalid in ["1.2","1.2.3.4","1.-1.2","1.02.3","1.2.3/other","1.2.3-beta"] {
        precondition((try? PeekUpdate.components(invalid)) == nil)
    }
    let testKey = P256.Signing.PrivateKey()
    let key = testKey.publicKey.derRepresentation.base64EncodedString()
    let bytes = Data("demo".utf8)
    let hash = SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()
    let body = try JSONSerialization.data(withJSONObject:["product":"Peek-1","version":"1.10.0","mac":hash,"windows":hash,"notes":"演示"])
    let signature = try testKey.signature(for: body).derRepresentation.base64EncodedString()
    func box(_ payload: Data) throws -> Data {
        try JSONSerialization.data(withJSONObject:["payload":payload.base64EncodedString(),"signature":signature])
    }
    let demo = try box(body)
    let item = try PeekUpdate.verified(demo,key:key,current:"1.2.0",expected:"1.10.0")
    try item.verifyImage(bytes)
    precondition((try? item.verifyImage(bytes + Data([1]))) == nil)
    precondition((try? PeekUpdate.verified(box(body + Data([32])),key:key,current:"1.2.0")) == nil)
    precondition((try? PeekUpdate.verified(demo,key:key,current:"1.10.0")) == nil)
    precondition((try? PeekUpdate.verified(demo,key:key,current:"1.2.0",expected:"2.0.0")) == nil)
    print("通过正式版筛选、版本排序、更新签名、版本绑定、损坏包及降级拒绝检查")
}

#if UPDATE_PACKAGE_CHECK
@main struct CheckPackage {
    static func main() async throws {
        try checkUpdates()
        let fm = FileManager.default
        let version = try String(contentsOfFile:"ReleaseTools/version.txt",encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines)
        let key = try String(contentsOfFile:"ReleaseTools/UpdatePublicKey.txt",encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines)
        let folder = URL(fileURLWithPath:"发布/" + version)
        let signed = try Data(contentsOf:folder.appendingPathComponent("Peek-Update.json"))
        let update = try PeekUpdate.verified(signed,key:key,current:"1.1.0",expected:version)
        let bytes = try Data(contentsOf:folder.appendingPathComponent("Peek-\(version)-macOS.dmg"))
        let tmp = URL(fileURLWithPath:".build/upgrade-\(UUID().uuidString)")
        try fm.createDirectory(at:tmp,withIntermediateDirectories:false)
        defer { if !fm.fileExists(atPath:tmp.appendingPathComponent("mount").path) {try? fm.removeItem(at:tmp)} }
        let staged = try update.stage(bytes,in:tmp,key:key)
        let target = tmp.appendingPathComponent("旧版.app")
        try fm.createDirectory(at:target,withIntermediateDirectories:false)
        let marker = target.appendingPathComponent("old")
        try Data("old".utf8).write(to:marker)
        try PeekUpdate.swap(target,staged)
        precondition(fm.isExecutableFile(atPath:target.appendingPathComponent("Contents/MacOS/Yiyan").path))
        try PeekUpdate.swap(target,staged)
        let previous = try Data(contentsOf:marker)
        precondition(previous == Data("old".utf8))
        print("通过 DMG 成品签名验证、只读挂载、同卷应用交换和回退检查")
        if CommandLine.arguments.contains("--online") {
            let latest = try await PeekUpdate.fetch(PeekUpdate.latest,limit:262144)
            let published = try PeekUpdate.newer(latest,than:"0.0.0")
            print("GitHub 正式版",published ?? "未找到")
        }
    }
}
#endif
