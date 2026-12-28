# AI Usage Bar  [![Build](https://github.com/luxontw/ai-usage-bar/actions/workflows/build.yml/badge.svg)](https://github.com/luxontw/ai-usage-bar/actions/workflows/build.yml) [![Latest release](https://img.shields.io/github/v/release/luxontw/ai-usage-bar)](https://github.com/luxontw/ai-usage-bar/releases/latest) [![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black)](#下載安裝)

[English](README.md) | Chinese

<p align="center">
  <img src="Resources/Screenshots/screenshot.zh-TW.png" alt="選單列上的 AI Usage Bar 與展開的選單" width="560">
</p>

## 下載安裝

> [!NOTE]
> 需要 macOS 13 以上，並先登入 Codex CLI 與 Claude Code。

**安裝**：從 [Releases](https://github.com/luxontw/ai-usage-bar/releases/latest) 下載 **AIUsageBar.dmg**，
把 AI Usage Bar 放到「應用程式」目錄。

**首次開啟**：App 沒有經過 Apple 驗證，請在「終端機」執行一次：

```sh
xattr -dr com.apple.quarantine /Applications/AIUsageBar.app
```

**更新**：結束 App，把新版 AI Usage Bar 放到「應用程式」目錄覆蓋舊版，再執行一次上面的指令。

## 以指令安裝

```sh
curl -fL https://github.com/luxontw/ai-usage-bar/releases/latest/download/AIUsageBar.zip -o /tmp/AIUsageBar.zip \
  && { pkill -x AIUsageBar; sleep 1; rm -rf /Applications/AIUsageBar.app; } \
  && ditto -x -k /tmp/AIUsageBar.zip /Applications && open /Applications/AIUsageBar.app
```

更新時重新執行一次指令即可。

## 完整移除

在選單關掉「登入時開啟」並按「結束」，再刪除 `AIUsageBar.app`、`~/Library/Logs/AIUsageBar.log` 和
`~/Library/Application Support/AIUsageBar`。

## 使用方式

第一次執行時請允許定位（用於取得天氣資訊），系統詢問「Claude Code-credentials」時請按「永遠允許」。

- 游標停在圖示上時會顯示詳細資訊
- 點擊任一欄開啟選單
- 游標停在段落標題上時，會顯示「停用」或「啟用」，按一下切換狀態
- 游標停在用量資訊上時，會顯示用量重設時間

## 開發

> [!NOTE]
> 需要 Xcode 或命令列工具（`xcode-select --install`）。

### 專案架構

```text
build.sh          編譯、安裝、診斷、啟動
scripts/          建立 macOS App、打包 Release 檔案、產生 Release 說明和 App 圖示
Resources/        App 圖示資源、介面文字
icons/            自訂 Logo
Sources/
  App/            Entrypoint、選單介面、同步程序間資料
  Usage/          Codex 和 Claude 的用量
  Weather/        定位和天氣
  Drawing/        繪製選單列、取得 Logo 圖示
  Support/        紀錄、指令、HTTP、介面文字、提示資訊
```

### 從原始碼編譯

```sh
bash build.sh
```

編譯後會將應用程式裝到 `/Applications/AIUsageBar.app` 目錄（沒有寫入權限時則裝到 `~/Applications` 目錄）。
執行紀錄會寫入 Repo 資料夾 `app.log` 檔案，並從 `icons/` 目錄取得自訂 Logo；
移動 Repo 資料夾之後需要重新執行 `build.sh` 以更新執行紀錄與自訂 Logo 檔案位置。

### 診斷

```sh
/Applications/AIUsageBar.app/Contents/MacOS/AIUsageBar --diagnose
```

檢查 codex／claude 指令位置與載入 Logo、天氣和用量取得功能。

---
<p align="center">
  <img src="Resources/AppIcon/AppIcon.png" alt="AI Usage Bar icon" height="150">
  <br>
  在選單列顯示天氣，以及 Codex 和 Claude 的使用量。
</p>
