# 发布流程

发布完全由 [`.github/workflows/macos.yml`](../.github/workflows/macos.yml) 驱动：推送形如 `vX.Y.Z` 的 tag，就会分别构建 Apple Silicon（`arm64`）和 Intel（`x86_64`）两个版本、签名、公证，并创建 GitHub Release。

## 一次性准备

在仓库 **Settings → Environments → `release`** 中配置以下 secrets（来自 Apple Developer 账号）：

| Secret | 说明 |
| :--- | :--- |
| `APPLE_CERTIFICATE_BASE64` | `Developer ID Application` 证书导出的 `.p12`，base64 编码 |
| `APPLE_CERTIFICATE_PASSWORD` | 导出 `.p12` 时设置的密码 |
| `ASC_KEY_BASE64` | App Store Connect API 私钥（`.p8`），base64 编码 |
| `ASC_KEY_ID` | API Key ID |
| `ASC_ISSUER_ID` | API Issuer ID |

生成 base64：

```bash
base64 -i certificate.p12 | pbcopy
base64 -i AuthKey_XXXXXXXXXX.p8 | pbcopy
```

> `release` 环境建议开启 **Required reviewers**，这样每次发布都需要人工确认后才会拿到签名密钥。

## 发布新版本

1. 确认 `main` 上的 CI 构建通过，并本地运行 `swift run MakiDuoTestRunner`。
2. 打 tag 并推送（版本号必须是 `v` + 三段数字）：

   ```bash
   git checkout main && git pull
   git tag v1.0.0
   git push origin v1.0.0
   ```

3. 在 Actions 页面观察 `macOS build and release`：
   - `build`：运行测试并分别构建 `arm64` 与 `x86_64` 两个 `.app`；
   - `release`：分别签名、公证、校验，然后发布 Release。
4. 发布产物（在 Release 页面）：
   - `Maki-Duo-<version>-arm64.dmg`
   - `Maki-Duo-<version>-arm64.zip`
   - `Maki-Duo-<version>-x86_64.dmg`
   - `Maki-Duo-<version>-x86_64.zip`
   - `SHA256SUMS.txt`
5. Release notes 由 GitHub 自动生成，发布后可手动补充亮点说明。

## 版本号

`CFBundleShortVersionString` 取自 tag（`v1.2.3` → `1.2.3`），`CFBundleVersion` 取自 CI 的运行序号，无需手动修改文件。

## 本地验证打包

不带证书时可以只验证到 `.app`：

```bash
rm -rf dist
ARCH=arm64 OUT_DIR=dist/arm64 VERSION=1.0.0 ./scripts/build-app.sh
ARCH=x86_64 OUT_DIR=dist/x86_64 SKIP_TESTS=1 VERSION=1.0.0 ./scripts/build-app.sh
VERSION=1.0.0 ./scripts/package-release.sh --test
lipo -archs "dist/arm64/Maki Duo.app/Contents/MacOS/MakiDuo"    # 期望 arm64
lipo -archs "dist/x86_64/Maki Duo.app/Contents/MacOS/MakiDuo"   # 期望 x86_64
```

## 站点

`site/` 目录是项目主页，由 [`pages.yml`](../.github/workflows/pages.yml) 在 `main` 更新后自动部署到 GitHub Pages。主页的下载按钮会读取最新 Release，无需随版本更新。
