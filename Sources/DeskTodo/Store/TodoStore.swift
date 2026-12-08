import Foundation
import Combine

@MainActor
final class TodoStore: ObservableObject {
    @Published var items: [TodoItem] = [] {
        didSet {
            if isLoaded { saveItems() }
        }
    }

    @Published var settings: AppSettings = AppSettings() {
        didSet {
            if isLoaded { saveSettings() }
        }
    }

    private var isLoaded = false
    private let defaults: UserDefaults
    private let settingsKey = "DeskTodo.AppSettings.v1"

    let storageDirectory: URL
    private var jsonFileURL: URL { storageDirectory.appendingPathComponent("todos.json") }
    private var markdownFileURL: URL { storageDirectory.appendingPathComponent("todo.md") }

    init(storageDirectory: URL? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let storageDirectory {
            self.storageDirectory = storageDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".desktodo")
            self.storageDirectory = appSupport.appendingPathComponent("DeskTodo", isDirectory: true)
        }
        loadAll()
        isLoaded = true
    }

    var remainingCount: Int {
        items.filter { !$0.isDone }.count
    }

    var completedCount: Int {
        items.filter { $0.isDone }.count
    }

    var visibleItems: [TodoItem] {
        let active = items.filter { !$0.isDone }
        let completed = settings.showCompleted ? items.filter { $0.isDone } : []
        return active + completed
    }

    func add(title: String, notes: String = "", priority: TodoPriority = .normal) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let cleanedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = TodoItem(title: trimmed, notes: cleanedNotes, priority: priority)
        items.insert(item, at: 0)
    }

    func toggle(_ item: TodoItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].isDone.toggle()
        items[idx].completedAt = items[idx].isDone ? Date() : nil
    }

    func updateTitle(_ item: TodoItem, newTitle: String) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        guard items[idx].title != trimmed else { return }
        items[idx].title = trimmed
    }

    func updateNotes(_ item: TodoItem, newNotes: String) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        guard items[idx].notes != newNotes else { return }
        items[idx].notes = newNotes
    }

    func setPriority(_ item: TodoItem, priority: TodoPriority) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        guard items[idx].priority != priority else { return }
        items[idx].priority = priority
    }

    func cyclePriority(_ item: TodoItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].priority = items[idx].priority.next
    }

    func delete(_ item: TodoItem) {
        items.removeAll { $0.id == item.id }
    }

    func clearCompleted() {
        items.removeAll { $0.isDone }
    }

    func moveUp(_ item: TodoItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }), idx > 0 else { return }
        items.swapAt(idx, idx - 1)
    }

    func moveDown(_ item: TodoItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }), idx < items.count - 1 else { return }
        items.swapAt(idx, idx + 1)
    }

    // MARK: - Persistence

    private func ensureDirectory() {
        try? FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
    }

    private func loadAll() {
        ensureDirectory()

        if let data = defaults.data(forKey: settingsKey),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = decoded
        }

        if FileManager.default.fileExists(atPath: jsonFileURL.path) {
            if let data = try? Data(contentsOf: jsonFileURL),
               let decoded = decodeItems(from: data) {
                items = decoded
            } else {
                // Never overwrite an existing unreadable file; keep a backup copy instead.
                let backupURL = storageDirectory.appendingPathComponent("todos.backup.json")
                try? FileManager.default.removeItem(at: backupURL)
                try? FileManager.default.copyItem(at: jsonFileURL, to: backupURL)
                items = []
            }
        } else {
            items = [
                TodoItem(
                    title: "点击任意任务可展开编辑详细描述",
                    notes: "支持多行文本、粘贴链接与自动保存；点击「收起」或按 Esc 即可合上详情卡片。",
                    priority: .normal
                ),
                TodoItem(title: "点右上角按钮可切换「悬浮置顶 / 贴在桌面」", priority: .medium),
                TodoItem(title: "按 ⌥T 可随时显隐面板并聚焦输入框", priority: .normal)
            ]
            saveItems()
        }
    }

    private func decodeItems(from data: Data) -> [TodoItem]? {
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601
        if let decoded = try? isoDecoder.decode([TodoItem].self, from: data) {
            return decoded
        }

        let fallbackDecoder = JSONDecoder()
        if let decoded = try? fallbackDecoder.decode([TodoItem].self, from: data) {
            return decoded
        }

        return nil
    }

    private func saveItems() {
        ensureDirectory()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(items) {
            try? data.write(to: jsonFileURL, options: .atomic)
        }
        exportMarkdown()
    }

    private func exportMarkdown() {
        var lines: [String] = ["# DeskTodo", ""]
        let active = items.filter { !$0.isDone }
        let completed = items.filter { $0.isDone }

        if !active.isEmpty {
            lines.append("## 待办")
            for item in active {
                let prefix = item.priority == .high ? "[!] " : (item.priority == .medium ? "[*] " : "")
                lines.append("- [ ] \(prefix)\(item.title)")
                appendNotesMarkdown(item.notes, to: &lines)
            }
            lines.append("")
        }

        if !completed.isEmpty {
            lines.append("## 已完成")
            for item in completed {
                lines.append("- [x] \(item.title)")
                appendNotesMarkdown(item.notes, to: &lines)
            }
            lines.append("")
        }

        let content = lines.joined(separator: "\n")
        try? content.write(to: markdownFileURL, atomically: true, encoding: .utf8)
    }

    private func appendNotesMarkdown(_ notes: String, to lines: inout [String]) {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        for rawLine in trimmed.components(separatedBy: .newlines) {
            lines.append("  > \(rawLine)")
        }
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: settingsKey)
        }
    }
}
