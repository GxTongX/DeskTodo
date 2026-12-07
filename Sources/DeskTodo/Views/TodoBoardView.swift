import AppKit
import Combine
import SwiftUI

struct TodoBoardView: View {
    @ObservedObject var store: TodoStore
    let focusInputPublisher: AnyPublisher<Void, Never>
    let onOpenStorageFolder: () -> Void
    let onDismissTemporaryElevation: () -> Void

    @State private var draftText = ""
    @State private var draftPriority: TodoPriority = .normal
    @State private var showSettings = false
    @State private var editingItemID: UUID?
    @State private var editingText = ""
    @State private var hoveredItemID: UUID?

    @FocusState private var isInputFocused: Bool
    @FocusState private var isEditFieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            if !store.settings.isCollapsed {
                Divider().opacity(0.4)
                quickAddBar
                Divider().opacity(0.3)
                taskListArea
                footerBar
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    store.settings.pinMode == .floating
                        ? Color.accentColor.opacity(0.35)
                        : Color.primary.opacity(0.16),
                    lineWidth: 1
                )
        )
        .onReceive(focusInputPublisher) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                isInputFocused = true
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "checklist")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)

            if store.settings.isCollapsed {
                collapsedSummary
            } else {
                Text("待办")
                    .font(.system(size: 13, weight: .semibold))

                if store.remainingCount > 0 {
                    Text("\(store.remainingCount)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                }
            }

            Spacer(minLength: 4)

            // 1-click PinMode switch
            Button {
                store.settings.pinMode = store.settings.pinMode.toggled
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: store.settings.pinMode.symbolName)
                        .font(.system(size: 10, weight: .semibold))
                    Text(store.settings.pinMode == .floating ? "置顶" : "桌面")
                        .font(.system(size: 11, weight: .medium))
                }
                .fixedSize()
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    store.settings.pinMode == .floating
                        ? Color.accentColor.opacity(0.18)
                        : Color.primary.opacity(0.08),
                    in: Capsule()
                )
                .foregroundStyle(
                    store.settings.pinMode == .floating ? Color.accentColor : Color.secondary
                )
            }
            .buttonStyle(.plain)
            .help(store.settings.pinMode == .floating ? "当前：始终悬浮置顶（点击切换为贴在桌面）" : "当前：贴在桌面壁纸层（点击切换为悬浮置顶）")

            // Settings popover
            if !store.settings.isCollapsed {
                Button {
                    showSettings.toggle()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("外观与设置")
                .popover(isPresented: $showSettings, arrowEdge: .bottom) {
                    settingsPopover
                }
            }

            // Collapse / Expand
            Button {
                showSettings = false
                editingItemID = nil
                store.settings.isCollapsed.toggle()
            } label: {
                Image(systemName: store.settings.isCollapsed ? "chevron.down" : "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(store.settings.isCollapsed ? "展开待办" : "折叠成顶部小条")
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
    }

    private var collapsedSummary: some View {
        Group {
            if let first = store.items.first(where: { !$0.isDone }) {
                Text("(\(store.remainingCount)) \(first.title)")
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else {
                Text("全部完成")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Quick Add

    private var quickAddBar: some View {
        HStack(spacing: 8) {
            Button {
                draftPriority = draftPriority.next
            } label: {
                Circle()
                    .fill(priorityColor(draftPriority))
                    .frame(width: 9, height: 9)
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("优先级：\(draftPriority.label)（点击切换）")

            TextField("添加待办，回车保存…", text: $draftText)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($isInputFocused)
                .onSubmit {
                    submitNewTask()
                }
                .onExitCommand {
                    isInputFocused = false
                    onDismissTemporaryElevation()
                }

            if !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    submitNewTask()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.primary.opacity(0.03))
    }

    // MARK: - Task List

    private var taskListArea: some View {
        Group {
            if store.visibleItems.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 26))
                        .foregroundStyle(.tertiary)
                    Text(store.items.isEmpty ? "暂无待办" : "当前待办已全部完成")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("在上方输入内容，按回车即可添加")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(store.visibleItems) { item in
                            taskRow(item)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
            }
        }
    }

    @ViewBuilder
    private func taskRow(_ item: TodoItem) -> some View {
        let isHovered = hoveredItemID == item.id
        let isEditing = editingItemID == item.id

        HStack(spacing: 8) {
            // Checkbox
            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    store.toggle(item)
                }
            } label: {
                ZStack {
                    Circle()
                        .strokeBorder(
                            item.isDone ? Color.green : priorityRingColor(item.priority),
                            lineWidth: item.isDone ? 0 : 1.6
                        )
                        .background(
                            Circle().fill(item.isDone ? Color.green : Color.clear)
                        )
                        .frame(width: 16, height: 16)

                    if item.isDone {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Title or inline edit
            if isEditing {
                TextField("编辑待办", text: $editingText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($isEditFieldFocused)
                    .onSubmit {
                        commitEdit(item)
                    }
                    .onExitCommand {
                        editingItemID = nil
                    }
                    .onChange(of: isEditFieldFocused) { _, focused in
                        if !focused && editingItemID == item.id {
                            commitEdit(item)
                        }
                    }
            } else {
                Text(item.title)
                    .font(.system(size: 13))
                    .foregroundStyle(item.isDone ? .secondary : .primary)
                    .strikethrough(item.isDone, color: .secondary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        editingItemID = item.id
                        editingText = item.title
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                            isEditFieldFocused = true
                        }
                    }
            }

            // Hover actions or priority dot
            if isHovered && !isEditing {
                HStack(spacing: 4) {
                    if !item.isDone {
                        Button {
                            store.cyclePriority(item)
                        } label: {
                            Circle()
                                .fill(priorityColor(item.priority))
                                .frame(width: 8, height: 8)
                                .padding(4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("切换优先级（当前：\(item.priority.label)）")
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            store.delete(item)
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("删除")
                }
            } else if !item.isDone && item.priority != .normal {
                Circle()
                    .fill(priorityColor(item.priority))
                    .frame(width: 6, height: 6)
                    .padding(.trailing, 4)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
        )
        .onHover { hovering in
            hoveredItemID = hovering ? item.id : (hoveredItemID == item.id ? nil : hoveredItemID)
        }
        .contextMenu {
            Button("编辑") {
                editingItemID = item.id
                editingText = item.title
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    isEditFieldFocused = true
                }
            }
            if !item.isDone {
                Button("切换优先级（当前：\(item.priority.label)）") {
                    store.cyclePriority(item)
                }
                Button("上移") {
                    store.moveUp(item)
                }
                Button("下移") {
                    store.moveDown(item)
                }
            }
            Button("复制文字") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.title, forType: .string)
            }
            Divider()
            Button("删除", role: .destructive) {
                store.delete(item)
            }
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            Text("⌥T 显隐 · 双击编辑")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)

            Spacer()

            if store.completedCount > 0 {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        store.clearCompleted()
                    }
                } label: {
                    Text("清空已完成 (\(store.completedCount))")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.02))
    }

    // MARK: - Settings Popover

    private var settingsPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("透明度")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text("\(Int(store.settings.opacity * 100))%")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Slider(value: $store.settings.opacity, in: 0.45...1.0, step: 0.05)
            }

            Toggle("显示已完成项", isOn: $store.settings.showCompleted)
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 12))

            Divider()

            HStack {
                Button("打开本地数据目录") {
                    showSettings = false
                    onOpenStorageFolder()
                }
                .font(.system(size: 12))
                .buttonStyle(.link)
            }
        }
        .padding(14)
        .frame(width: 220)
    }

    // MARK: - Helpers

    private func submitNewTask() {
        store.add(title: draftText, priority: draftPriority)
        draftText = ""
        draftPriority = .normal
    }

    private func commitEdit(_ item: TodoItem) {
        store.updateTitle(item, newTitle: editingText)
        editingItemID = nil
    }

    private func priorityColor(_ priority: TodoPriority) -> Color {
        switch priority {
        case .normal: return Color.secondary.opacity(0.55)
        case .medium: return Color.orange
        case .high: return Color.red
        }
    }

    private func priorityRingColor(_ priority: TodoPriority) -> Color {
        switch priority {
        case .normal: return Color.secondary.opacity(0.65)
        case .medium: return Color.orange
        case .high: return Color.red
        }
    }
}
