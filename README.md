<div align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Linda教务图标" />
  <h1>Linda教务</h1>
  <p><strong>东北林业大学教务系统学生端 iOS 客户端</strong><br/>原 NEFUJw iOS · 仓库名 NEFUJw-iOS</p>
  <p>
    <a href="https://github.com/maobuku0010-hub/NEFUJw-iOS/actions/workflows/build-ipa.yml"><img src="https://github.com/maobuku0010-hub/NEFUJw-iOS/actions/workflows/build-ipa.yml/badge.svg" alt="Build unsigned IPA" /></a>
    <a href="https://github.com/maobuku0010-hub/NEFUJw-iOS/releases/latest"><img src="https://img.shields.io/github/v/release/maobuku0010-hub/NEFUJw-iOS?label=release" alt="Latest release" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/github/license/maobuku0010-hub/NEFUJw-iOS" alt="MIT License" /></a>
    <img src="https://img.shields.io/badge/iOS-16%2B-blue" alt="iOS 16+" />
    <img src="https://img.shields.io/badge/Swift-SwiftUI-orange" alt="SwiftUI" />
  </p>
  <p>
    <a href="https://maobuku0010-hub.github.io/NEFUJw-iOS/">在线安装页（推荐）</a>
    ·
    <a href="https://github.com/maobuku0010-hub/NEFUJw-iOS/releases/latest">下载最新版</a>
    ·
    <a href="新手教程.md">新手安装与自签教程</a>
    ·
    <a href="https://github.com/maobuku0010-hub/NEFUJw-iOS">GitHub 仓库</a>
    ·
    <a href="LICENSE">MIT 许可证</a>
  </p>
</div>

> 本项目是第三方个人开发的开源学习交流作品，与东北林业大学及教务系统官方无隶属关系。请遵守学校教务系统的使用规定，按“现状”使用，风险自负。

## 简介

**Linda教务**（应用显示名；仓库名仍为 `NEFUJw-iOS`，Bundle ID 保持 `com.example.nefujw` 不变）是一个用 SwiftUI 编写的东北林业大学教务系统学生端 iOS 客户端。项目把学生门户中可见的查看、查询、下载、统计类功能尽量做成原生手机界面，选课、报名、申请、提交等写入操作以及完整网页版入口交给系统默认浏览器处理。

当前版本：**v1.5.1（build 10）**（见 [Releases](https://github.com/maobuku0010-hub/NEFUJw-iOS/releases)）。

- **开源**：本仓库已公开，原创 SwiftUI 代码采用 [MIT 许可证](LICENSE)；第三方参考部分见文末说明。
- **更名与图标**：应用显示名由“林大教务”改为 **Linda教务**，启用新的 LD 绿色图标。
- **应用内检查更新**：设置页可直接检查 GitHub Releases，新版本可跳转发布页或下载未签名 IPA。
- **教务入口回退**：支持 自动 / 直连 / WebVPN；自动模式优先直连，直连 HTTPS 不可用时自动切到 WebVPN。
- **课表升级**：左右滑动切周、月/年课节视图，以及按科目的“本日/本周/本月/本学期”课程进度条。
- **考试提醒**：默认隐藏已考完的考试，并在顶部重点提醒下一场考试。

## 主要功能

### 教务门户全部功能

- “工具 → 全部教务功能”按门户 7 大类汇总全部菜单。
- **原生查看/查询类**：
  - 个人课表、研究生课表、考试安排、过程成绩、课程成绩、教学执行计划
  - 官方培养方案 PDF 列表与预览、学籍卡片（官方 PDF）、选课结果（选课/退课日志）
  - 开课课程信息（高级筛选、专业搜索、分页）、教室使用情况（联动筛选与占用矩阵）
  - 各类课表查询（按行政班级/教师/教室/课程/学生/专业，以及按时间核心条件）
  - 学业完成情况、毕业情况、学生补考查询（只读）
- **写入操作使用系统默认浏览器**：学生选课中心、指导导师选择、普通话报名、成绩认定申请、重修报名选课、创新学分申报、实验预约管理、辅修报名管理、成绩提交管理、交流成绩替换、微专业报名管理、修改密码等。
- **完整网页版入口**使用系统默认浏览器打开；登录状态由浏览器自行维护。
- 门户中的“通知公告”当前为教务系统未开放状态。
- “各类课表查询”中的院系、专业、教室等**按时间高级筛选**保留旧版网页版入口；按班级/教师/教室/课程/学生/专业六类与按时间核心查询为原生。
- 所有 PDF 预览（官方培养方案、学籍卡片、培养方案生成 PDF）均支持分享/导出至“文件”等位置。

### 课表

- 周视图展示课程、节次、教室、教师、周次；自动定位当前周，支持切换学期、校区。
- **左右滑动课表可切换上一周/下一周**；仍保留周次菜单与“本周”快捷按钮。
- **周 / 月 / 年 / 进度** 四种课表视图：
  - **月**：月历总览每个日期的课程标记，点击日期可跳到该周；下方列出本月全部课节。
  - **年**：按 12 个月汇总课节数、课程门数和当月完成进度；点击月份进入该月。
  - **进度**：按科目展示本日、本周、本月、本学期的课程完成进度。
- 进度按**已完成小节数 / 总小节数**计算，正在上的课不会提前算完成；本日/本周/本月按系统实际日期、本学期按所选学期统计，考试不计入课程进度。每 60 秒自动刷新一次。
- 本地新增、编辑、删除课程，一键恢复教务原始课表；缓存在离线时仍可使用。
- 可将考试安排叠加进课表（可在设置中关闭）；可导出教务课表 xls 并分享。

### 考试与成绩

- 考试安排支持学期、考试类别筛选，分页采集全部结果。
- **默认隐藏已考完的考试**；可通过筛选栏的“显示已考完（N）”查看历史考试。
- **下一场考试重点提醒**：页面顶部展示下一场/正在进行中的考试卡片，包含课程、时间、地点、座位号、倒计时和写入系统日历按钮；列表中的下一场也会标记。
- 支持将单场考试写入系统日历（含提前提醒）。
- 过程成绩、课程成绩支持筛选、分页、统计与课程卡片；课程成绩详情目前仍在应用内网页中展示。
- 课程成绩、培养方案等筛选条件会立即触发查询，空结果有明确空状态。

### 工具与其他原生查询

- 开课课程信息查询：高级筛选、专业搜索、100 条/页分页。
- 教室使用情况：按周次或日期、校区/功能区/教学楼/教室等联动筛选，原生占用矩阵，支持教室搜索、仅看全时段空闲和分页。
- 学业完成情况：学分总览、公选课要求、各课程性质明细。
- 毕业情况查询；已考完考试可在考试页统一隐藏，毕业打印申请表仍走系统浏览器。
- 学生补考查询：原生只读列表；报名/取消报名在系统浏览器完成；若教务接口返回整页 HTML，会明确提示并提供浏览器入口。
- 官方培养方案 PDF 列表、在线预览与导出；学籍卡片 PDF 预览与导出。
- 选课结果查询：选课/退课日志与学期切换。

### 账号、设置与更新检查

- 多账号 Keychain 保存（ThisDeviceOnly）、默认账号切换、启动自动登录、会话失效重登。
- **教务入口**：设置 → 教务入口可选 **自动 / 直连 / WebVPN**。自动模式先探测直连 HTTPS，失败时切换到 WebVPN；WebVPN 通过「应用内登录」完成学校统一身份认证（含图形验证码，可勾选“7天免登录”），之后应用内页面与接口均走 WebVPN 代理域名。WebVPN 因验证码无法静默自动登录。
- 6 种主题色；自动登录、考试加入课表、选课辅助总开关、开发者模式、清除缓存、恢复原始课表等设置。
- **检查更新**：设置 → 项目信息 → 检查更新。应用会读取本仓库最新的 GitHub Release：
  - 当前版本与最新 Release tag 比较；有更新时展示更新说明、发布页链接及未签名 IPA 下载链接。
  - 未签名 IPA 不会自动安装，需要自行签名后覆盖安装。
  - 检查更新仅访问 GitHub API 获取公开版本信息，不上传任何个人或教务数据。
- 更新检查依赖 GitHub 网络；若 API 受限、尚未发布 Release 或网络不可用，会显示原因并支持重试。

## 下载与安装

> **普通用户不需要 GitHub 账号，也不需要 Fork、上传仓库、运行 Actions 或自行编译。** 打开 [在线安装页](https://maobuku0010-hub.github.io/NEFUJw-iOS/) 点“下载未签名 IPA”，或直接下载 Release 中的 `NEFUJw-unsigned.ipa`，再按 [新手教程.md](新手教程.md) 用 iLoader 等工具自签安装即可。

### 方式一：官网在线安装页 / Releases 下载（推荐）

1. 打开 [在线安装页](https://maobuku0010-hub.github.io/NEFUJw-iOS/) 点“下载未签名 IPA”；或打开 [最新 Release](https://github.com/maobuku0010-hub/NEFUJw-iOS/releases/latest) 下载 `NEFUJw-unsigned.ipa`（未签名）。
2. 确认下载的是 `NEFUJw-unsigned.ipa`，不是源码包。
3. 使用 iLoader、AltStore、Sideloadly 等工具自签安装；具体步骤见 [新手教程.md](新手教程.md)。
4. 应用显示名为 **Linda教务**，桌面图标为绿色 LD 图标。

> IPA 为未签名包，iOS 不会直接安装；自签工具及证书需自行准备。覆盖安装同 Bundle ID 通常保留数据，但请仍以备份/谨慎操作为准。

### 方式二：GitHub Actions 构建产物（仅开发者/维护者）

每次推送 `main` 或手动运行 **Build unsigned IPA** 工作流都会生成未签名 IPA。可在对应 Actions 运行的 Artifacts 中下载 `NEFUJw-unsigned-ipa`。

正式发布以 Releases 为准；应用内“检查更新”也只读取 Releases。

## 从源码构建

环境：macOS + Xcode（支持 iOS 16+ 的版本）+ XcodeGen。

```bash
brew install xcodegen
xcodegen generate
open NEFUJw.xcodeproj
```

在 Xcode 中选择开发团队与真机运行；命令行无签名构建可参考 CI：

```bash
xcodebuild -project NEFUJw.xcodeproj -scheme NEFUJw \
  -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build
```

`project.yml` 中不写死开发团队，`Info.plist` 由 XcodeGen 根据配置生成。CI 产物路径为 `Payload/NEFUJw.app`，最终打包为 `NEFUJw-unsigned.ipa`。

## 发布新版本（维护者）

1. 修改 [project.yml](project.yml) 中的版本号（`CFBundleShortVersionString` / `CFBundleVersion` / `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`）及本节 README 的版本说明。
2. 提交并推送到 `main`，等待构建通过。
3. 推送形如 `v1.5.1` 的 tag：
   ```bash
   git tag v1.5.1
   git push origin v1.5.1
   ```
   **Build unsigned IPA** 工作流会自动构建、生成/更新对应的 GitHub Release，并上传 `NEFUJw-unsigned.ipa`。
4. 应用内“检查更新”读取 `/releases/latest`；请以正式 Release（非草稿、非预发布）发布新版本。

也可以手动创建 Release 并上传 IPA；只要 tag 为 `vX.Y.Z` 且不是草稿/预发布，更新检查即可识别。

## 项目结构

```
NEFUJw-iOS/
├── NEFUJw/
│   ├── App.swift / AppModel*.swift / Models.swift
│   ├── WebSession.swift / Scripts.swift
│   ├── UpdateChecker.swift / UpdateCheckView.swift      # 应用内检查更新
│   ├── TimetableInsights.swift / TimetableOverviewViews.swift  # 月/年/进度
│   ├── ExamSchedule.swift                               # 考试排序、下一场、倒计时
│   ├── LegacyTimetable*.swift / LegacyTimeQuery*.swift  # 各类课表查询
│   ├── PortalFeatures.swift / ClassroomUsage*.swift / 其他 Portal 页面
│   ├── Views/                                           # 课表、考试、成绩、设置等页面
│   └── Assets.xcassets/AppIcon.appiconset/icon-1024.png
├── docs/icon.png                                        # README 用图标
├── .github/workflows/build-ipa.yml                      # 构建与 Release 工作流
├── LICENSE                                              # MIT
├── project.yml
├── 新手教程.md
└── README.md
```

## 技术路径与隐私

- 所有教务数据由应用内共享登录会话的 WKWebView 获取：原生页面使用教务页面自带的查询功能/接口，或读取已登录页面的 DOM；不绕过登录鉴权，也不使用抓包或越权参数。
- 选课、报名、申请、提交、修改密码等写入操作交给系统默认浏览器；原生查询只读取查询接口。
- 账号密码仅保存在本机 Keychain（ThisDeviceOnly），不上传服务器。
- 教务数据仅与教务系统及其 WebVPN 入口（`jwxt.nefu.edu.cn` / `jwxt-443.webvpn.nefu.edu.cn` / `webvpn.nefu.edu.cn`）通信；无统计、广告 SDK。
- 检查更新时仅访问 `api.github.com` 的公开 Release 信息，不上传任何账号、成绩或课表数据。
- 缓存在 App 私有目录；应用内仍保留“应用内登录”和“抢课助手选课页”两个 WebView 入口。
- 抢课助手默认关闭，开启前需同意免责声明；其运行依赖教务选课接口，请遵守学校规定并自行承担风险。

## 已知限制

- “各类课表查询”的按时间查询支持学期、时间模式、起止周、起止星期、起止节次、课程名称；院系、专业、教室、教学楼等高级筛选仍需通过页面内旧版网页版入口完成。
- 各类课表查询单次最多展示 1000 条结果；超出时页面会提示，可缩小查询条件或使用旧版网页版查看全部。
- 课程成绩的“成绩详情”目前仍是应用内网页，不是原生页面。
- “学生补考查询”的报名/取消报名依赖系统浏览器；当前教务补考列表接口可能返回整页 HTML，此时原生页会提示并保留浏览器入口。
- 毕业情况中的“打印学士学位申请表”走系统浏览器；“通知公告”由教务系统显示为暂未开放。
- 课表进度按已完成小节数与总小节数统计；“本日/本周/本月”使用设备当前日期，“本学期”使用当前所选学期。若查看非本学期课表，本日/本周/本月可能没有课程。
- 课表/考试/成绩等页面结构如遇教务改版，解析脚本可能需要适配；考试时间无法解析的条目不会参与“下一场”提醒，也不会被当作已考完隐藏。
- 桌面小组件、油猴脚本注入暂未提供；更新检查不自动下载/安装。
- 教务门户中部分旧版页面依赖历史表单结构；若学校系统调整，部分功能可能需要更新。
- WebVPN 线路通过学校统一身份认证登录，登录页包含图形验证码，因此无法自动填表登录；需要先在「应用内登录」手动完成一次（可勾选“7天免登录”）。浏览器/直连与 WebVPN 是两套会话，切换线路后需要重新登录。
- 教务系统直连服务恢复后，「自动」模式会优先使用直连并尝试原有自动登录；若学校登录方式已改为统一身份认证，请改用「应用内登录」。

## 开源许可与致谢

本项目原创的 SwiftUI 代码、文档与应用图标采用 [MIT 许可证](LICENSE) 发布，版权归 `maobuku0010-hub` 所有（2026）。

- 功能与页面结构思路参考安卓版 [kkkank/NEFUJwApp](https://github.com/kkkank/NEFUJwApp)；本工程为独立的 SwiftUI 实现，未复制其 Kotlin 代码。
- 抢课助手的页面注入脚本在安卓版实现基础上做了 iOS 适配。上游 `kkkank/NEFUJwApp` 仓库未声明许可证，**该部分权利归原作者所有，不在本项目 MIT 授权范围内**；如需再分发、修改或商用该部分，请先取得原项目作者许可。
- 应用图标由项目维护者提供；如涉及第三方素材，请以实际授权为准。
- 若你认为本项目中的任何内容侵犯了你的权利，请通过 GitHub Issue 联系，我们会及时处理。

欢迎提交 Issue 和 Pull Request；请勿在 Issue 中粘贴账号、密码、cookie、成绩或课表等个人数据。使用本项目即表示你理解并同意：本项目与学校无关，不提供任何明示或默示担保，使用产生的后果由使用者自行承担。

## 更新记录

### v1.5.1（教务入口 WebVPN 回退）

- 修复直连 `jwxt.nefu.edu.cn` HTTPS 不可用时应用无法连接到教务系统的问题。
- 新增「教务入口」设置：**自动 / 直连 / WebVPN**；自动模式优先直连，失败时自动切换到 WebVPN。
- WebVPN 使用学校的 `webvpn.nefu.edu.cn/go?...sso.jsp` 登录入口完成统一身份认证；教务页面与接口自动改用 `jwxt-443.webvpn.nefu.edu.cn` 代理域名。
- 登录失败时在课表页显示明确提示；从应用内登录返回设置后自动检测登录状态。
- 同步更新官网 FAQ 与新手教程。

### v1.5.0（Linda教务 · 开源与课表升级）

- 应用显示名改为 **Linda教务**，启用新应用图标；仓库公开并采用 MIT 许可证。
- 新增应用内检查更新：读取 GitHub Releases，展示更新说明与下载入口。
- 课表支持左右滑动切换周次；新增月课表、年课表总览。
- 新增按科目的本日/本周/本月/本学期课程进度条。
- 考试页默认隐藏已考完的考试，并在顶部重点提醒下一场考试（含倒计时，可写入系统日历）。
- 按时间课表查询原生页面；保留院系/专业/教室等高级筛选的旧版网页入口。
- 所有 PDF 预览支持导出/分享；官方培养方案 PDF 不再限制分享。
- 各类课表查询（按行政班级/教师/教室/课程/学生/专业）原生页面。
- 教室使用情况、开课课程信息、选课结果、研究生课表、学籍卡片、学业完成、毕业情况、补考查询等原生功能。

### v1.4.2

- 新增原生“各类课表查询”（按行政班级/教师/教室/课程/学生/专业）。

### v1.4.1

- 官方培养方案 PDF、学籍卡片 PDF、培养方案生成 PDF 统一支持导出/分享。

### v1.4.0

- 新增“全部教务功能”门户总览、官方培养方案预览、学籍卡片、选课结果、开课课程、研究生课表、教室使用情况、学业完成、毕业情况、补考查询等原生页面。
- “网页版教务系统”改为系统默认浏览器打开，新增应用内登录兜底与 PDF 预览。

更早版本（v1.1.0 / v1.2.0 / v1.3.0）的更新内容可通过仓库提交历史查看。
