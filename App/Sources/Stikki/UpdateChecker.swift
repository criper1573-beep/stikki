import Foundation
import StikkiCore

enum UpdateChecker {
    private static let defaultsKey = "stikki.lastUpdateCheck"

    static func checkIfDue(localVersion: String, completion: @escaping (URL?) -> Void) {
        let now = Date().timeIntervalSince1970
        let last = UserDefaults.standard.double(forKey: defaultsKey)
        if last > 0, now - last < 86_400 {
            completion(nil)
            return
        }
        UserDefaults.standard.set(now, forKey: defaultsKey)
        guard let url = URL(string: "https://api.github.com/repos/\(Product.repository)/releases/latest") else {
            completion(nil)
            return
        }
        var request = URLRequest(url: url)
        request.setValue("Stikki/\(localVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  VersionNumber.isNewer(tag, than: localVersion),
                  let page = json["html_url"] as? String,
                  let release = URL(string: page)
            else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            DispatchQueue.main.async { completion(release) }
        }.resume()
    }
}

enum LicenseFile {
    static func url() -> URL {
        AppResources.supportDirectory().appendingPathComponent("license.txt")
    }

    static func load() -> License? {
        guard let text = try? String(contentsOf: url(), encoding: .utf8) else { return nil }
        return LicenseVerifier.verify(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func save(_ token: String) -> License? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let license = LicenseVerifier.verify(trimmed) else { return nil }
        try? trimmed.write(to: url(), atomically: true, encoding: .utf8)
        return license
    }
}
