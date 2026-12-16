# PadIsland — 专为 iPadOS 15 无根越狱打造的灵动岛插件

**PadIsland** 是一款专为 **iPadOS 15.x 无根越狱（Rootless，如 Dopamine / palera1n）** 设计的开源媒体灵动岛插件（Theos Tweak）。针对 iPad 大屏横竖屏体验定制，丝滑弹簧动画、低功耗波形、零依赖系统设置面板，支持 GitHub Actions 一键云端编译出 `.deb`。

---

## 核心功能

- **多态弹簧灵动岛（iPad 横竖屏原生自适应）**
  - **隐藏态**：无媒体播放时自动优雅收起，不遮挡顶部内容。
  - **待机微胶囊（可选）**：关闭自动隐藏后，顶部展示极简黑色时钟微胶囊，轻点即可快捷续播。
  - **紧凑播放态**：左侧圆角专辑封面 + 中间当前曲目名 + 右侧 5 柱彩色动态声波。
  - **展开控制卡片**：大尺寸封面（点击直达播放器 App）、曲目/歌手信息、**可点击/拖拽调节的胶囊进度条**、上一首 / 播放暂停 / 下一首实体缩放手感按钮。
- **封面自动取色**
  - 在后台串行线程从专辑封面提取高饱和亮色，让声波与进度条在纯黑灵动岛上清晰通透。
- **不阻塞任何底层触控**
  - 非展开状态完全触摸透传；展开状态点击外部任意区域或向上轻扫立即收起，不误触底部 App。
- **无第三方依赖的中文设置面板**
  - 安装后自动出现在系统「设置 → PadIsland 灵动岛」。
  - 内置 **「预览 / 关闭演示卡片」**，未放歌也能随时调试竖屏/横屏顶部距离、水平偏移与整体缩放，**拖动滑块实时生效，无需反复注销**。

---

## 云端一键编译出 `.deb`（Windows 用户零配置方案）

本工程已配置好 `.github/workflows/build.yml`，无需 Mac 也能免费编译出成品安装包：

1. 在 GitHub 上新建一个仓库（公开或私有均可，例如 `PadIsland`）。
2. 在本目录打开终端，推送代码到你的 GitHub 仓库：
   ```bash
   git init
   git add .
   git commit -m "Initial commit: PadIsland v1.0.0"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/PadIsland.git
   git push -u origin main
   ```
3. 打开 GitHub 仓库顶部的 **Actions** 页面，等待 `Build PadIsland (Rootless .deb)` 跑完（约 1~2 分钟变绿）。
4. 点进该次构建，在页面底部的 **Artifacts** 区域下载 **`PadIsland-rootless-deb`**，解压后即可得到 `.deb` 安装包！
   - 也可以推送一个版本标签（如 `git tag v1.0.0 && git push --tags`），GitHub 会自动把 `.deb` 发布到仓库的 **Releases** 页。

---

## iPad 安装方法（iPadOS 15.2 无根越狱）

1. 确保 Sileo / Zebra 中已安装 **PreferenceLoader**（Dopamine / palera1n 越狱源自带）。
2. 将编译好的 `com.padisland.tweak_1.0.0_iphoneos-arm64.deb` 通过隔空投送、本地局域网或 iCloud 传到 iPad。
3. 用 **Sileo**（推荐）或 **Filza** 打开 `.deb` 安装，完成后注销桌面（Respring）。
4. 打开系统 **设置 → PadIsland 灵动岛**，点击 **「预览 / 关闭演示卡片」** 即可立刻体验并微调横竖屏位置！

---

## 项目结构

```text
PadIsland/
├── .github/workflows/build.yml   # GitHub Actions 云端自动编译与包结构验证
├── Makefile                      # 顶层 Theos 配置（Rootless + arm64/arm64e）
├── control                       # Debian 包元信息
├── PadIsland.plist               # 仅注入 SpringBoard 过滤器
├── src/
│   ├── Tweak.x                   # SpringBoard 入口 Hook 与锁屏状态监听
│   ├── PIPreferences.{h,m}       # CFPreferences 跨进程实时偏好管理
│   ├── PIMediaController.{h,m}   # MediaRemote 动态 dlopen/dlsym 媒体引擎
│   ├── PIImageColorExtractor.{h,m} # 后台专辑封面高饱和亮色提取器
│   ├── PIAudioWaveView.{h,m}     # CoreAnimation 5 柱低功耗动态声波
│   ├── PIIslandView.{h,m}        # 灵动岛四态 UI、拖拽进度条与手势
│   ├── PIIslandWindow.{h,m}      # 触摸透传顶层窗口与横竖屏自适应控制器
│   └── PIIslandManager.{h,m}     # 总控状态机、定时刷新与演示模式
└── PadIslandPrefs/               # 系统设置偏好面板（PreferenceBundle）
    ├── Makefile
    ├── entry.plist
    ├── PIRootListController.{h,m}
    └── Resources/
        ├── Info.plist
        ├── Root.plist
        └── icon*.png
```
