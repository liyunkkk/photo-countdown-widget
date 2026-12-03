# Love Time｜照片纪念日小组件

自用照片纪念日小组件，支持正计时／倒计时、语录和 2×2／2×4 桌面布局。无 Xcode 开发：在 iPhone 的 Minis (iSH) 上编辑，GitHub Actions macOS runner 云端编译，TrollStore 安装。

## 结构

```
photo-widget/
├── project.yml                        # XcodeGen 工程定义
├── App/                               # 主 App（SwiftUI：选图 / 标题 / 目标时间）
│   ├── PhotoWidgetApp.swift
│   ├── ContentView.swift
│   └── Info.plist                     # xcodegen 生成
├── Widget/                            # WidgetKit 扩展（SwiftUI 渲染，Swift 专用）
│   ├── PhotoCountdownWidget.swift
│   └── Info.plist
├── Shared/
│   └── WidgetStore.swift              # App Group 数据共享（配置 + 照片文件）
└── .github/workflows/build.yml        # Actions 编译 → 上传 IPA artifact
```

## 开发流程（全在手机上）

1. 改代码（Minis iSH）
2. `git push` → Actions 自动编译（约 2~4 分钟）
3. 下载 artifact → ldid 伪签（App Group entitlements）→ TrollStore 导入安装

## 使用

装好后打开 App，分别为 2×2 和 2×4 设置计时方式（正计时／倒计时）、日期、标题、语录和照片，然后保存并刷新小组件。桌面长按空白处 → 添加小组件 → 搜索「Love Time」。组件每次时间线更新时重新计算计时，并从语录列表中按时间段轮换。

## 数据

- 配置：App Group `group.com.qingxu.photowidget` 的 UserDefaults（item.small / item.medium）
- 照片：App Group 容器内 photo.small.img / photo.medium.img
