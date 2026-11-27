import Foundation

/// Your own backend. Both values are public by design (Supabase protects data with row-level
/// security), so they can live in source control. Secret keys live only in Supabase secrets.
nonisolated enum AppConfig {
    /// e.g. "https://abcdefgh.supabase.co"
    static let supabaseURL = ""
    /// The project's anon / publishable key.
    static let supabaseAnonKey = ""

    /// Where Google sign-in returns to the app. Must also be listed in
    /// Supabase → Authentication → URL Configuration → Redirect URLs.
    static let authCallbackScheme = "intake"
    static let authCallbackURL = "intake://auth-callback"

    static var isConfigured: Bool { !supabaseURL.isEmpty && !supabaseAnonKey.isEmpty }
}
