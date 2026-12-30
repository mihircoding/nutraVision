import Foundation

/// The demo accounts' password. CI passes the DEMO_PASSWORD repo secret, because the live accounts must not
/// use the password that's public in this repo. Without it, the tests use the one from supabase/seed.sql.
enum DemoAccount {
    static var password: String {
        let secret = ProcessInfo.processInfo.environment["DEMO_PASSWORD"] ?? ""
        return secret.isEmpty ? "demo1234" : secret
    }
}
