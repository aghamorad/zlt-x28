import Foundation

// Regression tests for share-link parsing. The exact link below was rejected by
// the app on 2026-12-14: it is Shadowrocket's VLESS format, where the whole
// authority is base64(auto:uuid@host:port) and Reality is signalled by pbk.

let shadowrocket = "vless://YXV0bzoxMTExMTExMS0yMjIyLTQzMzMtODQ0NC01NTU1NTU1NTU1NTVAbm9kZS11czEuZXhhbXBsZS5jb206NDQz?remarks=%F0%9F%87%BA%F0%9F%87%B8%20%D8%A2%D9%85%D8%B1%DB%8C%DA%A9%D8%A7&tls=1&peer=example.com&udp=1&xtls=2&pbk=AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8&sid=0123456789abcdef&fingerprint=firefox"

var failures = 0
var passes = 0

func check(_ condition: Bool, _ message: String) {
    if condition {
        passes += 1
    } else {
        failures += 1
        print("FAIL: \(message)")
    }
}

func dictionary(_ value: Any?) -> [String: Any] {
    value as? [String: Any] ?? [:]
}

if let link = SingBox.parse(shadowrocket) {
    check(link.kind == "VLESS", "kind is VLESS")
    check(link.server == "node-us1.example.com:443", "server is decoded from base64")
    check(link.outbound["uuid"] as? String == "11111111-2222-4333-8444-555555555555",
          "uuid is lowercase and has no auto: prefix")
    check(link.outbound["flow"] as? String == "xtls-rprx-vision",
          "Shadowrocket xtls=2 becomes Vision flow")
    let tls = dictionary(link.outbound["tls"])
    check(tls["enabled"] as? Bool == true, "TLS is enabled")
    check(tls["server_name"] as? String == "example.com", "peer becomes SNI")
    let utls = dictionary(tls["utls"])
    check(utls["fingerprint"] as? String == "firefox", "fingerprint= is honoured")
    let reality = dictionary(tls["reality"])
    check(reality["enabled"] as? Bool == true, "pbk selects Reality")
    check(reality["public_key"] as? String == "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8",
          "Reality public key is kept")
    check(reality["short_id"] as? String == "0123456789abcdef", "Reality short_id is kept")
    check(link.title.contains("آمریکا"), "remarks is used as the visible name")
    check(link.raw == shadowrocket, "raw link is preserved")
    check(SingBox.tunConfig(outbound: link.outbound) != nil, "tun config can be built")
    check(SingBox.testConfig(outbound: link.outbound) != nil, "test config can be built")
} else {
    failures += 1
    print("FAIL: Shadowrocket VLESS link did not parse")
}

let standard = "vless://11111111-2222-4333-8444-555555555555@example.com:443?security=tls&sni=example.com&fp=chrome&type=ws&path=%2Fws#Standard"
if let link = SingBox.parse(standard) {
    check(link.server == "example.com:443", "standard VLESS still parses")
    let tls = dictionary(link.outbound["tls"])
    check(tls["server_name"] as? String == "example.com", "standard SNI still parses")
    let transport = dictionary(link.outbound["transport"])
    check(transport["type"] as? String == "ws", "standard ws transport still parses")
} else {
    failures += 1
    print("FAIL: standard VLESS link regressed")
}

let encoded = Data(shadowrocket.utf8).base64EncodedString()
let plainList = "\(shadowrocket)\n\(standard)\n"
let fromBase64 = SingBox.subscriptionCandidates(from: encoded)
let fromPlain = SingBox.subscriptionCandidates(from: plainList)
check(fromBase64.count == 1 && fromBase64.first == shadowrocket,
      "base64 subscription decodes to its link")
check(fromPlain.count == 2 && fromPlain.contains(shadowrocket),
      "plain subscription keeps every link")

let empty = SingBox.subscriptionCandidates(from: "not a subscription")
check(empty.isEmpty, "junk subscription yields no links")

let usInfo = CountryFlag.info(title: shadowrocket, host: "node-us1.example.com")
check(usInfo.flag == "🇺🇸", "country flag from label/server is US")
let deInfo = CountryFlag.info(title: "Node 1", host: "node.de.example.com")
check(deInfo.flag == "🇩🇪", "country flag from hostname token is DE")
let faInfo = CountryFlag.info(title: "آلمان", host: "example.com")
check(faInfo.flag == "🇩🇪", "Persian country name gives DE flag")
let unknownFlag = CountryFlag.info(title: "AmneziaVPN", host: "45.155.125.63:443")
check(unknownFlag.flag.isEmpty, "unknown country gets the neutral badge")

print("Swift parser tests: \(passes) passed, \(failures) failed")
if failures > 0 { exit(1) }
