/// Input Monitoring (listen-event) permission, required for any push-to-talk key event tap.
/// A filtering tap (one that swallows the shortcut's keys) additionally needs Accessibility.
@MainActor
protocol InputMonitoringAuthorizing: AnyObject {
    /// Current status. Never prompts.
    func status() -> PermissionStatus
    /// May show the system prompt (which links to System Settings). Call only from a user action.
    func request()
}
