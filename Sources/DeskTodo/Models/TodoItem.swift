import Foundation

enum TodoPriority: Int, Codable, CaseIterable {
    case normal = 0
    case medium = 1
    case high = 2

    var label: String {
        switch self {
        case .normal: return "普通"
        case .medium: return "重要"
        case .high: return "紧急"
        }
    }

    var next: TodoPriority {
        switch self {
        case .normal: return .medium
        case .medium: return .high
        case .high: return .normal
        }
    }
}

struct TodoItem: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var isDone: Bool
    var priority: TodoPriority
    let createdAt: Date
    var completedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        isDone: Bool = false,
        priority: TodoPriority = .normal,
        createdAt: Date = Date(),
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.isDone = isDone
        self.priority = priority
        self.createdAt = createdAt
        self.completedAt = completedAt
    }
}
