# KnowHub

个人学习知识库：把官方资料地址、自己的心得、以及知识点之间的联系放在一起，结构清晰地浏览和回顾。

- **平台**：Windows 11 + Android（同一套 Flutter 代码）
- **数据**：完全本地（SQLite + 图片附件），不联网、无账号
- **搬运**：导出 `.khub` 文件（数据库 + 图片打包），在另一台设备导入（合并或覆盖）

## 截图

![桌面列表](docs/screenshots/desktop-list.png)

![条目详情](docs/screenshots/desktop-detail.png)

![首次启动引导](docs/screenshots/welcome.png)

![入门教程](docs/screenshots/guide.png)

## 功能

- 领域 / 主题 / 条目三级浏览；未归类的条目自动进入「未分类」
- 每条知识点可挂多个官方资料链接、Markdown 心得/知识库、标签和图片
- 渲染后的代码块带「复制」按钮，无需进入编辑即可复制代码
- 桌面端编辑时，编辑区与预览区按比例同步滚动
- 心得/知识库里的 `[[条目标题]]` 自动建立双向关联（详情页显示「引用了 / 被引用」）
- 全库搜索（标题、心得、链接）
- 最近更新列表，便于主动回顾
- **入门教程**：首次启动时引导打开；之后可从侧栏「入门教程」或「设置与数据 → 帮助」再次查看
- 浅色 / 深色 / 跟随系统
- 导出 / 导入知识库，覆盖导入前自动备份

## 开发环境

- Flutter 3.50.3（stable）+ Dart 3.14
- Visual Studio 2026（“使用 C++ 的桌面开发”工作负载，Windows 构建）
- Android SDK 37（含 cmdline-tools、platform-tools、build-tools）
- JDK 21（`JAVA_HOME` 指向 JDK）

本机参考路径：

| 工具 | 路径 |
|------|------|
| Flutter | `E:\software\flutter` |
| Android SDK | `E:\Android\Sdk` |
| JDK | `C:\Program Files\Microsoft\jdk-21.0.13.103-hotspot` |

构建前先设置环境（Git Bash）：

```bash
export PATH="/e/software/flutter/bin:$PATH"
export ANDROID_HOME="E:/Android/Sdk"
export ANDROID_SDK_ROOT="E:/Android/Sdk"
export JAVA_HOME="C:/Program Files/Microsoft/jdk-21.0.13.103-hotspot"
```

## 构建

```bash
# 依赖
flutter pub get

# 数据层代码生成（修改 lib/src/data/database.dart 后执行）
dart run build_runner build

# 测试
flutter test

# Windows
flutter build windows --release
# 产物：build/windows/x64/runner/Release/knowhub.exe

# Android（侧载 APK）
flutter build apk --release
# 产物：build/app/outputs/flutter-apk/app-release.apk
```

> 网络说明：本机无法直连 GitHub 与 Gradle 官方下载站，因此做了几处镜像配置：
> `pubspec.yaml` 里的 `hooks.user_defines.sqlite3.url_pattern` 把 `package:sqlite3`
> 的预编译库下载指向 ghproxy（内容仍做 sha256 校验）；`android/gradle/wrapper/`
> 里的 `distributionUrl` 指向腾讯云 Gradle 镜像；`android/settings.gradle.kts` 与
> `android/build.gradle.kts` 把阿里云 Maven 仓库放在官方源之前（官方源保留兜底）。
> 本机还在 `~/.gradle/gradle.properties` 配置了 Gradle 走本机代理（Clash 7897），
> 因为 `plugins.gradle.org` 直连会挂起。如果你的网络能直连，可以还原这些配置。
>
> 构建 Android 时，如果 sqlite3 的预编译库下载报 5xx，先执行
> `export HTTPS_PROXY=http://127.0.0.1:7897`（以及 `HTTP_PROXY`）再重试：
> sqlite3 的下载钩子会读取代理环境变量。

应用图标由 `tool/generate_icons.py` 生成（Pillow），重新运行即可覆盖
Windows 的 `.ico` 和安卓各密度 `ic_launcher.png`。

## 安装 / 分发

构建产物在 `dist/`（由打包步骤复制）：

- `KnowHub-1.0.0-windows-x64.zip`：解压后直接运行 `knowhub.exe`；
  目标电脑需要已安装 Microsoft Visual C++ 运行库（大多数 Windows 11 已自带）。
- `KnowHub-1.0.0.apk`：传到安卓手机后允许“安装未知来源应用”并安装。
  当前使用调试签名，适合个人侧载，不适合上架应用商店。

两台设备之间用「设置与数据 → 导出知识库」生成 `.khub`，通过 USB / 网盘 /
聊天工具传到另一台设备，再在对方设备「导入知识库」。首次导入到手机时选
「合并导入」即可。

## 使用

1. 首次启动会预置五个领域：深度学习、OpenUSD、AI、Isaac Sim、计算机基础（可增删改名）。
2. 点「新建」只需填标题和领域；链接、心得、标签都可以以后再补。
3. 在心得工具栏点「插入引用」，可以关联其他知识点（存成 `[[标题]]`）。
4. 整理时在条目详情右上角菜单选「移动到主题」，或在编辑条目时选择主题；
   没整理的条目会一直留在「未分类」。
5. 「设置与数据」里可以导出 `.khub`，用 USB / 网盘 / 聊天工具传到手机或另一台电脑导入。
6. 教程正文是可编辑的 Markdown：`assets/guide/getting_started.md`（配图在 `assets/guide/`）。
   桌面端也可以带参数启动直接打开教程：`knowhub.exe --guide`。

## 数据位置

- Windows：`%APPDATA%\com.knowhub\knowhub\`（drift_flutter 的应用支持目录）
- Android：应用私有目录（无需存储权限）
- 图片附件：上述目录下的 `attachments/`
- 自动备份：上述目录下的 `backups/`

`.khub` 是 ZIP 文件，内含 `manifest.json`、`data.json` 和 `attachments/`，可以直接解压查看。

## 目录结构

```
lib/
  main.dart                     启动、主题模式、MaterialApp
  src/
    app_scope.dart              全局服务注入（仓储、备份、路径）
    core/references.dart        [[引用]] 解析与替换
    data/
      database.dart             Drift 表结构与数据库
      library_repository.dart   领域/主题/条目/标签/附件/引用的读写规则
      models.dart               界面用数据模型
    backup/
      backup_models.dart        .khub 的 JSON 数据结构
      merge_planner.dart        合并导入的纯函数规划（有单元测试）
      backup_service.dart       导出、合并导入、覆盖导入、自动备份
    ui/
      theme.dart                视觉主题
      home_shell.dart           桌面三栏 / 手机导航切换
      desktop_home.dart         桌面布局
      mobile_home.dart          手机布局、领域页
      sidebar.dart              领域/主题树
      entry_list_pane.dart      条目列表
      entry_detail_page.dart    条目详情（桌面面板 / 手机页面）
      entry_editor_page.dart    新建/编辑
      settings_page.dart        外观与数据导入导出
      widgets/                  通用组件
```

## 已知限制

- 导入合并按「最后修改时间」解决冲突；两台设备同时改同一条目时，较旧的一版会被覆盖。
- 标题不要求全库唯一；重名时 `[[标题]]` 无法解析，详情页会提示。
- v1 没有回收站界面（删除为软删除，数据仍保留在库中）。
- Android 与 Windows 界面分别为手机/桌面优化，未针对平板单独适配。
