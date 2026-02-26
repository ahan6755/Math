import Foundation
import UIKit

struct LottieAnimationPayload {
    let name: String
    let width: Int
    let height: Int
    let frames: Int
    let raw: [String: Any]
}

final class LottieAnimationCache {
    static let shared = LottieAnimationCache()

    private let cache = NSCache<NSString, NSDictionary>()
    private let queue = DispatchQueue(label: "com.mathapp.lottie.cache", qos: .utility)

    private init() {
        cache.countLimit = 12
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMemoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func handleMemoryWarning() {
        clear()
    }

    func clear() {
        cache.removeAllObjects()
        AppLogger.assets.info("lottie cache cleared due to memory pressure")
    }

    func loadAnimation(named name: String, completion: @escaping (LottieAnimationPayload?) -> Void) {
        if let cached = cache.object(forKey: name as NSString) as? [String: Any],
           let payload = parsePayload(name: name, raw: cached) {
            completion(payload)
            return
        }

        queue.async {
            guard let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Lottie"),
                  let data = try? Data(contentsOf: url),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let dictionary = object as NSDictionary?,
                  let payload = self.parsePayload(name: name, raw: object) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }

            self.cache.setObject(dictionary, forKey: name as NSString)
            DispatchQueue.main.async { completion(payload) }
        }
    }

    private func parsePayload(name: String, raw: [String: Any]) -> LottieAnimationPayload? {
        guard let width = raw["w"] as? Int,
              let height = raw["h"] as? Int,
              let ip = raw["ip"] as? Int,
              let op = raw["op"] as? Int else {
            return nil
        }

        return LottieAnimationPayload(
            name: name,
            width: width,
            height: height,
            frames: max(0, op - ip),
            raw: raw
        )
    }
}
