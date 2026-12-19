<img src="Resources/AppIcon/AppIcon.png" width="128" alt="">

# AI 用量列（ai-usage-bar）

在 Mac 選單列顯示三格：天氣、Codex 每週已用額度、Claude 每週已用額度
（Logo＋小字 Weekly＋粗體百分比）。

## 下載安裝

需要 macOS 13 以上，Apple 晶片和 Intel 的 Mac 都能用。Codex 和 Claude 的用量要先裝好並登入
Codex CLI 和 Claude Code。

1. 到 [Releases](https://github.com/luxontw/ai-usage-bar/releases/latest) 下載 **AIUsageBar.dmg**，
   打開後把 AI Usage Bar 拖到「應用程式」。
2. 這個 app 沒有 Apple 開發者簽章和公證，macOS 會擋下從網路下載的版本。在「終端機」執行一次：

   ```sh
   xattr -dr com.apple.quarantine /Applications/AIUsageBar.app
   open /Applications/AIUsageBar.app
   ```

   不想用終端機的話：先打開一次 AI Usage Bar，看到警告後按「完成」，再到「系統設定 → 隱私權與安全性」
   最下面按「強制打開」。如果之後選單列只出現天氣、沒有 Codex 或 Claude，還是執行一次上面的指令。

也可以在「終端機」用一行指令下載最新版並安裝（用 curl 下載的檔案不會被 macOS 擋，也會先結束並換掉舊版）：

```sh
curl -fL https://github.com/luxontw/ai-usage-bar/releases/latest/download/AIUsageBar.zip -o /tmp/AIUsageBar.zip \
  && { pkill -x AIUsageBar; sleep 1; rm -rf /Applications/AIUsageBar.app; } \
  && ditto -x -k /tmp/AIUsageBar.zip /Applications && open /Applications/AIUsageBar.app
```

更新：用 DMG 的話，先在選單按「結束」，換成新版後再執行一次第 2 步的指令；
用一行指令安裝的話，再執行一次那行指令就好。

下載的版本把執行紀錄寫在 `~/Library/Logs/AIUsageBar.log`，自訂 Logo 放在
`~/Library/Application Support/AIUsageBar/icons/`。

## 從原始碼編譯

需要 macOS 13 以上，以及 Xcode 或命令列工具（沒有的話先執行 `xcode-select --install`）。
在這個資料夾執行：

```sh
bash build.sh
```

它會編譯、裝到 `/Applications/AIUsageBar.app`（沒有寫入權限時改裝到 `~/Applications`）、
跑一次診斷，然後啟動。改了程式之後再跑一次就會更新。

這個資料夾放在哪裡都可以。自己編譯的 App 會記住它是從哪個資料夾編譯的，執行紀錄 `app.log`
和自訂 Logo（`icons/`）都在這個資料夾裡；搬動資料夾之後重新執行 `build.sh` 即可。

## 使用

- 第一次執行時，macOS 可能會詢問定位權限（天氣用），以及鑰匙圈裡的
  「Claude Code-credentials」（Claude 用量用，請按「永遠允許」）。
- 點任一格都會打開同一個選單：天氣（所在城市）、Codex、Claude 的用量（游標停在用量上會顯示重設時間），
  資料來源和最近一次的更新時間（按一下或按 ⌘R 就立即更新），以及「登入時開啟」和「結束」。
- 數字變淡代表超過 30 分鐘沒有成功更新（天氣是 90 分鐘）。
- 「結束」會三格一起結束。
- 游標停在「天氣」「Codex 用量」「Claude 用量」標題上會浮出「停用」，按一下那一格就從選單列消失，
  那一段只留下標題；再按一次標題（浮出「啟用」）就恢復。
  停用的 Codex、Claude 小幫手會直接結束、不再讀取用量；停用的天氣只是隱藏、不再更新。
  只剩一格時按「停用」會直接結束 App，那一格不會被停用，下次打開 App 時還在。

## 為什麼是三個程序

macOS 27 和 Thaw 之類的選單列管理工具都是以 app 為單位群組、隱藏選單列項目，
同一個 app 的項目會綁在一起。所以 AI 用量列拆成三個獨立的 app：

| 程序 | Bundle ID | 顯示 |
| --- | --- | --- |
| `AIUsageBar.app` | `local.aiusagebar.app` | 天氣；負責啟動和看顧另外兩個 |
| `Contents/Helpers/AIUsageBar Codex.app` | `local.aiusagebar.codex` | Codex |
| `Contents/Helpers/AIUsageBar Claude.app` | `local.aiusagebar.claude` | Claude |

Finder、系統設定和選單列管理工具裡顯示的名稱是「AI Usage Bar」（小幫手是「AI Usage Bar Codex」
「AI Usage Bar Claude」），用 `InfoPlist.strings` 設定；檔名維持 `AIUsageBar.app`。
因為登入項目跟 app 的路徑綁在一起，這個 app 又沒有開發者簽章，換了路徑之後 macOS 會拒絕重新登記。

三個 app 用同一個執行檔，依 Bundle ID 決定自己的角色（`AppRole`），彼此用
DistributedNotificationCenter 通知「立即更新」（按一下更新時間）「全部結束」，以及「登入時開啟」和「停用／啟用」（只有主程式能切換）。
每個程序把自己目前的資料寫到 `~/Library/Application Support/AIUsageBar/state/`，
所以點哪一格都能顯示全部三格的內容；已經結束的程序留下的檔案會被忽略。小幫手意外結束時，
主程式會重新啟動它（10 分鐘內最多 3 次）；主程式不在時，小幫手會自己結束。

## 資料從哪裡來

程式只在你的 Mac 上執行，沒有自己的伺服器。

- **Codex**：問 Codex CLI 自己的本機服務（`codex app-server` 的 `account/rateLimits/read`）；
  不行時讀 `~/.codex/sessions` 裡最新的 `rate_limits` 紀錄。
- **Claude**：用 Claude Code 存在鑰匙圈的登入（`Claude Code-credentials`）查詢
  `api.anthropic.com/api/oauth/usage`，token 只送到 api.anthropic.com，也不會寫進紀錄。
  登入過期時，會讓 Claude Code 自己更新登入（最多每 15 分鐘一次）；本程式不會自己換發或改動登入資料。
- **天氣**：定位服務，或 IP 推估的大概位置（ipapi.co、ipwho.is），天氣資料來自 Open-Meteo。

## 介面語言

介面有繁體中文和英文，跟著系統的偏好語言：繁體中文（台灣、香港）顯示中文，其他語言顯示英文。
日期格式和天氣的地名也用同一個語言。

文字都在 `Resources/Localization/<語言>.lproj/Localizable.strings`，程式用 `localized("key")` 取用；
定位權限的說明在同一個資料夾的 `InfoPlist.strings`。要加一個語言，就複製 `en.lproj`
（例如成為 `ja.lproj`）再翻譯。編譯時 `make-bundle.sh` 會檢查每個語言都有程式用到的每一個 key，
少了就停下來，並把語言檔放進三個 app。

## App 圖示

App 圖示是 [Lucide](https://lucide.dev) 的 `gauge` 圖示（ISC License）放在黑色底上，
授權條款在 [Resources/AppIcon/LICENSE-lucide](Resources/AppIcon/LICENSE-lucide)。
改了 `Resources/AppIcon/gauge.svg` 之後執行 `xcrun swift scripts/make-icon.swift`，
會重新產生 `AppIcon.icns` 和預覽用的 `AppIcon.png`。

## Logo

選單列上 Codex 和 Claude 的 Logo 另外處理：本程式不自己畫任何公司的商標，會依序找：

1. 這個資料夾的 `icons/codex.png`、`icons/claude.png`（也可以用 .pdf 或 .svg），
   或 `~/Library/Application Support/AIUsageBar/icons/` 裡的同名檔案
2. `icons.json` 指定的圖檔，或其他 App 裡的具名圖片
3. Mac 上已安裝的 App 內附的選單列圖示（Claude.app、ChatGPT.app、Codex.app）

都找不到時用圓圈字母代替。換好圖之後在選單按一下「更新時間」。詳見 [icons/README.md](icons/README.md)。

## 紀錄與診斷

- 執行紀錄：`app.log`（下載的版本，或這個資料夾不在時，改寫到 `~/Library/Logs/AIUsageBar.log`）
- 編譯紀錄：`build.log`
- `build.sh` 每次安裝後會執行 `AIUsageBar --diagnose --preview preview.png`：
  檢查 codex／claude 指令、Logo、天氣和兩邊的用量，並畫出 `preview.png`（範例數字）
  和 `preview-live.png`（目前的數字）：和選單列上一樣的三格，用藍底模擬選單列，間距也和實際的一樣。
  紀錄裡不會出現任何 token。
  下載的版本也可以自己跑：`/Applications/AIUsageBar.app/Contents/MacOS/AIUsageBar --diagnose`

這些檔案都列在 `.gitignore`，不會進 git。

## 發布新版本

GitHub Actions（`.github/workflows/build.yml`）在每次 push 和 pull request 都會編譯一次通用版
（Apple 晶片＋Intel），編好的檔案在該次執行的 Artifacts 裡。要發布到 Releases：

1. 把 `VERSION` 改成新版本號（例如 `1.0.1`），commit 並 push 到 main。
2. 打上相同的 tag 並 push：

   ```sh
   git tag v1.0.1
   git push origin v1.0.1
   ```

CI 會檢查 tag 和 `VERSION` 一致，然後建立 Release，標題就是 tag（例如 `v1.0.1`），附上
`AIUsageBar.dmg`、`AIUsageBar.zip` 和 `SHA256SUMS.txt`。Release 說明由 `scripts/release-notes.sh`
照 `.github/release-notes.md` 的格式產生：版本和日期、Full Changelog 連結，以及上一個 tag 之後的
commit，依 Conventional Commits 的類型分組（`feat:` → Features、`fix:` → Fixes、`ci:` → CI…）。
所以 commit 訊息會直接出現在 Release 說明裡。想先看看：`bash scripts/release-notes.sh v1.0.1`。
Build number 是 git commit 的數量。

想在本機做出一樣的檔案：`bash scripts/package.sh`（輸出在 `dist/`）。

## 程式結構

```text
build.sh                        編譯、安裝、診斷、啟動
VERSION                         版本號
scripts/
  make-bundle.sh                編譯並組出 AIUsageBar.app（三個 app、ad-hoc 簽章），build.sh 和 package.sh 共用
  package.sh                    給 Releases 用：通用版的 .dmg、.zip 和 SHA-256
  release-notes.sh              從 commit 產生 Release 說明
  make-icon.swift               從 gauge.svg 產生 App 圖示
Resources/AppIcon/              App 圖示：gauge.svg（Lucide）、授權條款、AppIcon.icns、AppIcon.png
Resources/Localization/         介面文字：en.lproj、zh-Hant.lproj
.github/
  workflows/build.yml           CI：編譯；push v* tag 時發布 Release
  release-notes.md              Release 說明的格式
icons/                          自訂 Logo（見 icons/README.md）
Sources/
  App/
    AIUsageBarMain.swift        進入點；--diagnose 時改跑診斷
    AppDelegate.swift           選單列項目、選單、定時更新；主程式另外管理兩個小幫手
    AppRole.swift               三個程序的角色、Bundle ID、程序間的通知
    SharedState.swift           三個程序互相分享目前的資料，讓每一格的選單內容都一樣
    LoginItem.swift             登入時開啟
    ItemSwitches.swift          每一格的「停用／啟用」設定
    Diagnostics.swift           診斷模式
  Usage/
    Usage.swift                 用量資料（每週、5 小時視窗）和顯示用的百分比
    CodexProvider.swift         Codex：codex app-server，或本機紀錄
    ClaudeProvider.swift        Claude：鑰匙圈裡的登入＋用量 API
    ClaudeTerminalProbe.swift   讓 Claude Code 在短暫的終端機工作階段裡更新自己的登入
  Weather/
    Weather.swift               天氣資料、天氣代碼對應的圖示和說明
    WeatherProvider.swift       定位、IP 位置、Open-Meteo
  Drawing/
    Renderer.swift              畫選單列的圖（template image，大小都依選單列字級等比例計算）
    LogoLoader.swift            找 Logo 並裁掉透明邊
  Support/
    AppError.swift              顯示在選單裡的錯誤訊息
    Paths.swift                 來源資料夾、~/Library/Application Support/AIUsageBar
    Log.swift                   紀錄檔
    HoverTip.swift              游標停在選單項目上時立即出現的提示（系統的要等 1.5 秒）
    Localization.swift          依系統語言取用介面文字
    LockedData.swift            執行緒安全的位元組緩衝
    Shell.swift                 執行指令；取得登入 shell 的 PATH
    HTTP.swift                  背景執行緒用的同步 GET
    JSON.swift                  JSON 小工具
```

## 移除

1. 如果開了「登入時開啟」，先在選單把它關掉，再按「結束」。
2. 刪除 `/Applications/AIUsageBar.app`（或 `~/Applications/AIUsageBar.app`）、
   `~/Library/Application Support/AIUsageBar` 和 `~/Library/Logs/AIUsageBar.log`。
3. 不再需要原始碼的話，也可以刪除這個資料夾。
