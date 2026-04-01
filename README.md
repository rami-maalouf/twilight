<p align="center">
  <img src="./Twilight/logo.icon/Assets/icon-1766714509825.png" width="250" style="border-radius: 40px;">
</p>
<!--
<p align="center">
<a href="https://ko-fi.com/ramimaalouf" target="_blank"><img src="https://cdn.ko-fi.com/cdn/kofi-button.png?v=3" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a>
</p> -->

<h1 align="center"><a href="https://apps.apple.com/ca/app/twilight-simple-sleep-tracker/id6757098758">Twilight</a></h1>

<p align="center">
  <strong>A simple sleep tracker that actually works</strong>
</p>

<p align="center">
  Twilight helps you track your sleep and wake up at the same time every day. It's free, open source, and an alternative to all these expensive sleep trackers that don't work.
</p>

---

## ✨ Features

- **🏷️ NFC & QR Toggle**: Start or stop sleep tracking with a quick tag tap or QR scan
- **📊 Sleep Tracking**: Analyze your sleep habits at a glance
- **🌐 Website Blocking**: Block distracting websites in addition to apps
- **🔄 Live Activities**: Real-time status on your Lock Screen

## 📋 Requirements

- iOS 17.6+
- iPhone with NFC capability (for NFC features)
- Screen Time permissions (for app blocking)

## 🚀 Getting Started

### From the App Store

1. Download Twilight from the [App Store](https://apps.apple.com/ca/app/twilight-simple-sleep-tracker/id6757098758)
2. Grant Screen Time permissions when prompted (optional)
3. Optionally set up NFC tags or a QR code and start tracking your sleep

### Setting Up NFC Tags

1. Grab a few NFC tags (NTAG213 or similar works great)
2. Write the tag from within the app
3. Stick tags where they make sense (bedside)
4. Tap to start or stop a session

## 🛠️ Development

### Prerequisites

- Xcode 15.0+
- iOS 17.0+ SDK
- Swift 5.9+
- Apple Developer Account (for Screen Time and NFC entitlements)

### Building the Project

```bash
git clone https://github.com/psycho-baller/twilight.git
cd twilight
open twilight.xcodeproj
```

### Project Structure

```
twilight/
├── Twilight/                     # Main app target
│   ├── Views/                    # SwiftUI views
│   ├── Models/                   # Data models
│   │   ├── Strategies/           # Blocking strategies
│   │   └── Timers/               # Timer logic
│   ├── Components/               # Reusable UI components
│   ├── Utils/                    # Utility functions
│   └── Intents/                  # App Intents & Shortcuts
├── TwilightWidget/               # Widget extension
│   ├── Views/                    # Widget views
│   ├── Models/                   # Widget models
│   ├── Widgets/                  # Widget definitions
│   └── Providers/                # Timeline providers
├── TwilightDeviceMonitor/        # Device monitoring extension
└── TwilightShieldConfig/         # Shield configuration extension
```

### Key Technologies Used

- **SwiftUI** — Modern, declarative UI
- **SwiftData** — Local persistence
- **Family Controls** — App blocking
- **Core NFC** — Tag reading/writing
- **CodeScanner** — QR scanning
- **BackgroundTasks** — Background processing
- **Live Activities** — Dynamic Island + Lock Screen updates
- **WidgetKit** — Home Screen widgets
- **App Intents** — Shortcuts and automation

## 🤝 Contributing

We love contributions! Here's how to jump in:

1. **Fork the repository**
2. **Make your changes** and test them out
3. **Commit your changes** (`git commit -m 'Add amazing feature'`)
4. **Open a Pull Request**

### Contribution Guidelines

- Follow Swift coding conventions
- Update documentation as needed
- Test on multiple iOS versions when possible

## 🐛 Issues & Support

Something not working as expected? We're here to help.

- **Bug Reports**: [Open an issue](https://github.com/psycho-baller/twilight/issues) with detailed steps to reproduce
- **Feature Requests**: Share your ideas via [GitHub Issues](https://github.com/psycho-baller/twilight/issues)
- **Questions**: Use GitHub Discussions for general questions

When reporting issues, please include:

- iOS version
- Device model
- Steps to reproduce
- Expected vs actual behavior
- Screenshots if applicable
- **Debug output** (needed for diagnosing issues):
  1. Start an active profile
  2. Scroll to the bottom and tap "Debug Mode"
  3. Tap the copy button on the right-hand side
  4. Paste the output in your issue report

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🔗 Links

- [App Store](https://testflight.apple.com/join/Zj1W3kmf)
- [GitHub Issues](https://github.com/psycho-baller/twilight/issues)
- [Support the Project](https://apps.apple.com/ca/app/twilight-simple-sleep-tracker/id6757098758) (via in-app purchases or [here](https://ko-fi.com/ramimaalouf))

---

<p align="center">
  Made with ❤️ by <a href="https://ramimaalouf.com">Rami Maalouf</a>
</p>
