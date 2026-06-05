# MemoFlow Android-Only 优化 + Tag Sync 修复 — 实施方案

> 决策：放弃 Windows/macOS/Linux/Web 支持，专注 Android 客户端开发。
> 所有变更通过 AaronHu13/memoflow fork 提交 PR 到 hzc073/memoflow。

---

## Phase 0: Tag Sync Bug Fix（优先级最高）

### 问题描述

同步 Memos 服务端内容时，memo 正文能正常同步，但 **标签（tags）丢失**。

### 根因分析

| 文件 | 位置 | 问题 |
|------|------|------|
| `lib/data/api/server_route_adapter.dart` | `_resolveV025Plus()` line 156 | `requiresMemoFullView: false` |
| `lib/data/api/memos_api/memos_api_memos.dart` | line 186 | 仅当 `requiresMemoFullView=true` 时发送 `view=MEMO_VIEW_FULL` |
| `lib/data/models/memo.dart` | line 59 | `tags: _parseStringList(json['tags'])` — JSON 中无 tags 字段时返回空列表 |
| `lib/state/memos/memos_remote_sync_state_sync.part.dart` | line 463 | `_mergeTags(memo.tags, memo.content)` — memo.tags 为空导致标签丢失 |

**因果链：**
1. v0.25+ 的 `requiresMemoFullView` 被设为 `false`
2. `listMemos` API 调用不带 `view=MEMO_VIEW_FULL` 参数
3. 服务器返回 JSON 不包含 `tags` 字段
4. `Memo.fromJson()` 解析出空 tags 列表
5. sync 写入数据库时用空列表覆盖了已有标签

### 修复方案

```dart
// lib/data/api/server_route_adapter.dart — _resolveV025Plus()
static MemosRouteAdapter _resolveV025Plus({
  required MemosServerApiProfile profile,
  required MemosVersionNumber? parsedVersion,
}) {
  // v0.28+ 需要 MEMO_VIEW_FULL 才能获取 tags
  final requiresFullView =
      parsedVersion != null && parsedVersion.minor >= 28;

  // ... currentUserRoutes 保持不变 ...

  return MemosRouteAdapter(
    profile: profile,
    currentUserRoutes: currentUserRoutes,
    requiresMemoFullView: requiresFullView,  // 原为 false
    usesLegacyRowStatusFilterInListMemos: false,
    sendsStateInListMemos: true,
  );
}
```

### 验证方式

1. 在服务端创建带标签的 memo
2. 客户端触发同步
3. 确认本地数据库中 memo 的 tags 不为空

### PR 信息

- 分支: `fix/tag-sync`
- 改动量: 1 file, ~5 lines
- 风险: 低（只增加了一个 query parameter，不影响已有逻辑）

---

## Phase 1: 移除桌面依赖

### pubspec.yaml 移除以下包

```yaml
# 桌面窗口管理
window_manager: ^0.5.1
desktop_multi_window: ^0.2.1
hotkey_manager: ^0.2.3
tray_manager: ^0.5.1
local_notifier: ^0.1.6

# 桌面平台插件
camera_windows: ^0.2.6+4
webview_windows: ^0.4.0
sqflite_common_ffi: ^2.3.6

# Media Kit 全家桶（仅 Windows 使用）
media_kit: ^1.2.6
media_kit_video: ^2.0.1
just_audio_media_kit: ^2.1.0
video_player_media_kit: ^2.0.0
media_kit_libs_windows_video: ^1.0.11
```

### 同步操作

- 运行 `flutter pub get` 更新 pubspec.lock
- 移除 `windows/` 目录（整个平台目录）
- 确认 Android build 正常通过

### PR 信息

- 分支: `refactor/remove-desktop-deps`
- 改动量: pubspec.yaml + pubspec.lock + 删除 windows/ 目录
- 风险: 中（需确认没有 Android 代码间接引用这些包）
- 预计收益: APK -30MB+, 构建时间 -30%

---

## Phase 2: 删除桌面模块代码

### 删除整个目录

| 目录 | 文件数 | 行数 | 功能 |
|------|--------|------|------|
| `lib/application/desktop/` | 9 | 2,961 | 窗口管理、托盘、多窗口协调、单实例 |
| `lib/features/desktop/` | 3 | 2,555 | 快速输入窗口 UI |
| `lib/features/home/desktop/` | — | 1,555 | Windows 任务栏/托盘集成 |

### 删除单文件

| 文件 | 行数 | 功能 |
|------|------|------|
| `lib/core/desktop_window_controls.dart` | 152 | Windows 窗口标题栏按钮 |
| `lib/core/windows_adaptive_surface.dart` | 241 | Windows 对话框系统 |
| `lib/core/desktop_runtime_role.dart` | — | 运行时角色枚举 |
| `lib/core/desktop_quick_input_channel.dart` | — | 快速输入 IPC |
| `lib/core/desktop_db_write_channel.dart` | — | 数据库写入 IPC |
| `lib/core/desktop_sync_channel.dart` | — | 同步 IPC |
| `lib/data/repositories/windows_locked_secure_storage.dart` | 352 | Windows 多进程安全存储锁 |
| `lib/data/db/desktop_db_write_gateway.dart` | 196 | 桌面多窗口 DB 同步网关 |
| `lib/features/settings/desktop_shortcuts_settings_screen.dart` | — | 键盘快捷键设置 |
| `lib/features/settings/desktop_general_settings_screen.dart` | — | 桌面通用设置 |
| `lib/features/settings/windows_related_settings_screen.dart` | — | Windows 专属设置 |
| `lib/features/memos/windows_camera_capture_screen.dart` | — | Windows 相机捕获 |

### 注意事项

- 删除文件后需要修复所有 import 引用
- 删除 export/barrel 文件中的导出
- 移除 Provider 注册中的桌面 Provider

### PR 信息

- 分支: `refactor/remove-desktop-code`
- 改动量: -20+ files, -7,500+ lines
- 风险: 中高（需确保移除后编译通过、测试通过）

---

## Phase 3: 简化入口文件 (main.dart & app.dart)

### main.dart 清理

删除以下代码段：

| 行范围 | 功能 | 操作 |
|--------|------|------|
| 46-56 | `_initializeDesktopDatabaseFactory()` | 删除（Android 用默认 sqflite） |
| 64-104 | `_cleanupStaleMediaKitDebugFiles()` | 删除（无 MediaKit） |
| 112-116 | `VideoPlayerMediaKit/JustAudioMediaKit.ensureInitialized()` | 删除 |
| 129-140 | Windows 单实例协调 | 删除 |
| 144-194 | 桌面窗口启动路径（quick input / settings window） | 删除 |
| 195-208 | Windows window manager 初始化 | 删除 |
| 209-213 | Tray controller 初始化 | 删除 |

保留：
- Android photo picker 配置 (lines 33-44)
- 正常的 app 启动路径

### app.dart 清理

- 移除 `DesktopWindowResizeFrame` wrapper
- 移除子窗口 blur/overlay 逻辑
- 移除 Window ID 路由
- 简化 builder 回调

### PR 信息

- 分支: `refactor/simplify-entry-points`
- 改动量: 2 files, -150~200 lines
- 风险: 中（入口文件改动需仔细测试启动流程）

---

## Phase 4: 清理平台判断代码

### 范围

全局搜索并简化 70+ 文件中的平台分支：

```dart
// 删除这类分支：
if (Platform.isWindows) { ... }
if (Platform.isMacOS) { ... }
if (Platform.isLinux) { ... }
if (defaultTargetPlatform == TargetPlatform.windows) { ... }

// 保留：
if (Platform.isAndroid) { ... }  // 保留 Android 特定逻辑
```

### 重点文件

| 文件 | 改动内容 |
|------|---------|
| `lib/core/video_thumbnail_cache.dart` | 移除 media_kit 桌面分支，仅保留 video_thumbnail 移动端逻辑 |
| `lib/core/system_fonts.dart` | 移除桌面字体加载 |
| `lib/features/memos/gallery_attachment_picker.dart` | 简化为 Android-only 逻辑 |
| `lib/features/settings/export_*.dart` | 移除桌面导出路径 |
| `lib/state/system/session_provider.dart` | 移除桌面 runtime role |
| `lib/data/db/app_database.dart` | busy_timeout 统一、singleInstance 改 true |

### PR 信息

- 分支: `refactor/remove-platform-conditionals`
- 改动量: 70 files, 每文件小改动（5-20 lines）
- 风险: 中（量多但每处改动简单，需全量编译验证）

---

## Phase 5: 数据库与性能优化

### 5.1 添加索引

在 `lib/data/db/app_database.dart` 的 migration 中增加：

```sql
CREATE INDEX IF NOT EXISTS idx_memo_create_time ON memo(create_time DESC);
CREATE INDEX IF NOT EXISTS idx_memo_display_time ON memo(display_time DESC);
CREATE INDEX IF NOT EXISTS idx_attachment_memo_uid ON attachment(memo_uid);
```

需要递增 database version（当前 v32 → v33）。

### 5.2 DB singleInstance 改为 true

```dart
// app_database.dart
// Before:
openDatabase(..., singleInstance: false)
// After:
openDatabase(..., singleInstance: true)
```

原因：`singleInstance: false` 是为桌面多窗口设计的，Android 单进程不需要。
收益：减少 10-20MB 内存。

### 5.3 Stats cache 按需重建

```dart
// 原逻辑：每次打开数据库都 rebuildStatsCache()
// 优化为：仅当 schema 版本变更 或 超过 24 小时 时重建
```

### 5.4 VideoThumbnailCache 加 LRU 上限

```dart
// 原逻辑：static final Map<String, Uint8List> _memoryCache（无限增长）
// 优化为：LinkedHashMap + 50MB 总量上限，超出时驱逐最旧条目
// 额外：app 进后台时清空缓存
```

### PR 信息

- 分支: `perf/database-optimization`
- 改动量: 3-5 files
- 风险: 低-中（数据库 migration 需测试升级路径）

---

## Phase 6: APK 体积 & 启动优化

### 6.1 AI Provider 图片优化

- 将 `assets/ai_providers/` 中 85 张图片全部转为 WebP
- 预计节省 300-400KB
- 可考虑后续改为网络加载 + 本地缓存

### 6.2 补全 ProGuard Rules

```proguard
# AI Provider models
-keep class * implements com.google.gson.TypeAdapter { *; }
-keep class * implements com.google.gson.TypeAdapterFactory { *; }

# Flutter Plugins
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Widget Providers
-keep class com.memoflow.hzc073.widgets.** { *; }
-keep class com.memoflow.hzc073.audio.** { *; }

# Type preservation
-keepattributes Signature,*Annotation*,InnerClasses,EnclosingMethod
```

### 6.3 移除多余权限

```xml
<!-- 删除：未使用 -->
<uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE" />

<!-- 改为按需请求：仅在用户开启云同步时才申请 -->
<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />
```

### 6.4 AI 模块延迟初始化

```dart
// 原逻辑：启动时加载 AI provider data + 初始化 AI service
// 优化为：lazy init，用户首次进入 AI 功能时才加载
// 收益：冷启动 -100~150ms
```

### PR 信息

- 分支: `perf/apk-startup-optimization`
- 改动量: 5-10 files
- 风险: 低（主要是资源优化和延迟加载）

---

## 执行总览

| Phase | 分支 | 改动量 | 风险 | 预计收益 |
|-------|------|--------|------|---------|
| 0 | `fix/tag-sync` | 1 file, ~5 lines | 低 | 修复标签同步 |
| 1 | `refactor/remove-desktop-deps` | pubspec + lock + windows/ | 中 | APK -30MB, 构建 -30% |
| 2 | `refactor/remove-desktop-code` | -20+ files, -7500 lines | 中高 | 代码量 -20% |
| 3 | `refactor/simplify-entry-points` | 2 files, -200 lines | 中 | 启动逻辑简化 |
| 4 | `refactor/remove-platform-conditionals` | 70 files, small | 中 | 维护成本降低 |
| 5 | `perf/database-optimization` | 3-5 files | 低-中 | 查询 +30%, 内存 -20MB |
| 6 | `perf/apk-startup-optimization` | 5-10 files | 低 | 冷启动 -300ms, APK -1MB |

### 依赖关系

```
Phase 0 (独立，可最先执行)
Phase 1 → Phase 2 → Phase 3 → Phase 4 (串行依赖)
Phase 5 (独立)
Phase 6 (独立，但建议在 Phase 4 之后)
```

### Git 工作流

```bash
# 每个 Phase：
git checkout main
git checkout -b <branch-name>
# ... 实施改动 ...
git -c user.email="AaronHu13@users.noreply.github.com" -c user.name="Fan Hu" commit -m "<message>"
git push -u fork <branch-name>
# 在 GitHub 上从 AaronHu13/memoflow 向 hzc073/memoflow 发起 PR
```

---

## 预期最终效果

| 指标 | 优化前 | 优化后 | 改善 |
|------|--------|--------|------|
| 标签同步 | 丢失 | 正常 | 功能修复 |
| 代码行数 | 790 files | ~700 files | -11% |
| 桌面代码 | 7,500+ lines | 0 | -100% |
| 依赖包数 | 114 | ~100 | -12% |
| APK 体积 | ~80MB | ~50MB | -37% |
| 冷启动时间 | ~800ms | ~500ms | -37% |
| 内存峰值 | ~150MB | ~110MB | -27% |
| 构建时间 | ~4min | ~2.5min | -37% |
