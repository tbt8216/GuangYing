# 光影（GuangYing）— iOS SwiftUI 修图 App

一款模仿 Lightroom Mobile / VSCO / 醒图交互体验的原生 iOS 修图应用，使用 **SwiftUI + Core Image + Vision + PhotosUI** 编写，最低支持 **iOS 16.0**，界面全中文、深色工作室风格、简洁好上手。

---

## 一、工程结构

```text
GuangYingStudio/
├── GuangYing.xcodeproj/
│   ├── project.pbxproj                         # Xcode 工程配置（iOS 16.0+，Swift 5）
│   └── xcshareddata/xcschemes/GuangYing.xcscheme
├── GuangYing/
│   ├── App/
│   │   ├── GuangYingApp.swift                  # App 入口，默认深色模式 + 暖金强调色
│   │   └── Info.plist                          # 中文显示名「光影」与相册读写权限描述
│   ├── Resources/Assets.xcassets/
│   │   ├── AccentColor.colorset                # 暖金主题色 (#F5B942)
│   │   ├── LaunchBackground.colorset           # 深曜石启动背景 (#0E0E10)
│   │   └── AppIcon.appiconset/AppIcon.png      # 1024×1024 无透明通道光圈图标
│   ├── Theme/
│   │   └── AppTheme.swift                      # 配色体系、圆角规范与触觉反馈封装
│   ├── Models/
│   │   ├── EditState.swift                     # 编辑状态模型（滤镜/调整/美颜/蒙版/裁剪/导出）
│   │   └── FilterPreset.swift                  # 4 大分组共 36 款滤镜配方定义
│   ├── Services/
│   │   ├── ColorCubeGenerator.swift            # 3D Color Cube LUT 生成器与 YCbCr 肤色蒙版
│   │   ├── ImageProcessor.swift                # Core Image 完整渲染管线（预览/缩略图/导出）
│   │   ├── SubjectMaskService.swift            # Vision 智能选主体服务（兼容 iOS 16 & 17+）
│   │   ├── FilterThumbnailService.swift        # 异步批量生成并缓存 36 款滤镜缩略图
│   │   └── PhotoExportService.swift            # 相册权限请求与原图/缩放 JPEG/PNG 写入
│   ├── ViewModels/
│   │   ├── EditorViewModel.swift               # 单图编辑状态、渲染防抖、撤销/重做栈
│   │   └── BatchEditorViewModel.swift          # 批量套滤镜预览与导出队列管理
│   └── Views/
│       ├── HomeView.swift                      # 首页：单图修图 & 批量套滤镜 PhotosPicker
│       ├── EditorView.swift                    # 主编辑器：顶栏、画布、工具面板、5 栏底 Tab
│       ├── BatchEditorView.swift               # 批量滤镜工作台：网格预览 + 一键导出
│       ├── Components/
│       │   ├── ImageCanvasView.swift           # 缩放/平移画布、按住对比原图、蒙版提示
│       │   ├── CropOverlayView.swift           # 可拖拽裁剪框、三分线、比例锁定、四角手柄
│       │   ├── PrecisionSlider.swift           # 双向居中/单向精密滑杆（磁吸归零+双击重置）
│       │   ├── StraightenDialView.swift        # -45° ~ +45° 刻度拉直拨盘
│       │   └── ExportSheetView.swift           # 导出设置弹窗（原图尺寸开关、格式、画质）
│       └── Panels/
│           ├── FilterPanelView.swift           # 分组标签 + 缩略图横滑条 + 强度滑杆
│           ├── AdjustPanelView.swift           # 10 项基础调整工具条与滑杆
│           ├── CropPanelView.swift             # 比例/旋转/翻转/拉直控制面板
│           ├── BeautyPanelView.swift           # 磨皮 / 美白双滑杆面板
│           └── MaskPanelView.swift             # 智能选主体、蒙版开关、主体/背景独立调整
├── scripts/
│   └── build_unsigned_ipa.sh                   # 本地命令行编译并打包未签名 .ipa 脚本
└── .github/workflows/
    └── build-ipa.yml                           # GitHub Actions 云端自动打包未签名 .ipa
```

---

## 二、核心功能实现说明

### 1. 相册选图与批量套滤镜
- 使用 iOS 16+ 原生 `PhotosUI` 的 `PhotosPicker`（无需申请完整相册读取权限即可安全选图）。
- 单图模式直接进入 `EditorView`；批量模式支持最多同时选择 20 张照片进入 `BatchEditorView`。
- 所有导入照片统一经过 `ImageProcessor.normalizeOrientation` 将 EXIF 方向归一化为 `.up`，避免裁剪、蒙版与导出坐标错位。
- 批量页面实时对所有网格缩略图并行渲染当前滤镜和强度，支持点击右上角勾选框剔除不想导出的照片，一键顺序渲染原图并写入相册。

### 2. 36 款分组滤镜 + 缩略图预览 + 强度调节
- 共设计 **4 大分组、36 款滤镜**（外加「原图」对比项）：
  - **胶片（9 款）**：瓜塔佩胶片、暖肤胶片、黑白胶片、复古褪色、富士青绿、柯达金黄、日系空气、拍立得、电影青橙
  - **风景（9 款）**：雪山通透、蓝天、森系、晚霞、蔚蓝海岸、秋日枫叶、高原日光、云雾冷灰、翡翠山谷
  - **人像（9 款）**：奶油肌、清透、港风、冷白皮、蜜桃粉、法式复古、柔光胶片、元气少女、高级灰
  - **夜景（9 款）**：霓虹街头、赛博、夜色、暖灯巷口、蓝调时刻、雨夜反光、东京暗夜、复古夜店、黑白夜影
- 每款滤镜通过 `FilterRecipe` 描述曝光、对比度、暗部提亮（褪色）、高光压制、中间调伽马、S 曲线、饱和度、自然饱和度、色温/色调、阴影/中间调/高光分离色调、通道增益、黑白混合、颗粒、暗角、锐化、柔光。
- `ColorCubeGenerator` 将配方编译为 **24×24×24 的 3D Color LUT** 并内存缓存，由 GPU 加速的 `CIColorCubeWithColorSpace` 单 pass 完成高质量调色。
- 滤镜强度通过 `CIDissolveTransition` 在原图与调色结果之间做 0%~100% 平滑插值。
- `FilterThumbnailService` 在后台工具线程基于 132×132 方图异步生成并缓存所有滤镜缩略图，滚动丝滑无卡顿。

### 3. 10 项基础调整滑杆
全部在 `ImageProcessor.applyBasicAdjustments` 中实现：
- **曝光**：`CIExposureAdjust`（-2.0 ~ +2.0 EV）
- **对比度 / 饱和度**：`CIColorControls`
- **高光 / 阴影**：`CIHighlightShadowAdjust` 配合 `CIToneCurve`（高光支持双向提亮和压暗）
- **色温 / 色调**：`CITemperatureAndTint`（精准白平衡偏移）
- **锐化**：`CISharpenLuminance`（半径按画面尺寸自适应）
- **颗粒**：`CIRandomGenerator` 转中性亮度胶片颗粒后 `CISoftLightBlendMode` 叠加（尺寸按分辨率缩放）
- **暗角**：`CIVignette`
- 配合自定义 `PrecisionSlider`，支持双向居中填充、0 点磁吸震动、双击数值重置单项。

### 4. 修图工具（裁剪 / 旋转 / 翻转 / 拉直）
- **裁剪比例**：自由、`1:1`、`3:4`、`9:16`、`16:9`。`CropOverlayView` 提供三分线参考网格、暗化蒙版、四角 L 型手柄及比例锁定缩放算法。
- **旋转 / 翻转**：支持 90° 左转/右转、水平/垂直翻转。
- **拉直（-45° ~ +45°）**：自定义刻度拨盘 `StraightenDialView`，并在 `ImageProcessor.applyGeometryTransforms` 中计算**最小内接矩形自动放大系数**，旋转拉直后绝不会出现黑角。

### 5. 人像美颜（磨皮 / 美白）
- 使用 `ColorCubeGenerator.skinMaskCube()` 构建基于 BT.601 **YCbCr 色度空间**的 3D 肤色概率蒙版，再经轻量高斯羽化消除边缘断层，无需额外 ML 模型文件、兼容 iOS 16+。
- **磨皮**：在肤色蒙版内叠加 `CINoiseReduction` 与自适应半径 `CIGaussianBlur`，保留五官与发丝清晰度。
- **美白**：在肤色蒙版内结合轻度曝光、中间调 `CIToneCurve` 提亮与冷调去黄白平衡，呈现自然清透感。

### 6. 一键智能选主体蒙版（iOS 16 & 17+ 双重兼容）
- `SubjectMaskService` 自动根据系统版本选择最优 Vision 管线：
  - **iOS 17.0+**：调用 `VNGenerateForegroundInstanceMaskRequest`（高精度前景主体分割，人像/宠物/美食/物体均适用）。
  - **iOS 16.x**：优先调用 `VNGeneratePersonSegmentationRequest`（精准人像分割）；若画面无人像（占比低于 1.5%），自动回退到 `VNGenerateAttentionBasedSaliencyImageRequest`（视觉焦点软蒙版）。
- 生成蒙版后支持：
  - 眼睛图标开关 **半透明蒙版预览**（主体暖金 / 背景青蓝）
  - 切换 **主体 / 背景**，独立调节各自 **曝光** 与 **饱和度**
  - 一键 **反转蒙版** 或 **清除蒙版**
- 蒙版与原图未裁剪坐标系对齐，先调整蒙版再裁剪/旋转/拉直依然严丝合缝。

### 7. 保存到相册（可选原图尺寸导出）
- 导出弹窗实时显示输出像素分辨率。
- 开启 **原图尺寸导出** 时直接使用未缩放原图进行全流程 Core Image 渲染；关闭时将长边限制为 2048 px。
- 支持 **JPEG（70%~100% 画质）** 和 **PNG**，通过 `PHAssetCreationRequest` 直接写入编码字节流避免二次压缩。
- 若用户拒绝相册写入权限，弹窗引导一键跳转系统设置。

---

## 三、如何打包未签名的 `.ipa`

### 方式 A：本地使用 Xcode 编译打包
1. 在 Mac 上安装 Xcode（若系统为 **macOS 13.7 Ventura**，最高支持 **Xcode 15.2**）。
2. 切换命令行工具路径：
   ```bash
   sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   ```
3. 运行工程自带打包脚本：
   ```bash
   ./scripts/build_unsigned_ipa.sh
   ```
4. 产物位于 `build/GuangYing.ipa`（可用于 TrollStore / Sideloadly / AltStore 自签安装）。

### 方式 B：无本地 Xcode，通过 GitHub Actions 云端打包
1. 将本目录推送到任意 GitHub 仓库的 `main` 分支。
2. 仓库内已配置 `.github/workflows/build-ipa.yml`，会在 `macos-14` runner 上自动选择 Xcode 并编译生成未签名 `GuangYing.ipa`。
3. 在 GitHub 仓库 **Actions** 页面下载产物 `GuangYing-unsigned-ipa` 即可。

> 说明：如想在真机上直接运行调试，用 Xcode 打开 `GuangYing.xcodeproj`，在 **Signing & Capabilities** 中选择你的 Apple ID（Personal Team）并修改 Bundle Identifier 即可一键装机。
