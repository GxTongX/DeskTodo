import AppKit
import Combine
import SwiftUI

struct TodoBoardView: View {
    @ObservedObject var store: TodoStore
    let focusInputPublisher: AnyPublisher<Void, Never>
    let onOpenStorageFolder: () -> Void
    let onDismissTemporaryElevation: () -> Void

    @State private var draftText = ""
    @State private var draftNotes = ""
    @State private var draftPriority: TodoPriority = .normal
    @State private var showQuickAddNotes: Bool
    @State private var showSettings = false
    @State private var expandedItemID: UUID?
    @State private var editingTitle = ""
    @State private var editingNotes = ""
    @State private var hoveredItemID: UUID?

    @FocusState private var isInputFocused: Bool
    @FocusState private var isQuickNotesFocused: Bool
    @FocusState private var focusedExpandedTitleID: UUID?
    @FocusState private var focusedExpandedNotesID: UUID?

    init(
        store: TodoStore,
        focusInputPublisher: AnyPublisher<Void, Never>,
        onOpenStorageFolder: @escaping () -> Void,
        onDismissTemporaryElevation: @escaping () -> Void,
        initialExpandedItemID: UUID? = nil,
        initialShowQuickAddNotes: Bool = false
    ) {
        self.store = store
        self.focusInputPublisher = focusInputPublisher
        self.onOpenStorageFolder = onOpenStorageFolder
        self.onDismissTemporaryElevation = onDismissTemporaryElevation
        _showQuickAddNotes = State(initialValue: initialShowQuickAddNotes)
        _expandedItemID = State(initialValue: initialExpandedItemID)
        if let id = initialExpandedItemID, let item = store.items.first(where: { $0.id == id }) {
            _editingTitle = State(initialValue: item.title)
            _editingNotes = State(initialValue: item.notes)
        }
    }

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
                collapseExpandedItem()
                showQuickAddNotes = false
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
        VStack(spacing: 6) {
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
                        if showQuickAddNotes {
                            isQuickNotesFocused = true
                        } else {
                            submitNewTask()
                        }
                    }
                    .onExitCommand {
                        if showQuickAddNotes {
                            showQuickAddNotes = false
                        } else {
                            isInputFocused = false
                            onDismissTemporaryElevation()
                        }
                    }

                // Toggle optional detailed notes drawer during creation
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showQuickAddNotes.toggle()
                        if showQuickAddNotes {
                            collapseExpandedItem()
                        }
                    }
                    if showQuickAddNotes {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                            isQuickNotesFocused = true
                        }
                    }
                } label: {
                    Image(systemName: showQuickAddNotes || !draftNotes.isEmpty ? "doc.text.fill" : "doc.text")
                        .font(.system(size: 12))
                        .foregroundStyle(
                            showQuickAddNotes || !draftNotes.isEmpty ? Color.accentColor : Color.secondary
                        )
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(showQuickAddNotes ? "收起描述框" : "顺手添加详细描述")

                if !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !showQuickAddNotes {
                    Button {
                        submitNewTask()
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .help("添加待办")
                }
            }

            if showQuickAddNotes {
                VStack(spacing: 6) {
                    notesEditorBox(
                        text: $draftNotes,
                        placeholder: "详细描述、步骤或链接（支持多行）…",
                        minHeight: 54,
                        maxHeight: 108,
                        focusBinding: $isQuickNotesFocused
                    )
                    .onExitCommand {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showQuickAddNotes = false
                        }
                    }

                    HStack(spacing: 8) {
                        Text("回车换行 · ⌘↩ 保存")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)

                        Spacer()

                        Button("取消") {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showQuickAddNotes = false
                                draftNotes = ""
                            }
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .buttonStyle(.plain)

                        Button("添加") {
                            submitNewTask()
                        }
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(
                            draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? Color.primary.opacity(0.08)
                                : Color.accentColor,
                            in: Capsule()
                        )
                        .foregroundStyle(
                            draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? Color.secondary
                                : Color.white
                        )
                        .buttonStyle(.plain)
                        .disabled(draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .keyboardShortcut(.return, modifiers: .command)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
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
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(store.visibleItems) { item in
                                if expandedItemID == item.id {
                                    expandedTaskCard(item)
                                        .id(item.id)
                                } else {
                                    compactTaskRow(item)
                                        .id(item.id)
                                }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                    }
                    .onChange(of: expandedItemID) { _, newID in
                        if let newID {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                proxy.scrollTo(newID, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Compact Row (Progressive Disclosure)

    @ViewBuilder
    private func compactTaskRow(_ item: TodoItem) -> some View {
        let isHovered = hoveredItemID == item.id

        HStack(alignment: .top, spacing: 8) {
            checkboxButton(for: item)
                .padding(.top, 1)

            // Click anywhere on body to expand Things-style inline detail card
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13))
                    .foregroundStyle(item.isDone ? .secondary : .primary)
                    .strikethrough(item.isDone, color: .secondary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if item.hasNotes {
                    HStack(spacing: 4) {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: 9.5))
                        Text(item.notesPreview)
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                expandItem(item, focusNotes: false)
            }

            // Right side: hover actions or resting indicators
            if isHovered {
                HStack(spacing: 3) {
                    Button {
                        expandItem(item, focusNotes: true)
                    } label: {
                        Image(systemName: item.hasNotes ? "doc.text.fill" : "doc.text")
                            .font(.system(size: 10.5))
                            .foregroundStyle(item.hasNotes ? Color.accentColor : Color.secondary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(item.hasNotes ? "查看/编辑详细描述" : "添加详细描述")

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
                .padding(.top, 1)
            } else if !item.isDone && item.priority != .normal {
                Circle()
                    .fill(priorityColor(item.priority))
                    .frame(width: 6, height: 6)
                    .padding(.top, 6)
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
            taskContextMenu(for: item, isExpanded: false)
        }
    }

    // MARK: - Expanded Detail Card (Things 3 style inline expansion)

    @ViewBuilder
    private func expandedTaskCard(_ item: TodoItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Top: Checkbox + editable title + collapse button
            HStack(alignment: .center, spacing: 8) {
                checkboxButton(for: item)

                TextField("任务标题", text: $editingTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(item.isDone ? .secondary : .primary)
                    .focused($focusedExpandedTitleID, equals: item.id)
                    .onChange(of: editingTitle) { _, newValue in
                        if expandedItemID == item.id {
                            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                store.updateTitle(item, newTitle: newValue)
                            }
                        }
                    }
                    .onSubmit {
                        focusedExpandedNotesID = item.id
                    }
                    .onExitCommand {
                        collapseExpandedItem()
                    }

                Button {
                    collapseExpandedItem()
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("收起详情 (Esc)")
            }

            // Middle: Multi-line detailed description editor (auto-saves on edit, IME-safe local state)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
                    )

                if editingNotes.isEmpty {
                    Text("添加详细描述、步骤、备注或链接…")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $editingNotes)
                    .font(.system(size: 12))
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                    .focused($focusedExpandedNotesID, equals: item.id)
                    .onChange(of: editingNotes) { _, newValue in
                        if expandedItemID == item.id {
                            store.updateNotes(item, newNotes: newValue)
                        }
                    }
                    .onExitCommand {
                        collapseExpandedItem()
                    }
            }
            .frame(minHeight: 74, maxHeight: 156)

            // Bottom toolbar: direct priority selector + copy + delete + done
            HStack(spacing: 6) {
                // Direct 3-level priority pills
                HStack(spacing: 3) {
                    ForEach(TodoPriority.allCases, id: \.self) { prio in
                        let selected = item.priority == prio
                        Button {
                            store.setPriority(item, priority: prio)
                        } label: {
                            HStack(spacing: 3) {
                                Circle()
                                    .fill(priorityColor(prio))
                                    .frame(width: 6, height: 6)
                                Text(prio.label)
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(
                                selected ? priorityColor(prio).opacity(0.16) : Color.primary.opacity(0.04),
                                in: Capsule()
                            )
                            .foregroundStyle(selected ? .primary : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 4)

                Button {
                    copyItemText(item)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("复制标题与描述")

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        expandedItemID = nil
                        store.delete(item)
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("删除任务")

                Button("收起") {
                    collapseExpandedItem()
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(Color.accentColor.opacity(0.16), in: Capsule())
                .foregroundStyle(Color.accentColor)
                .buttonStyle(.plain)
                .keyboardShortcut(.return, modifiers: .command)
                .help("收起详情卡片 (⌘↩ 或 Esc)")
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.62))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.28), lineWidth: 1)
        )
        .contextMenu {
            taskContextMenu(for: item, isExpanded: true)
        }
    }

    // MARK: - Shared Subviews

    private func checkboxButton(for item: TodoItem) -> some View {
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
    }

    private func notesEditorBox(
        text: Binding<String>,
        placeholder: String,
        minHeight: CGFloat,
        maxHeight: CGFloat,
        focusBinding: FocusState<Bool>.Binding
    ) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                )

            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 8)
                    .allowsHitTesting(false)
            }

            TextEditor(text: text)
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
                .focused(focusBinding)
        }
        .frame(minHeight: minHeight, maxHeight: maxHeight)
    }

    @ViewBuilder
    private func taskContextMenu(for item: TodoItem, isExpanded: Bool) -> some View {
        Button(isExpanded ? "收起详情" : "展开/编辑详情") {
            if isExpanded {
                collapseExpandedItem()
            } else {
                expandItem(item, focusNotes: true)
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
        Button(item.hasNotes ? "复制标题与描述" : "复制文字") {
            copyItemText(item)
        }
        Divider()
        Button("删除", role: .destructive) {
            if expandedItemID == item.id {
                expandedItemID = nil
            }
            store.delete(item)
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            Text("⌥T 显隐 · 点击任务展开详情")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)

            Spacer()

            if store.completedCount > 0 {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        if let id = expandedItemID,
                           store.items.first(where: { $0.id == id })?.isDone == true {
                            expandedItemID = nil
                        }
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

    // MARK: - Helpers & Bindings

    private func expandItem(_ item: TodoItem, focusNotes: Bool) {
        commitCurrentExpandedEdits()
        editingTitle = item.title
        editingNotes = item.notes
        withAnimation(.easeInOut(duration: 0.16)) {
            showQuickAddNotes = false
            expandedItemID = item.id
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            if focusNotes {
                focusedExpandedNotesID = item.id
            }
        }
    }

    private func collapseExpandedItem() {
        commitCurrentExpandedEdits()
        withAnimation(.easeInOut(duration: 0.15)) {
            focusedExpandedTitleID = nil
            focusedExpandedNotesID = nil
            expandedItemID = nil
        }
    }

    private func commitCurrentExpandedEdits() {
        guard let id = expandedItemID,
              let item = store.items.first(where: { $0.id == id }) else { return }
        let trimmedTitle = editingTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty {
            store.updateTitle(item, newTitle: trimmedTitle)
        }
        store.updateNotes(item, newNotes: editingNotes)
    }

    private func submitNewTask() {
        store.add(title: draftText, notes: draftNotes, priority: draftPriority)
        draftText = ""
        draftNotes = ""
        draftPriority = .normal
        withAnimation(.easeInOut(duration: 0.15)) {
            showQuickAddNotes = false
        }
    }

    private func copyItemText(_ item: TodoItem) {
        let content = item.hasNotes ? "\(item.title)\n\n\(item.notes)" : item.title
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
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
