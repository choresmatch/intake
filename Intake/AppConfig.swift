import Foundation

/// Your own backend. Both values are public by design (Supabase protects data with row-level
/// security), so they can live in source control. Secret keys live only in Supabase secrets.
nonisolated enum AppConfig {
    /// e.g. "https://abcdefgh.supabase.co"
    static let supabaseURL = "https://tzlgtwooocrlxintehhv.supabase.co"
    /// The project's anon / publishable key.
    static let supabaseAnonKey = "sb_publishable_XpidvUkiPH0HcIfXtKMtqw_TnlLfzVx"

    /// Where Google sign-in returns to the app. Must also be listed in
    /// Supabase → Authentication → URL Configuration → Redirect URLs.
    static let authCallbackScheme = "intake"
    static let authCallbackURL = "intake://auth-callback"

    /// Public pages (privacy policy, terms, support). Hosted from the repo's site/ folder.
    static let websiteURL = "https://valjetahoxha.github.io/intake-site/"
    static let privacyURL = URL(string: websiteURL + "privacy.html")!
    static let termsURL = URL(string: websiteURL + "terms.html")!
    static let supportURL = URL(string: websiteURL + "index.html#support")!

    static var isConfigured: Bool { !supabaseURL.isEmpty && !supabaseAnonKey.isEmpty }
}
