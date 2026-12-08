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
        guard let url = URL(string: "https://api.github.com/repos/\(Product.repository)/releases/latest") else {
            completion(nil)
            return
        }
        var request = URLRequest(url: url)
        request.setValue("Stikki/\(localVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        URLSession.shared.dataTask(with: request) { data, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let result = UpdateCheck.interpret(
                data: error == nil ? data : nil,
                statusCode: error == nil ? status : 0,
                localVersion: localVersion
            )
            DispatchQueue.main.async {
                switch result {
                case .retry:
                    completion(nil)
                case .current:
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: defaultsKey)
                    completion(nil)
                case .newer(let page):
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: defaultsKey)
                    completion(page)
                }
            }
        }.resume()
    }
}

enum LicenseEntry {
    case accepted
    case rejected
    case notWritten
}

enum LicenseWrite {
    case accepted(License)
    case rejected
    case notWritten
}

enum LicenseFile {
    static func url() -> URL {
        AppResources.supportDirectory().appendingPathComponent("license.txt")
    }

    static func load() -> License? {
        guard let text = try? String(contentsOf: url(), encoding: .utf8) else { return nil }
        return LicenseVerifier.verify(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func save(_ token: String) -> LicenseWrite {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let license = LicenseVerifier.verify(trimmed) else { return .rejected }
        do {
            try trimmed.write(to: url(), atomically: true, encoding: .utf8)
            return .accepted(license)
        } catch {
            NSLog("Stikki: не удалось записать лицензию: %@", error.localizedDescription)
            return .notWritten
        }
    }
}
