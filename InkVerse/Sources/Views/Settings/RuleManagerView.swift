import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct RuleManagerView: View {
    @Environment(LibraryStore.self) private var store

    @State private var showImportJSON: Bool = false
    @State private var showImportURL: Bool = false
    @State private var showFileImporter: Bool = false
    @State private var editingRule: RuleSource?
    @State private var isCreatingNew: Bool = false

    @State private var jsonInput: String = ""
    @State private var urlInput: String = ""
    @State private var isImportingFromURL: Bool = false

    var body: some View {
        List {
            Section {
                Button {
                    showImportURL = true
                } label: {
                    Label("从网络链接导入规则 (URL)", systemImage: "link.badge.plus")
                }
                Button {
                    jsonInput = UIPasteboard.general.string ?? ""
                    showImportJSON = true
                } label: {
                    Label("粘贴 JSON / Legado 书源导入", systemImage: "doc.on.clipboard")
                }
                Button {
                    showFileImporter = true
                } label: {
                    Label("从本地 JSON 文件导入", systemImage: "folder.badge.plus")
                }
                Button {
                    isCreatingNew = true
                } label: {
                    Label("手动新建自定义规则", systemImage: "plus.square")
                }
            } header: {
                Text("导入与新建")
            }

            Section {
                if store.rules.isEmpty {
                    Text("暂无规则，点击上方导入或新建。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.rules) { rule in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(rule.mediaType.displayName)
                                        .font(.caption2.bold())
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(rule.mediaType == .manga ? Color.orange : Color.indigo, in: Capsule())

                                    Text(rule.name)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                }
                                Text("\(rule.group) · \(rule.baseURL)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editingRule = rule
                            }

                            Spacer()

                            Toggle("", isOn: Binding(
                                get: { rule.enabled },
                                set: { _ in store.toggleRuleEnabled(id: rule.id) }
                            ))
                            .labelsHidden()
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            store.deleteRule(id: store.rules[idx].id)
                        }
                    }
                }
            } header: {
                Text("已安装规则 (\(store.rules.count))")
            } footer: {
                Text("点击规则可编辑或在线测试，左滑删除。支持 InkVerse 规则与常见 Legado (阅读) JSON 书源格式。")
            }
        }
        .navigationTitle("书源 / 图源管理")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("复制全部 JSON") {
                    UIPasteboard.general.string = store.exportRulesJSON()
                    store.showToast("已复制全部规则 JSON 到剪贴板")
                }
                .font(.caption)
            }
        }
        .sheet(isPresented: $showImportJSON) {
            NavigationStack {
                VStack(spacing: 12) {
                    Text("支持粘贴单个或数组形式的 InkVerse 规则 JSON，或 Legado 书源 JSON：")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    TextEditor(text: $jsonInput)
                        .font(.system(.caption, design: .monospaced))
                        .padding(8)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.3)))
                }
                .padding()
                .navigationTitle("粘贴 JSON 导入")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("取消") { showImportJSON = false }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("导入") {
                            importFromJSONText(jsonInput)
                            showImportJSON = false
                        }
                        .disabled(jsonInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
        .sheet(isPresented: $showImportURL) {
            NavigationStack {
                Form {
                    Section("规则订阅链接") {
                        TextField("https://example.com/sources.json", text: $urlInput)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
                .navigationTitle("网络导入规则")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("取消") { showImportURL = false }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("下载并导入") {
                            importFromRemoteURL()
                        }
                        .disabled(urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isImportingFromURL)
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.json, .plainText],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    do {
                        let count = try store.importRules(from: data)
                        store.showToast("成功导入 \(count) 条规则")
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                }
            }
        }
        .sheet(item: $editingRule) { rule in
            RuleEditorView(rule: rule) { updated in
                store.addOrUpdateRule(updated)
                store.showToast("已保存规则：\(updated.name)")
            }
        }
        .sheet(isPresented: $isCreatingNew) {
            let template = RuleSource(
                name: "新建书源",
                group: "自定义",
                mediaType: .novel,
                baseURL: "https://",
                enabled: true,
                searchURL: "https://example.com/search?q={{key}}",
                searchRule: SearchRule(
                    listSelector: "div.item",
                    titleSelector: "a@text",
                    authorSelector: ".author@text",
                    summarySelector: ".desc@text",
                    coverSelector: "img@src",
                    bookURLSelector: "a@href"
                ),
                tocRule: TOCRule(
                    listSelector: ".chapters a",
                    titleSelector: "@text",
                    chapterURLSelector: "@href"
                ),
                contentRule: ContentRule(contentSelector: "#content@html")
            )
            RuleEditorView(rule: template) { created in
                store.addOrUpdateRule(created)
                store.showToast("已创建规则：\(created.name)")
            }
        }
    }

    private func importFromJSONText(_ text: String) {
        guard let data = text.data(using: .utf8) else { return }
        do {
            let count = try store.importRules(from: data)
            store.showToast("成功导入 \(count) 条规则")
        } catch {
            store.showToast(error.localizedDescription)
        }
    }

    private func importFromRemoteURL() {
        let trimmed = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else {
            store.showToast("无效的链接地址")
            return
        }
        isImportingFromURL = true
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                let count = try store.importRules(from: data)
                isImportingFromURL = false
                showImportURL = false
                urlInput = ""
                store.showToast("成功从网络导入 \(count) 条规则")
            } catch {
                isImportingFromURL = false
                store.showToast("导入失败：\(error.localizedDescription)")
            }
        }
    }
}

struct RuleEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var rule: RuleSource
    var onSave: (RuleSource) -> Void

    @State private var testKeyword: String = "alice"
    @State private var testOutput: String = ""
    @State private var isTesting: Bool = false

    init(rule: RuleSource, onSave: @escaping (RuleSource) -> Void) {
        _rule = State(initialValue: rule)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("规则名称", text: $rule.name)
                    TextField("分组", text: $rule.group)
                    Picker("类型", selection: $rule.mediaType) {
                        ForEach(MediaType.allCases) { t in
                            Text(t.displayName).tag(t)
                        }
                    }
                    TextField("Base URL", text: $rule.baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Toggle("启用该规则", isOn: $rule.enabled)
                }

                Section("搜索规则 (用 {{key}} 代表关键词)") {
                    TextField("搜索 URL", text: $rule.searchURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("列表选择器 (CSS 或 $.path)", text: $rule.searchRule.listSelector)
                        .textInputAutocapitalization(.never)
                    TextField("标题选择器", text: $rule.searchRule.titleSelector)
                        .textInputAutocapitalization(.never)
                    TextField("链接选择器", text: $rule.searchRule.bookURLSelector)
                        .textInputAutocapitalization(.never)
                    TextField("封面选择器 (可选)", text: Binding(
                        get: { rule.searchRule.coverSelector ?? "" },
                        set: { rule.searchRule.coverSelector = $0.isEmpty ? nil : $0 }
                    ))
                    .textInputAutocapitalization(.never)
                }

                Section("目录规则") {
                    TextField("章节列表选择器", text: $rule.tocRule.listSelector)
                        .textInputAutocapitalization(.never)
                    TextField("章节标题选择器", text: $rule.tocRule.titleSelector)
                        .textInputAutocapitalization(.never)
                    TextField("章节链接选择器", text: $rule.tocRule.chapterURLSelector)
                        .textInputAutocapitalization(.never)
                    Toggle("倒序排列目录", isOn: Binding(
                        get: { rule.tocRule.reverseOrder ?? false },
                        set: { rule.tocRule.reverseOrder = $0 }
                    ))
                }

                Section("正文 / 漫画图片规则") {
                    TextField("内容选择器 (小说正文 / 漫画 img@src)", text: $rule.contentRule.contentSelector)
                        .textInputAutocapitalization(.never)
                    TextField("净化正则 (可选)", text: Binding(
                        get: { rule.contentRule.replaceRegex ?? "" },
                        set: { rule.contentRule.replaceRegex = $0.isEmpty ? nil : $0 }
                    ))
                    .textInputAutocapitalization(.never)
                }

                Section("在线测试搜索") {
                    HStack {
                        TextField("测试关键词", text: $testKeyword)
                        Button("测试") {
                            runTest()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isTesting)
                    }
                    if isTesting {
                        ProgressView("请求中...")
                    } else if !testOutput.isEmpty {
                        Text(testOutput)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("编辑规则")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        onSave(rule)
                        dismiss()
                    }
                }
            }
        }
    }

    private func runTest() {
        isTesting = true
        testOutput = ""
        Task {
            do {
                let list = try await RuleEngine.shared.search(keyword: testKeyword, using: rule)
                isTesting = false
                if list.isEmpty {
                    testOutput = "请求成功，但解析到 0 条结果。请检查列表选择器。"
                } else {
                    let preview = list.prefix(5).map { "• \($0.title) (\($0.author))" }.joined(separator: "\n")
                    testOutput = "成功解析 \(list.count) 条结果：\n\(preview)"
                }
            } catch {
                isTesting = false
                testOutput = "测试失败：\(error.localizedDescription)"
            }
        }
    }
}
