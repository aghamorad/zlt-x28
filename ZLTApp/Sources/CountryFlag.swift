import Foundation

/// Best-effort country flag for a VPN entry, matching the router page's logic:
/// a flag already present in the label wins, then a country name in the label,
/// then a two-letter code in the host name.
enum CountryFlag {
    static let aliases: [String: String] = ["UK": "GB"]

    private static let names: [(String, String)] = rawNames
        .split(separator: "\n")
        .compactMap { line -> (String, String)? in
            let parts = line.split(separator: "|", maxSplits: 1)
            guard parts.count == 2 else { return nil }
            return (String(parts[0]).lowercased(), String(parts[1]))
        }
        .sorted { $0.0.count > $1.0.count }

    private static let isoCodes: Set<String> = {
        var set = Set(names.map { $0.1.uppercased() })
        set.insert("UK")
        return set
    }()

    private static let rawNames = """
    united states of america|US
    united states|US
    usa|US
    america|US
    آمریکا|US
    امریکا|US
    ایالات متحده|US
    united kingdom|GB
    britain|GB
    england|GB
    uk|GB
    انگلستان|GB
    انگلیس|GB
    بریتانیا|GB
    germany|DE
    deutschland|DE
    آلمان|DE
    netherlands|NL
    holland|NL
    هلند|NL
    france|FR
    فرانسه|FR
    finland|FI
    فنلاند|FI
    sweden|SE
    سوئد|SE
    norway|NO
    نروژ|NO
    denmark|DK
    دانمارک|DK
    poland|PL
    لهستان|PL
    austria|AT
    اتریش|AT
    switzerland|CH
    سوئیس|CH
    سوییس|CH
    italy|IT
    ایتالیا|IT
    spain|ES
    اسپانیا|ES
    portugal|PT
    پرتغال|PT
    belgium|BE
    بلژیک|BE
    ireland|IE
    ایرلند|IE
    czech|CZ
    چک|CZ
    romania|RO
    رومانی|RO
    bulgaria|BG
    بلغارستان|BG
    hungary|HU
    مجارستان|HU
    greece|GR
    یونان|GR
    russia|RU
    روسیه|RU
    ukraine|UA
    اوکراین|UA
    turkey|TR
    türkiye|TR
    ترکیه|TR
    united arab emirates|AE
    uae|AE
    dubai|AE
    امارات|AE
    دبی|AE
    saudi arabia|SA
    عربستان|SA
    qatar|QA
    قطر|QA
    kuwait|KW
    کویت|KW
    oman|OM
    عمان|OM
    bahrain|BH
    بحرین|BH
    iraq|IQ
    عراق|IQ
    jordan|JO
    اردن|JO
    lebanon|LB
    لبنان|LB
    syria|SY
    سوریه|SY
    egypt|EG
    مصر|EG
    morocco|MA
    مراکش|MA
    tunisia|TN
    تونس|TN
    algeria|DZ
    الجزایر|DZ
    libya|LY
    لیبی|LY
    nigeria|NG
    نیجریه|NG
    kenya|KE
    کنیا|KE
    south africa|ZA
    آفریقای جنوبی|ZA
    india|IN
    هند|IN
    pakistan|PK
    پاکستان|PK
    bangladesh|BD
    بنگلادش|BD
    sri lanka|LK
    سریلانکا|LK
    nepal|NP
    نپال|NP
    china|CN
    چین|CN
    hong kong|HK
    هنگ کنگ|HK
    taiwan|TW
    تایوان|TW
    japan|JP
    ژاپن|JP
    south korea|KR
    korea|KR
    کره جنوبی|KR
    کره|KR
    singapore|SG
    سنگاپور|SG
    malaysia|MY
    مالزی|MY
    indonesia|ID
    اندونزی|ID
    thailand|TH
    تایلند|TH
    vietnam|VN
    ویتنام|VN
    philippines|PH
    فیلیپین|PH
    australia|AU
    استرالیا|AU
    new zealand|NZ
    نیوزیلند|NZ
    canada|CA
    کانادا|CA
    mexico|MX
    مکزیک|MX
    brazil|BR
    برزیل|BR
    argentina|AR
    آرژانتین|AR
    chile|CL
    شیلی|CL
    colombia|CO
    کلمبیا|CO
    peru|PE
    پرو|PE
    iran|IR
    ایران|IR
    israel|IL
    اسرائیل|IL
    armenia|AM
    ارمنستان|AM
    azerbaijan|AZ
    آذربایجان|AZ
    georgia|GE
    گرجستان|GE
    kazakhstan|KZ
    قزاقستان|KZ
    uzbekistan|UZ
    ازبکستان|UZ
    kyrgyzstan|KG
    قرقیزستان|KG
    tajikistan|TJ
    تاجیکستان|TJ
    turkmenistan|TM
    ترکمنستان|TM
    moldova|MD
    مولداوی|MD
    serbia|RS
    صربستان|RS
    croatia|HR
    کرواسی|HR
    slovakia|SK
    اسلواکی|SK
    slovenia|SI
    اسلوونی|SI
    lithuania|LT
    لیتوانی|LT
    latvia|LV
    لتونی|LV
    estonia|EE
    استونی|EE
    iceland|IS
    ایسلند|IS
    luxembourg|LU
    لوکزامبورگ|LU
    malta|MT
    مالت|MT
    cyprus|CY
    قبرس|CY
    """

    static func normalized(_ code: String) -> String {
        let upper = code.uppercased()
        return aliases[upper] ?? upper
    }

    static func flag(for code: String) -> String {
        let value = normalized(code)
        guard value.unicodeScalars.count == 2 else { return "" }
        let scalars = value.unicodeScalars.compactMap { scalar -> UnicodeScalar? in
            guard scalar.value >= 65, scalar.value <= 90 else { return nil }
            return UnicodeScalar(0x1F1E6 + scalar.value - 65)
        }
        guard scalars.count == 2 else { return "" }
        return String(String.UnicodeScalarView(scalars))
    }

    private static func flagInText(_ text: String) -> (flag: String, code: String)? {
        let scalars = Array(text.unicodeScalars)
        guard scalars.count > 1 else { return nil }
        for i in 0..<(scalars.count - 1) {
            let a = scalars[i].value, b = scalars[i + 1].value
            guard a >= 0x1F1E6, a <= 0x1F1FF, b >= 0x1F1E6, b <= 0x1F1FF else { continue }
            let first = UnicodeScalar(a)!
            let second = UnicodeScalar(b)!
            let code = String(UnicodeScalar(a - 0x1F1E6 + 65)!)
                     + String(UnicodeScalar(b - 0x1F1E6 + 65)!)
            return (String(first) + String(second), code)
        }
        return nil
    }

    static func code(from text: String) -> String {
        if let found = flagInText(text) { return normalized(found.code) }
        let lower = text.lowercased()
        for (name, code) in names where lower.contains(name) { return code }
        let tokens = text.split { !$0.isLetter }
        for token in tokens where token.count == 2 && token == token.uppercased() {
            let upper = String(token)
            if isoCodes.contains(upper) { return normalized(upper) }
        }
        return ""
    }

    static func code(fromHost host: String) -> String {
        let parts = host.lowercased().split(separator: ".")
        guard !parts.isEmpty else { return "" }
        let labels = parts.count > 1 ? Array(parts.dropLast()) : Array(parts)
        let labelText = labels.joined(separator: " ")
        let found = code(from: labelText)
        if !found.isEmpty { return found }
        let tokens = labelText.split { !$0.isLetter && !$0.isNumber }
        for token in tokens {
            let value = String(token)
            let letters = value.prefix { $0.isLetter }
            let rest = value.dropFirst(letters.count)
            guard letters.count == 2, rest.allSatisfy({ $0.isNumber }) else { continue }
            let upper = letters.uppercased()
            if isoCodes.contains(upper) { return normalized(upper) }
        }
        if parts.count > 1, let tld = parts.last.map(String.init), tld != "ir" {
            let upper = tld.uppercased()
            if isoCodes.contains(upper) { return normalized(upper) }
        }
        return ""
    }

    static func info(title: String, host: String) -> (flag: String, name: String) {
        if let found = flagInText(title) {
            let name = Locale(identifier: "en_US").localizedString(forRegionCode: found.code) ?? found.code
            return (found.flag, name)
        }
        let labelCode = code(from: title)
        let finalCode = labelCode.isEmpty ? code(fromHost: host) : labelCode
        guard !finalCode.isEmpty else { return ("", "") }
        let name = Locale(identifier: "en_US").localizedString(forRegionCode: finalCode) ?? finalCode
        return (flag(for: finalCode), name)
    }
}
