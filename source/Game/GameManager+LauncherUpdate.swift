import Foundation

extension GameManager {
    static let launcherRepo = "JloorDev/yanmac-launcher"

    static func isVersion(_ remote: String, newerThan local: String) -> Bool {
        func parts(_ v: String) -> [Int] {
            v.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                .split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
        }
        let (r, l) = (parts(remote), parts(local))
        for i in 0..<max(r.count, l.count) {
            let (a, b) = (i < r.count ? r[i] : 0, i < l.count ? l[i] : 0)
            if a != b { return a > b }
        }
        return false
    }

    // Falla en silencio a propósito: es un aviso opcional. - JloorDev
    func checkForLauncherUpdate() {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.launcherRepo)/releases/latest") else { return }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  let page = (json["html_url"] as? String).flatMap(URL.init(string:)),
                  let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
                  Self.isVersion(tag, newerThan: current) else { return }
            DispatchQueue.main.async {
                self?.launcherUpdate = (tag, page)
            }
        }.resume()
    }
}
