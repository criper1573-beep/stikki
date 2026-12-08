import Foundation

public enum LicenseTier: String, Codable, Equatable {
    case pro
    case extended
}

public struct License: Equatable {
    public var email: String
    public var tier: LicenseTier
    public var issued: String

    public init(email: String, tier: LicenseTier, issued: String) {
        self.email = email
        self.tier = tier
        self.issued = issued
    }

    public var unlocksPro: Bool { true }
}

public enum LicenseVerifier {
    /// Raw Ed25519 public key. The matching seed lives outside the repository.
    public static let publicKeyBase64 = "DrrLCOTlE4i793lOxS4HtBT47v1CNk01UpQYJhbE6YE="

    public static func verify(_ token: String, publicKeyBase64: String = LicenseVerifier.publicKeyBase64) -> License? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "STIKKI1" else { return nil }
        guard let payload = base64URLDecode(String(parts[1])),
              let signature = base64URLDecode(String(parts[2])),
              let key = base64Decode(publicKeyBase64),
              signature.count == 64, key.count == 32
        else { return nil }
        guard Ed25519.verify(message: payload, signature: signature, publicKey: key) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: Data(payload)) as? [String: Any],
              let email = json["email"] as? String,
              email.contains("@"),
              let tierRaw = json["tier"] as? String,
              let tier = LicenseTier(rawValue: tierRaw),
              let issued = json["issued"] as? String,
              issued.count == 10
        else { return nil }
        return License(email: email, tier: tier, issued: issued)
    }

    static func base64URLDecode(_ text: String) -> [UInt8]? {
        var padded = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while padded.count % 4 != 0 { padded.append("=") }
        guard let data = Data(base64Encoded: padded) else { return nil }
        return [UInt8](data)
    }

    private static func base64Decode(_ text: String) -> [UInt8]? {
        guard let data = Data(base64Encoded: text) else { return nil }
        return [UInt8](data)
    }
}
