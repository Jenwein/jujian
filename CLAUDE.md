# 居见（jujian）

个人的租房工作台，Flutter 桌面应用。总体设计见 `docs/`，从 `docs/README.md` 进入。

## 开工前

- 先读 `docs/README.md` 和与当前工作相关的设计文档，按 `docs/07-roadmap.md` 的分期推进。
- 用 `git log` 了解已完成的部分。
- 实现与设计文档不一致时，先改文档再改代码，两者在同一次提交里保持一致。

## 分工

- 技术实现上的选择由 Claude 决定，定完用非技术的话向用户说明定了什么。
- 做不做、先后顺序、用户能感知到的产品行为，单独询问用户。

## 文档

- 设计文档、说明文件、注释和测试只描述当前设计，不写演进过程和取舍的裁决。
- 设计的取舍只按产品和技术理由论证。
- 文档和界面文字使用中文。

## 代码

- 仓库结构和模块依赖方向见 `docs/05-architecture.md`。
- `jujian_core` 是纯 Dart 包，不依赖 Flutter、数据库和网络。
- 界面不直接访问数据库；所有写入经过同一个写入入口，并记入修改历史。
- 字段名与 `docs/02-data-model.md` 一致。
- 界面文字集中管理，不散落在组件里。

## 验证

- 每块工作完成前运行以下命令并确认通过：

```
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test apps/jujian_app packages/jujian_core packages/jujian_store packages/jujian_mcp
```

- 涉及界面的改动，在 Windows 上构建并启动应用实际检查：

```
cd apps/jujian_app
flutter build windows
```

- Linux 构建在 WSL Ubuntu-24.04 里验证：

```
cd apps/jujian_app
flutter build linux
```

## 提交

- 小步提交到 `main`，提交说明用中文，写清做了什么。
- 提交作者使用仓库级配置的身份。
- 远端使用 https 地址。
