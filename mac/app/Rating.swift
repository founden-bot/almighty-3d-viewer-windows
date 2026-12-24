import Foundation

/// Apple's own question for a rating, in the apps of its stores alone (iPhone, iPad and the Mac App Store). It is asked once
/// somebody has opened four models on two different days, a moment after a model stands on the stage, and at most once in 120
/// days. Whether it is shown is Apple's to decide, and what is answered never reaches this app.
enum Rating {
    private static var last = ""
    /// The page's name tells that a model stands: "Knight.glb - Almighty 3D Viewer".
    static func saw(_ title: String, then ask: @escaping () -> Void) {
        guard title.contains(" - "), title != last else { return }
        last = title
        let kept = UserDefaults.standard, today = Int(Date().timeIntervalSince1970 / 86_400), opened = kept.integer(forKey: "opened") + 1
        var days = kept.integer(forKey: "days")
        if kept.integer(forKey: "lastDay") != today { days += 1; kept.set(today, forKey: "lastDay"); kept.set(days, forKey: "days") }
        kept.set(opened, forKey: "opened")
        guard opened >= 4, days >= 2, today - kept.integer(forKey: "askedOn") >= 120 else { return }
        kept.set(today, forKey: "askedOn"); DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: ask)
    }
}
