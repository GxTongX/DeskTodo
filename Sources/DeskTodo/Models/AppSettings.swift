import Foundation

enum PinMode: String, Codable, CaseIterable {
    case floating
    case desktop

    var title: String {
        switch self {
        case .floating: return "悬浮置顶"
        case .desktop: return "贴在桌面"
        }
    }

    var symbolName: String {
        switch self {
        case .floating: return "pin.fill"
        case .desktop: return "desktopcomputer"
        }
    }

    var toggled: PinMode {
        self == .floating ? .desktop : .floating
    }
}

struct AppSettings: Codable, Equatable {
    var pinMode: PinMode = .floating
    var opacity: Double = 0.94
    var isCollapsed: Bool = false
    var showCompleted: Bool = true
}
