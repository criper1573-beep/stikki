import Foundation

public enum UpdateCheck {
    public enum Result: Equatable {
        /// Transport or HTTP failure. The daily stamp must stay unchanged.
        case retry
        case current
        case newer(URL)
    }

    public static func interpret(data: Data?, statusCode: Int, localVersion: String) -> Result {
        guard let data, (200..<300).contains(statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String
        else { return .retry }
        guard VersionNumber.isNewer(tag, than: localVersion),
              let page = json["html_url"] as? String,
              let release = URL(string: page)
        else { return .current }
        return .newer(release)
    }
}
