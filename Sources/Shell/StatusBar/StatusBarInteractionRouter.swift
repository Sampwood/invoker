import AppKit

enum StatusBarInteractionAction: Equatable {
    case toggleCalendar
    case showMenu
    case toggleSystemMonitor
    case ignore
}

enum StatusBarInteractionRouter {
    static func action(for eventType: NSEvent.EventType, overDeer: Bool) -> StatusBarInteractionAction {
        switch eventType {
        case .leftMouseUp:
            return overDeer ? .toggleSystemMonitor : .toggleCalendar
        case .rightMouseUp:
            return overDeer ? .ignore : .showMenu
        default:
            return .ignore
        }
    }
}
