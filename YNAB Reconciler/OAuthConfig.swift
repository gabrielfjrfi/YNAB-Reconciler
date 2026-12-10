import Foundation

enum OAuthConfig {
    static let ynabClientID = "1NhfAxFGUQe-1c7RHS3-f4ts2H5PkCjMjwz3dPbQjDU"
    static let ynabRedirectURI = "reconciler-oauth://ynab-callback"
    static let ynabCallbackScheme = "reconciler-oauth"
    nonisolated static let ynabRelayBaseURL = URL(string: "https://reconciler-relay.gabrielfjrfi.workers.dev")!
}
