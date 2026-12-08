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
    var notes: String
    var isDone: Bool
    var priority: TodoPriority
    let createdAt: Date
    var completedAt: Date?

    var hasNotes: Bool {
        !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var notesPreview: String {
        notes
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first(where: { !$0.isEmpty }) ?? ""
    }

    init(
        id: UUID = UUID(),
        title: String,
        notes: String = "",
        isDone: Bool = false,
        priority: TodoPriority = .normal,
        createdAt: Date = Date(),
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.isDone = isDone
        self.priority = priority
        self.createdAt = createdAt
        self.completedAt = completedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, notes, isDone, priority, createdAt, completedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.title = try container.decode(String.self, forKey: .title)
        self.notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        self.isDone = try container.decode(Bool.self, forKey: .isDone)
        self.priority = try container.decodeIfPresent(TodoPriority.self, forKey: .priority) ?? .normal
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
    }
}
