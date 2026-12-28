import AppKit

enum StatusBarInteractionAction: Equatable {
    case toggleCalendar
    case showMenu
    case toggleSystemMonitor
    case showAccessibilityMenu
    case ignore
}

enum StatusBarInteractionRouter {
    static func action(for eventType: NSEvent.EventType?, overDeer: Bool) -> StatusBarInteractionAction {
        switch eventType {
        case .leftMouseUp:
            return overDeer ? .toggleSystemMonitor : .toggleCalendar
        case .rightMouseUp:
            return .showMenu
        case nil, .keyDown, .keyUp:
            return .showAccessibilityMenu
        default:
            return .ignore
        }
    }
}
