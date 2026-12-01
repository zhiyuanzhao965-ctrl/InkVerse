import SwiftUI

struct CloudView: View {
    @Environment(LibraryStore.self) private var store

    @State private var showAddOPDS: Bool = false
    @State private var newOPDSName: String = ""
    @State private var newOPDSURL: String = ""
    @State private var newOPDSUser: String = ""
    @State private var newOPDSPass: String = ""

    @State private var isSyncing: Bool = false

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            List {
                // WebDAV Section
                Section {
                    TextField("服务器地址 (如 https://dav.jianguoyun.com/dav/)", text: $bindableStore.webDAVConfig.serverURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: store.webDAVConfig.serverURL) { _, _ in store.saveWebDAVConfig() }

                    TextField("用户名 / 邮箱", text: $bindableStore.webDAVConfig.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: store.webDAVConfig.username) { _, _ in store.saveWebDAVConfig() }

                    SecureField("应用密码 / 授权码", text: $bindableStore.webDAVConfig.password)
                        .onChange(of: store.webDAVConfig.password) { _, _ in store.saveWebDAVConfig() }

                    TextField("备份目录 (默认 /InkVerse)", text: $bindableStore.webDAVConfig.remoteDirectory)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: store.webDAVConfig.remoteDirectory) { _, _ in store.saveWebDAVConfig() }

                    NavigationLink {
                        WebDAVBrowserView(relativePath: "")
                    } label: {
                        Label("浏览 WebDAV 文件并导入书架", systemImage: "folder.fill")
                    }
                    .disabled(!store.webDAVConfig.isConfigured)

                    HStack {
                        Button {
                            backupToWebDAV()
                        } label: {
                            Label("备份进度与书源", systemImage: "icloud.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!store.webDAVConfig.isConfigured || isSyncing)

                        Button {
                            restoreFromWebDAV()
                        } label: {
                            Label("从云端恢复", systemImage: "icloud.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(!store.webDAVConfig.isConfigured || isSyncing)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("WebDAV 同步与网盘书库")
                } footer: {
                    Text("支持坚果云、Alist、Nextcloud、群晖 NAS 等标准 WebDAV 服务。可直接下载 TXT/EPUB/CBZ 到本地书架，或备份阅读进度与自定义书源。")
                }

                // OPDS Section
                Section {
                    if store.opdsServers.isEmpty {
                        Text("尚未添加 OPDS 书库（支持 Calibre-Web / Komga / Kavita / LANraragi）")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.opdsServers) { server in
                            NavigationLink {
                                OPDSBrowserView(server: server, feedURL: server.feedURL)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(server.name).font(.headline)
                                    Text(server.feedURL)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .onDelete { offsets in
                            store.opdsServers.remove(atOffsets: offsets)
                            store.saveOPDSServers()
                        }
                    }

                    Button {
                        showAddOPDS = true
                    } label: {
                        Label("添加 OPDS 书库", systemImage: "plus.circle.fill")
                    }
                } header: {
                    Text("OPDS 在线书库")
                }
            }
            .navigationTitle("云端")
            .overlay {
                if isSyncing {
                    ZStack {
                        Color.black.opacity(0.25).ignoresSafeArea()
                        ProgressView("正在同步 WebDAV...")
                            .padding(20)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .sheet(isPresented: $showAddOPDS) {
                addOPDSSheet
            }
        }
    }

    private var addOPDSSheet: some View {
        NavigationStack {
            Form {
                Section("服务器信息") {
                    TextField("名称 (如 我的 Komga 漫画库)", text: $newOPDSName)
                    TextField("OPDS Feed URL (如 https://.../opds/v1.2/catalog)", text: $newOPDSURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("认证（可选）") {
                    TextField("用户名", text: $newOPDSUser)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("密码", text: $newOPDSPass)
                }
            }
            .navigationTitle("添加 OPDS 书库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { showAddOPDS = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let server = OPDSServer(
                            name: newOPDSName.isEmpty ? "OPDS 书库" : newOPDSName,
                            feedURL: newOPDSURL.trimmingCharacters(in: .whitespacesAndNewlines),
                            username: newOPDSUser,
                            password: newOPDSPass
                        )
                        store.opdsServers.append(server)
                        store.saveOPDSServers()
                        newOPDSName = ""
                        newOPDSURL = ""
                        newOPDSUser = ""
                        newOPDSPass = ""
                        showAddOPDS = false
                    }
                    .disabled(newOPDSURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func backupToWebDAV() {
        isSyncing = true
        Task {
            do {
                let data = try store.createBackupData()
                let dir = store.webDAVConfig.remoteDirectory.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                let remotePath = dir.isEmpty ? "inkverse_backup.json" : "\(dir)/inkverse_backup.json"
                try await WebDAVService.shared.uploadData(
                    config: store.webDAVConfig,
                    remotePath: remotePath,
                    data: data
                )
                isSyncing = false
                store.showToast("已成功备份到 WebDAV")
            } catch {
                isSyncing = false
                store.showToast("备份失败：\(error.localizedDescription)")
            }
        }
    }

    private func restoreFromWebDAV() {
        isSyncing = true
        Task {
            do {
                let dir = store.webDAVConfig.remoteDirectory.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                let remotePath = dir.isEmpty ? "inkverse_backup.json" : "\(dir)/inkverse_backup.json"
                let data = try await WebDAVService.shared.downloadFile(
                    config: store.webDAVConfig,
                    remotePath: remotePath
                )
                try store.restoreFromBackupData(data)
                isSyncing = false
                store.showToast("已从 WebDAV 恢复进度与规则")
            } catch {
                isSyncing = false
                store.showToast("恢复失败：\(error.localizedDescription)")
            }
        }
    }
}
