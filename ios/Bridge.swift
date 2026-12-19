import FirebaseCore
import FirebaseMessaging
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import UserNotifications

@objc(SurfaceFirebaseBridge)
public final class FirebaseBridge: NSObject, MessagingDelegate {
    private static let shared = FirebaseBridge()
    private let store = UserDefaults.standard
    private let key = "dev.surfacephp.fcm"
    private let queue = "dev.surfacephp.fcm.events"
    private var pending: ((Any?, String?) -> Void)?
    private var fetching = false
    private var generation = 0
    private var deleting = false

    private func configure() -> Bool {
        if FirebaseApp.app() == nil {
            guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
                  let options = FirebaseOptions(contentsOfFile: path),
                  options.bundleID == Bundle.main.bundleIdentifier else { return false }
            FirebaseApp.configure(options: options)
        }
        Messaging.messaging().delegate = self
        return true
    }

    private func enqueue(_ item: [String: Any]) {
        guard store.bool(forKey: key) else { return }
        var events = store.array(forKey: queue) ?? []
        events.append(item)
        store.set(Array(events.suffix(32)), forKey: queue)
    }

    public func messaging(_ messaging: Messaging, didReceiveRegistrationToken token: String?) {
        guard token != nil else { return }
        DispatchQueue.main.async { self.enqueue(["type": "tokenChanged"]) }
    }

    private func finish(_ token: String?) {
        guard let callback = pending else { return }
        pending = nil
        fetching = false
        if token != nil {
            store.set(true, forKey: key)
            Messaging.messaging().isAutoInitEnabled = true
        }
        callback(token, token == nil ? "registration_failed" : nil)
    }

    @objc(event:value:)
    public static func event(_ kind: Int, value: Any?) {
        let s = shared
        if kind == 3, let info = value as? [String: Any], let id = info["gcm.message_id"] as? String {
            var data = [String: String]()
            for (k,v) in info where !k.hasPrefix("google.") && !k.hasPrefix("gcm.") && k != "aps" {
                data[k] = v as? String
            }
            var item: [String: Any] = ["type": "message", "id": id, "data": data,
                "sentAt": (info["google.sent_time"] as? NSNumber) ?? NSNumber(value: Int64(Date().timeIntervalSince1970 * 1000))]
            let alert = (info["aps"] as? [String: Any])?["alert"]
            item["title"] = (alert as? [String: Any])?["title"] as? String
            item["body"] = (alert as? [String: Any])?["body"] as? String ?? alert as? String
            s.enqueue(item)
            return
        }
        guard s.pending != nil, !s.fetching else { return }
        guard kind == 1, let token = value as? Data else { s.finish(nil); return }
        s.fetching = true
        let generation = s.generation
        Messaging.messaging().apnsToken = token
        Messaging.messaging().token { token, error in
            DispatchQueue.main.async {
                if generation == s.generation { s.finish(error == nil ? token : nil) }
            }
        }
    }

    @objc(call:args:done:)
    public static func call(_ op: String, args: [String: Any], done: @escaping (Any?, String?) -> Void) {
        let s = shared
        switch op {
        case "requestPermission":
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) {
                granted, error in done(granted, error == nil ? nil : "permission_request_failed")
            }
        case "nextEvent":
            var events = s.store.array(forKey: s.queue) ?? []
            let first = events.first
            if first != nil { events.removeFirst(); s.store.set(events, forKey: s.queue) }
            done(first ?? NSNull(), nil)
        case "register", "unregister":
            guard s.pending == nil, !s.deleting else { done(nil, "busy"); return }
            guard s.configure() else { done(nil, "missing_config"); return }
            s.generation += 1
            if op == "unregister" {
                s.deleting = true
                s.store.removeObject(forKey: s.key)
                s.store.removeObject(forKey: s.queue)
                Messaging.messaging().isAutoInitEnabled = false
                Messaging.messaging().deleteToken { error in
                    DispatchQueue.main.async {
                        s.deleting = false
                        done(error == nil, error == nil ? nil : "unregister_failed")
                    }
                }
                return
            }
            s.pending = done
            let generation = s.generation
            #if os(macOS)
            NSApplication.shared.registerForRemoteNotifications()
            #else
            UIApplication.shared.registerForRemoteNotifications()
            #endif
            DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
                if s.generation == generation { s.finish(nil) }
            }
        default: done(nil, "unknown_operation")
        }
    }
}
