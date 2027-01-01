import Foundation

/// One part of the how-to video, with the same steps to read. `start` is in seconds and comes from the video's
/// timeline: after a new render, copy the numbers videos/how-to/voice.py prints.
struct HowToChapter: Identifiable {
    let id: String
    let title: String
    let start: Double
    let steps: [String]

    /// "1:10"
    var time: String { String(format: "%d:%02d", Int(start) / 60, Int(start) % 60) }

    static func at(_ seconds: Double) -> HowToChapter? { all.last { $0.start <= seconds + 0.05 } }

    static let all = [
        HowToChapter(id: "welcome", title: "Welcome", start: 0, steps: [
            "This video shows you how to use the app. The steps are also written below.",
            "Most screens in the video are simplified drawings with made-up data. Yours will look a little different.",
        ]),
        HowToChapter(id: "setup", title: "Set up your profile", start: 4.89, steps: [
            "Enter your details, then choose your health condition and your goal.",
            "The app suggests daily targets. Check them, then tap Finish.",
            "To change them later, tap More, then Profile & Goals.",
        ]),
        HowToChapter(id: "dashboard", title: "Read your Dashboard", start: 15.43, steps: [
            "The ring shows how many calories you have left today.",
            "The boxes below show your nutrients. Sodium and saturated fat turn red when you go over your limit.",
        ]),
        HowToChapter(id: "food", title: "Add food", start: 26.2, steps: [
            "Tap Add at the bottom of the screen.",
            "Tap Search food, and type what you ate.",
            "For packaged food, tap Barcode, and point your phone at the code.",
            "Or tap Photo scan and take a picture. AI estimates what is on your plate. It can be wrong, so check it before you tap Add.",
        ]),
        HowToChapter(id: "badge", title: "What the badge means", start: 41.4, steps: [
            "Green: Good fit.",
            "Orange: OK in moderation.",
            "Red: Not recommended.",
            "For orange and red, the app tells you why, such as \u{201C}High sodium\u{201D}.",
        ]),
        HowToChapter(id: "voice", title: "Scan hands-free", start: 51.87, steps: [
            "On the Dashboard, tap Hands-free scan. The first time, allow the camera, the microphone and speech recognition.",
            "Point your phone at the food and say \u{201C}scan this\u{201D}.",
            "Then say \u{201C}add it\u{201D} or \u{201C}skip\u{201D}. The buttons on the screen do the same.",
        ]),
        HowToChapter(id: "track", title: "Weight, vitals, reminders", start: 60.66, steps: [
            "Weight: tap Add, then Log weight.",
            "Blood pressure and blood sugar: tap More, then Vitals.",
            "Daily reminders: tap More, then Reminders, and turn on the ones you want.",
        ]),
        HowToChapter(id: "health", title: "Connect Apple Health", start: 70.8, steps: [
            "Tap More, then Apple Health, then Connect Apple Health.",
            "Your iPhone asks what to share. You decide.",
        ]),
        HowToChapter(id: "doctor", title: "Share with your doctor", start: 78.55, steps: [
            "Give your doctor the email you signed up with. They send you a request from their NutraVision account.",
            "Tap More, then Care Team, then Accept.",
            "To stop sharing, tap Revoke.",
        ]),
        HowToChapter(id: "help", title: "Get help", start: 89.21, steps: [
            "Tap More, then Privacy & data, then Support.",
            "NutraVision is not medical advice. Always talk to your doctor.",
        ]),
    ]
}
