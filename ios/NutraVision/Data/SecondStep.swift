import Foundation
import Supabase

/// Two-step sign-in for doctors: the password, then a 6-digit code from an authenticator app. The database refuses
/// patients' data until both are done (migration 0011), so the screens here are only how to get through.
extension Backend {
    struct SecondStepSetup: Equatable {
        let factorId: String
        /// To type into an authenticator app by hand.
        let key: String
        /// Opens the iPhone's Passwords app, and is what the QR code holds.
        let link: URL?
    }

    /// The account's confirmed code generator, or nil when two-step sign-in is off. Asks the server: it may have been
    /// turned on from another phone.
    func secondStepFactor() async throws -> String? {
        try await run { try await factors().first { $0.status == .verified }?.id }
    }

    /// `mfa.listFactors()` only reads the copy saved at sign-in, which still has a factor turned off since.
    private func factors() async throws -> [Factor] {
        try await client.auth.user().factors ?? []
    }

    /// On, and this session hasn't entered the code yet.
    func needsSecondStep() async throws -> Bool {
        let factor = try await secondStepFactor()
        return factor != nil && !Self.hasBothSteps(client.auth.currentSession?.accessToken)
    }

    func startSecondStepSetup() async throws -> SecondStepSetup {
        try await run {
            // Left behind by a setup that was never finished.
            for factor in try await factors() where factor.status != .verified {
                _ = try await client.auth.mfa.unenroll(params: MFAUnenrollParams(factorId: factor.id))
            }
            let response = try await client.auth.mfa.enroll(params: MFATotpEnrollParams(issuer: "NutraVision"))
            guard let totp = response.totp else { throw BackendError.message("Two-step sign-in isn't available right now. Please try again later.") }
            return SecondStepSetup(factorId: response.id, key: totp.secret, link: URL(string: totp.uri))
        }
    }

    /// Finishes the setup, or the sign-in. From then on this session has done both steps.
    func confirmSecondStep(factorId: String, code: String) async throws {
        try await run {
            _ = try await client.auth.mfa.challengeAndVerify(params: MFAChallengeAndVerifyParams(factorId: factorId, code: code))
        }
    }

    func turnOffSecondStep(factorId: String) async throws {
        try await run { _ = try await client.auth.mfa.unenroll(params: MFAUnenrollParams(factorId: factorId)) }
    }

    /// Whether a session's token says both steps are done ("aal2"). Only decides which screen to show: the server
    /// checks the token's signature and decides for itself.
    nonisolated static func hasBothSteps(_ token: String?) -> Bool {
        struct Claims: Decodable { let aal: String? }
        guard let parts = token?.split(separator: "."), parts.count == 3 else { return false }
        var body = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        body += String(repeating: "=", count: (4 - body.count % 4) % 4)
        return Data(base64Encoded: body).flatMap { try? JSONDecoder().decode(Claims.self, from: $0) }?.aal == "aal2"
    }
}
