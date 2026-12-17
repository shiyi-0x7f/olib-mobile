# 📚 Olib

<div align="center">

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![AI Built](https://img.shields.io/badge/AI%20构建-🤖-purple?style=for-the-badge)
![Open Source](https://img.shields.io/badge/开源-❤️-green?style=for-the-badge)
![License](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)

**🤖 完全由 AI 辅助构建的开源电子书阅读器**

**第三方壳软件 • 提供统一的搜索、下载和阅读界面 • 书籍数据和文件来自外部服务**

[下载 APK](https://bookbook.space) • [报告问题](../../issues) • [功能建议](../../issues)

**[English](README.md)** | **简体中文** | **[日本語](README_JA.md)** | **[한국어](README_KO.md)**

</div>

---

> ⚠️ **免责声明**: Olib 是一个独立的开源第三方客户端，**不是**官方客户端，与任何官方服务无关。本项目仅提供前端界面，所有书籍数据来自外部源。请谨慎使用。

## ✨ 功能特点

| 功能 | 说明 |
|------|------|
| 📖 **书籍搜索** | 支持书名、作者、ISBN 等多种搜索方式 |
| 💾 **离线阅读** | 下载后无需网络即可阅读 |
| 🌙 **夜间模式** | 护眼阅读体验 |
| 🌍 **多语言** | 支持 16+ 种语言，包括中文、英文、日文、韩文等 |
| 🔐 **多账号** | 支持多账号切换，轻松管理 |
| 🔗 **多线路** | 多个服务器线路可选 |
| 🆓 **完全免费** | 无广告、无订阅、无隐藏费用 |

## 🤖 AI 构建项目

本项目**完全由 AI 辅助构建**：
- AI 设计架构
- AI 实现代码
- AI 设计界面
- AI 编写文档

## 📱 截图

<div align="center">
<i>即将推出...</i>
</div>

## 🚀 快速开始

### 环境要求

- Flutter SDK 3.8+
- Android Studio / VS Code
- Android 设备或模拟器

### 安装步骤

```bash
# 克隆仓库
git clone https://github.com/shiyi-0x7f/olib-mobile.git

# 进入项目目录
cd olib-mobile

# 安装依赖
flutter pub get

# 运行应用
flutter run
```

### 构建 APK

```bash
flutter build apk --release
```

## 🏗️ 项目结构

```
lib/
├── l10n/           # 多语言文件 (16+ 种语言)
├── models/         # 数据模型
├── providers/      # 状态管理 (Riverpod)
├── routes/         # 路由导航
├── screens/        # 界面
├── services/       # API 和存储服务
├── theme/          # 主题配置
└── widgets/        # 可复用组件
```

查看[移动端界面改造计划](dev_docs/ui-redesign-plan.md)了解当前进度，设计和开发时遵循[界面设计规范](dev_docs/ui-design-guide.md)。

## 🛠️ 技术栈

- **框架**: Flutter
- **状态管理**: Riverpod
- **本地存储**: Hive
- **网络请求**: http 包
- **多语言**: 16+ 种语言

## 🤝 贡献指南

欢迎贡献代码！请随时提交 Pull Request。

1. Fork 本项目
2. 创建功能分支 (`git checkout -b feature/AmazingFeature`)
3. 提交更改 (`git commit -m 'Add some AmazingFeature'`)
4. 推送到分支 (`git push origin feature/AmazingFeature`)
5. 发起 Pull Request

## 📄 许可证

本项目采用 MIT 许可证 - 详见 [LICENSE](LICENSE) 文件。

> ⚠️ **法律声明**: 
> - 这是一个独立的第三方客户端，**非**官方应用
> - 所有书籍数据来自外部源，本项目仅提供前端界面
> - 用户须自行确保使用符合相关法律法规
> - 使用本软件即表示您了解并接受以上条款

## 💖 致谢

- 🤖 AI 辅助构建
- [heartleo/zlib](https://github.com/heartleo/zlib) 为 Z-Library 搜索接口的实现提供了参考。
- [Flutter](https://github.com/flutter/flutter) 提供了跨平台界面框架。
- ❤️ 开源社区

---

<div align="center">

**[⬆ 返回顶部](#-olib)**

🤖 AI 构建 • 开源 • 永久免费

</div>
