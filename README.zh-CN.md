# Desktop Installer

[English](README.md) · **简体中文**

适用于 **Tauri 2 + NSIS** 的 Windows 安装界面主题，统一维护布局、文案和角色素材。
内置 Kiri、Mimi、Viva、Tick 四套主题。每个应用、每种 CPU 架构只生成一个 NSIS 安装程序。
它内置 [19 种界面语言](src/languages.json)，跟随 Windows 系统语言，未匹配时使用英语。

<img src="docs/layout.zh-Hans.png" width="640" alt="Mimi 安装完成页设计预览">

*2.3.0 布局预览。文字、插画与控件位置来自安装器源码，系统按钮由 Windows 绘制。*

## 本地预览

需要 Node.js 22 或更新版本，无需安装 npm 依赖。

```sh
git clone https://github.com/yuxino/desktop-installer.git
cd desktop-installer
npm run build
npm run preview
```

打开 `dist/preview.html` 查看布局预览，可切换应用、语言和页面。原生预览编译需要 NSIS 3.11：

```sh
npm run test:nsis
```

编译后，每个应用在 `dist/<id>/preview.exe` 中保留一份多语言预览。该程序没有应用安装内容。
例如，运行 `dist\mimi\preview.exe /LANGID=2052` 可以查看简体中文界面。
预览中的目录是示例，实际安装、升级和卸载行为由 Tauri 管理。

## 接入应用

按[接入说明](docs/integration.md)添加产品配置和素材，再同步到 Tauri 项目：

```sh
node scripts/sync.mjs --project ../my-app --product my-app
```

同步所有已登记应用：

```sh
npm run sync -- --root ../
```

执行 `npm run sync -- --root ../ --check` 核对生成结果。应用仓库提交生成文件并重新构建后，新安装包才会使用新版主题。
主分支更新时和每周一，GitHub Actions 会检查各应用锁定的主题版本及语言列表，发现差异时在检查结果中提示。

## 文档与许可

[设计说明](docs/architecture.md) · [素材来源](docs/artwork.md) · [贡献指南](CONTRIBUTING.md)

代码、模板和角色素材采用 [MIT 许可](LICENSE)。角色素材由 AI 参考各应用已有形象生成。
