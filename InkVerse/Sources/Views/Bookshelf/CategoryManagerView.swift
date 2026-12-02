import SwiftUI

struct CategoryManagerView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var editingCategory: BookCategory?
    @State private var isCreatingNew: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.categories) { cat in
                        Button {
                            editingCategory = cat
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: cat.iconName)
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .frame(width: 34, height: 34)
                                    .background(cat.swiftUIColor, in: RoundedRectangle(cornerRadius: 8))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cat.name)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    let count = store.items.filter { $0.categoryID == cat.id }.count
                                    Text("\(count) 本书籍")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            store.deleteCategory(id: store.categories[idx].id)
                        }
                    }
                } header: {
                    Text("我的自定义分类")
                } footer: {
                    Text("点击分类可编辑名称、图标和颜色，左滑可删除分类（删除分类不会删除书籍，书籍会自动移至「未分类」）。")
                }

                Section {
                    Button {
                        isCreatingNew = true
                    } label: {
                        Label("新建自定义分类", systemImage: "plus.circle.fill")
                    }
                }
            }
            .navigationTitle("分类管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .sheet(item: $editingCategory) { cat in
                CategoryEditorSheet(category: cat) { updated in
                    store.updateCategory(updated)
                    store.showToast("已更新分类：\(updated.name)")
                }
            }
            .sheet(isPresented: $isCreatingNew) {
                CategoryEditorSheet(
                    category: BookCategory(name: "", iconName: "folder.fill", colorName: "indigo"),
                    isNew: true
                ) { created in
                    store.addCategory(created)
                    store.showToast("已新建分类：\(created.name)")
                }
            }
        }
    }
}

private struct CategoryEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var category: BookCategory
    var isNew: Bool = false
    var onSave: (BookCategory) -> Void

    init(category: BookCategory, isNew: Bool = false, onSave: @escaping (BookCategory) -> Void) {
        _category = State(initialValue: category)
        self.isNew = isNew
        self.onSave = onSave
    }

    private let iconColumns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 6)

    var body: some View {
        NavigationStack {
            Form {
                Section("分类名称") {
                    TextField("例如：计算机科学 / 考研资料 / 历史传记", text: $category.name)
                }

                Section("主题色") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 12) {
                        ForEach(BookCategory.availableColors, id: \.name) { item in
                            let selected = category.colorName == item.name
                            Button {
                                category.colorName = item.name
                            } label: {
                                VStack(spacing: 4) {
                                    Circle()
                                        .fill(BookCategory.color(for: item.name))
                                        .frame(width: 30, height: 30)
                                        .overlay {
                                            if selected {
                                                Image(systemName: "checkmark")
                                                    .font(.caption.bold())
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                    Text(item.label)
                                        .font(.caption2)
                                        .foregroundStyle(.primary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("图标") {
                    LazyVGrid(columns: iconColumns, spacing: 12) {
                        ForEach(BookCategory.availableIcons, id: \.self) { symbol in
                            let selected = category.iconName == symbol
                            Button {
                                category.iconName = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.headline)
                                    .foregroundStyle(selected ? .white : .primary)
                                    .frame(width: 40, height: 40)
                                    .background(
                                        selected ? category.swiftUIColor : Color(.secondarySystemBackground),
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .navigationTitle(isNew ? "新建分类" : "编辑分类")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        var trimmed = category
                        trimmed.name = category.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(trimmed)
                        dismiss()
                    }
                    .disabled(category.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
