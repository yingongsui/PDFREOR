<p align="center">
  <img src="assets/app_icon.png" width="128" height="128" alt="PDFREOR Icon" style="border-radius: 28px;" />
</p>

<h1 align="center">PDFREOR</h1>

<p align="center">
  <b>A fast, responsive PDF reader and annotation editor for desktop.</b><br />
  <sub>Version 1.6.2 · macOS (Apple Silicon) · Windows (x64) · Linux (x64)</sub>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Version-1.6.2-1E90FF?style=flat-square" alt="Version 1.6.2" />
  <img src="https://img.shields.io/badge/Platform-macOS%20%7C%20Windows%20%7C%20Linux-blue?style=flat-square" alt="Platform" />
  <img src="https://img.shields.io/badge/Flutter-3.50.1-02569B?style=flat-square&logo=flutter" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-%5E3.14.0-0175C2?style=flat-square&logo=dart" alt="Dart" />
  <img src="https://img.shields.io/badge/License-MIT-green?style=flat-square" alt="MIT License" />
</p>

<p align="center">
  <a href="#english">English</a> ·
  <a href="#日本語">日本語</a> ·
  <a href="#简体中文">简体中文</a>
</p>

---

<a id="english"></a>

## 📖 English

**PDFREOR Desktop** (`v1.6.2`) is a fast, lightweight PDF reader and annotation editor built with Flutter, `pdfrx`, and `syncfusion_flutter_pdf` for **64-bit desktop systems** (macOS Apple Silicon `arm64`, Windows `x64`, and Ubuntu Linux `x64`).

### Key Features

- **Unified Floating Panels**: Rounded floating windows anchored near the right edge for **Settings**, **Sort Options** (content-sized 2-column Dodger Blue cards), **Reorder Operators**, and **PDF Thumbnails**, with `Escape` and click-outside dismissal.
- **Fast PDF Open & Save Pipeline**: 1 MB tail-first streaming marker pre-check skips full parsing for ordinary PDFs; incremental in-memory clean base stripping dramatically speeds up opening **Advanced** editable PDFs.
- **Multi-Tab Reader & Shortcuts**: Open multiple PDFs with dirty dot indicators, fast in-PDF search, page thumbnails sidebar, `Cmd/Ctrl + Scroll` zoom, and keyboard shortcuts (`F` Find, `S` Save, `W` Close Tab, `Z` / `Shift+Z` / `Y` Undo & Redo, `C` / `V` Copy & Paste, `Delete`).
- **Rich Annotation Tools**: Freehand pen with `O(1)` incremental active stroke batching, zero-rerecord stroke dragging, stroke eraser, 5 vector shapes (`Rectangle`, `Rounded Rect`, `Circle`, `Line`, `Arrow`), text boxes (`Sans-Serif`, `Serif`, `Monospace`), and LaTeX math boxes with smart template placeholder insertion and light-ink contrast adaptation.
- **Advanced & Standard Persistence**: Save as **Advanced** (re-editable tagged streams + gzip payload) or **Standard** (flattened graphics compatible with every PDF viewer), plus single-pass export on page add/delete.
- **Desktop Library Management**: Background isolate scanning, separate `pdf_library_cache.json` cache, subfolder-aware Hidden Folders, batch copy/cut/paste, rename, and native `Show in Finder / Show in Folder`.

### Tech Stack

| Layer | Technology |
| --- | --- |
| Framework | Flutter `3.50.1` / Dart `^3.14.0`, Material 3 (Dodger Blue, Light & Dark) |
| PDF Viewing & Thumbnails | [`pdfrx`](https://pub.dev/packages/pdfrx) (`^2.13.1`) |
| PDF Writing & Editing | [`syncfusion_flutter_pdf`](https://pub.dev/packages/syncfusion_flutter_pdf) (`^35.1.42`) |
| LaTeX Rendering | [`flutter_math_fork`](https://pub.dev/packages/flutter_math_fork) (`^0.7.4`) |
| Native Desktop Channel | `com.yin.pdfreor/desktop` (clipboard image/text, external open, reveal in folder, URL launch) |
| Core Packages | `file_picker`, `path_provider`, `path` |

### Build & Run

```bash
flutter pub get
flutter analyze
flutter test

# Desktop release builds
flutter build macos --release    # Apple Silicon (arm64)
flutter build windows --release  # Windows x64
flutter build linux --release    # Linux x64
```

---

<a id="日本語"></a>

## 📖 日本語

**PDFREOR Desktop**（`v1.6.2`）は、Flutter・`pdfrx`・`syncfusion_flutter_pdf` で構築された **64 ビットデスクトップ向け**（macOS Apple Silicon `arm64` / Windows `x64` / Ubuntu Linux `x64`）の高速 PDF リーダー兼注釈エディターです。

### 主な機能

- **統一された角丸フローティングパネル**：**設定（Settings）**・**並び替え（Sort Options）**・**サムネイル（Thumbnails）** をすべて右端寄りの角丸フローティングウィンドウに統一し、横画面でも自然で軽快に操作できます（`Escape`／外側クリックで閉じる）。
- **高速な PDF 読み込み・保存**：1 MB 末尾優先ストリーミング判定で通常 PDF の不要な解析を回避し、**Advanced** 可編集 PDF のメモリ用ベース生成をインクリメンタル化して読み込みを大幅に高速化しています。
- **マルチタブ閲覧 & ショートカット**：未保存ドット表示付きマルチタブ、PDF 内検索、サムネイルサイドバー、`Cmd/Ctrl + スクロール` 拡大縮小、Undo/Redo（`Z` / `Shift+Z` / `Y`）、コピペ（`C` / `V`）に対応。
- **多彩な注釈・LaTeX 数式編集**：インクリメンタル描画・ゼロ再記録ドラッグ対応の手書きペン、5 種類の図形、テキストボックス、テンプレート自動選択＆明るい文字色時のダーク背景自動切替に対応した LaTeX 数式ボックス。
- **Advanced / Standard 保存方式**：再編集可能な **Advanced** 形式と、汎用 PDF ビューア互換のフラット化 **Standard** 形式を自由に切り替え可能です。
- **ライブラリ管理**：バックグラウンドスキャン、`pdf_library_cache.json` 分離キャッシュ、サブフォルダ連動の非表示フォルダ機能、リネーム、Finder / エクスプローラー表示に対応。

---

<a id="简体中文"></a>

## 📖 简体中文

**PDFREOR Desktop**（`v1.6.2`）是一款基于 Flutter、`pdfrx` 与 `syncfusion_flutter_pdf` 构建的 **64 位桌面端** PDF 阅读与批注编辑器，支持 **macOS（Apple Silicon `arm64`）**、**Windows（`x64`）** 与 **Ubuntu Linux（`x64`）**。

### 核心特性

- **统一圆角悬浮窗面板**：**设置（Settings）**、**排序选项（Sort Options）**（紧凑双列道奇蓝卡片）与 **缩略图侧栏（Thumbnails）** 统一采用右侧圆角矩形悬浮窗样式（支持 `Escape` 与点击外部关闭），契合桌面横屏体验。
- **极速打开与导出流水线**：1 MB 尾部优先流式标记预检跳过普通 PDF 的 Syncfusion 全量解析；Advanced 文档内存底图采用增量免重压缩剥离，增删页保存支持单次导出直出底图。
- **多标签阅读与桌面快捷键**：支持多标签页与未保存红点提示、页内搜索、`Cmd/Ctrl + 滚轮` 缩放，以及查找（`F`）、保存（`S`）、关闭标签（`W`）、撤销/重做（`Z` / `Shift+Z` / `Y`）、复制粘贴（`C` / `V`）、删除（`Delete`）。
- **高帧率画布与 LaTeX 公式编辑**：增量活跃笔迹 `Path` 构建、零 `Picture` 重录的笔迹拖拽、已删除图片 32 MB Undo 内存上限、智能模板占位符定位与浅色墨水自动深色背景。
- **双模式持久化保存**：支持 **Advanced（可再次编辑）** 与 **Standard（扁平化通用格式）** 两种保存模式，转存 Standard 时自动压缩清理残留标记。
- **文档库管理**：后台 Isolate 扫描、`pdf_library_cache.json` 独立缓存、支持子文件夹联动的隐藏文件夹、批量复制/剪切/粘贴、重命名及原生在访达/资源管理器中显示。

### 开发与构建

```bash
flutter pub get
flutter analyze
flutter test

flutter build macos --release    # Apple Silicon (arm64)
flutter build windows --release  # Windows x64
flutter build linux --release    # Linux x64
```
