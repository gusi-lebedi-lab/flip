import Foundation
import CryptoKit

// Verify without access to the private signing key.
let plist = try Data(contentsOf:URL(fileURLWithPath:"Info.plist"))
let info = try PropertyListSerialization.propertyList(from:plist,format:nil) as! [String:Any]
let key = try Curve25519.Signing.PublicKey(rawRepresentation:Data(base64Encoded:info["SUPublicEDKey"] as! String)!)
let feed = try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))
let archive = try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[2]))
let marker = Data("<!-- sparkle-signatures:".utf8)
guard let offset = feed.range(of:marker)?.lowerBound else {fatalError("Missing signature")}
let trailer = String(decoding:feed[offset...],as:UTF8.self).components(separatedBy:"\n")
guard trailer.contains("length: " + String(offset)),
      let line = trailer.first(where:{$0.hasPrefix("edSignature: ")}),
      let signature = Data(base64Encoded:String(line.dropFirst(13))),
      key.isValidSignature(signature,for:feed.prefix(offset)) else {fatalError("Invalid feed")}
let xml = try XMLDocument(data:feed.prefix(offset))
func field(_ xpath:String) throws -> String {
    let nodes = try xml.nodes(forXPath:xpath)
    guard nodes.count == 1, let value = nodes[0].stringValue else {fatalError("Missing or repeated field")}
    return value
}
guard try field("//channel/*[local-name()='bundleIdentifier']") == info["CFBundleIdentifier"] as? String,
      try field("//item/*[local-name()='version']") == info["CFBundleVersion"] as? String,
      try field("//enclosure/@length") == String(archive.count),
      let sig = Data(base64Encoded:try field("//enclosure/@*[local-name()='edSignature']")),
      key.isValidSignature(sig,for:archive) else {fatalError("Invalid archive")}
print("Feed and archive verified")
