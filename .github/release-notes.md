## 下載

| 檔案 | |
| --- | --- |
| **AIUsageBar.dmg** | 打開後把 AIUsageBar 拖到「應用程式」 |
| AIUsageBar.zip | 同一個 app，zip 版 |
| SHA256SUMS.txt | 兩個檔案的 SHA-256 |

需要 macOS 13 以上，Apple 晶片和 Intel 的 Mac 都能用。
Codex 和 Claude 的用量要先裝好並登入 Codex CLI 和 Claude Code。

## 第一次打開

這個 app 沒有 Apple 開發者簽章和公證，macOS 會擋下從網路下載的版本。
拖到「應用程式」之後，在「終端機」執行一次：

```sh
xattr -dr com.apple.quarantine /Applications/AIUsageBar.app
open /Applications/AIUsageBar.app
```

不想用終端機的話：先打開一次 AIUsageBar，看到警告後按「完成」，再到「系統設定 → 隱私權與安全性」
最下面按「強制打開」。如果之後選單列只出現天氣、沒有 Codex 或 Claude，還是執行一次上面的指令。

第一次執行時，macOS 會詢問定位權限（天氣用），以及鑰匙圈裡的「Claude Code-credentials」
（Claude 用量用，請按「永遠允許」）。

## 從舊版更新

先在選單按「結束 AI 用量列」，用新的 AIUsageBar 取代「應用程式」裡的舊版，再執行上面的指令。
每個版本的簽章都不一樣，所以更新後鑰匙圈會再問一次。
