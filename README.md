# 墨域 InkVerse — iOS 原生小说 & 漫画聚合阅读器

一款专为 iOS 自签用户打造的轻量原生 SwiftUI 小说 + 漫画聚合阅读 App，无需付费开发者特殊权限（无 iCloud/App Groups 依赖），可直接使用 **个人证书 / 轻松签 / 全能签 / 买签** 签名安装。

## 核心功能

- **统一书架**：网格 / 列表视图切换，按全部 / 小说 / 漫画 / 收藏筛选，支持从「文件」App、微信、隔空投送直接用 InkVerse 打开导入。
- **本地阅读引擎**：
  - **TXT 小说**：自动识别 UTF-8 / GB18030 (GBK) 编码，正则智能分章。
  - **EPUB 电子书**：原生解析 `container.xml` / `content.opf` / 封面与章节正文。
  - **CBZ / ZIP 漫画包**：自然文件名排序，支持单卷或多文件夹分话。
- **自定义书源 / 图源规则**：
  - 支持 HTML CSS 选择器（`SwiftSoup`）、属性提取（`@text` / `@html` / `@href` / `@src`）、正则替换（`##pattern##replacement`）及 JSON 接口（`$.data.list`）。
  - 支持 **网络订阅链接导入 / 剪贴板 JSON 导入 / 本地 JSON 导入**，并内置常见 **Legado（阅读）书源 JSON 兼容转换**。
  - 内置可视化规则编辑器与一键在线测试。
- **WebDAV & OPDS 云端书库**：
  - **WebDAV**（坚果云 / Alist / Nextcloud / NAS）：直接浏览并下载书籍到书架，支持一键备份 & 恢复阅读进度与自定义规则。
  - **OPDS 1.x**（Komga / Kavita / Calibre-Web / LANraragi）：浏览在线目录并一键下载导入。
- **沉浸式阅读器**：
  - 小说阅读器：纸白 / 羊皮纸 / 护眼绿 / 暗夜 4 种主题，字号、行距、边距、衬线体可调，自动记录进度。
  - 漫画阅读器：条漫竖滑 / 左到右翻页 / 右到左（日漫）模式，支持双指缩放、双击放大与自定义防盗链 `Referer` 请求头。

## 自动构建未签名 `.ipa`（GitHub Actions）

仓库已配置 `.github/workflows/build-ipa.yml`，推送代码到 `main` 分支或手动触发 `workflow_dispatch` 后：

1. GitHub Actions 的 `macos-15` Runner 会自动安装 `XcodeGen` 并生成 `InkVerse.xcodeproj`。
2. 自动拉取 `SwiftSoup` 与 `ZIPFoundation` 依赖并编译 Release 未签名包。
3. 在 Actions 运行结果的 **Artifacts** 中下载 `InkVerse-unsigned-ipa.zip`，解压得到 `InkVerse-unsigned.ipa`。
4. 将 `InkVerse-unsigned.ipa` 导入 **轻松签 / 全能签 / 个人证书签名工具**，修改或保留 Bundle ID 后签名安装即可。
