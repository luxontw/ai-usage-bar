# 自訂 Logo

把圖檔放在這個資料夾，AI 用量列就會優先使用：

- `codex.png`（或 `.pdf`、`.svg`）
- `claude.png`（或 `.pdf`、`.svg`）

透明背景的單色圖效果最好，顏色會自動變成選單列的白色或黑色。放好之後在選單按一下「更新時間」。

也可以放在 `~/Library/Application Support/AIUsageBar/icons/`。

## icons.json

想用其他位置的圖檔，或其他 App 裡的具名圖片，可以在專案資料夾放一個 `icons.json`：

```json
{
  "codex": [
    { "file": "~/Pictures/codex-logo.pdf" },
    { "bundle": "/Applications/ChatGPT.app", "name": "chatgptTemplate" }
  ],
  "claude": [
    { "file": "~/Pictures/claude-logo.png" }
  ]
}
```

每個項目依序嘗試，用第一個讀得到的。`build.sh` 會把它複製到
`~/Library/Application Support/AIUsageBar/`。

這個資料夾裡的圖檔和 `icons.json` 都列在 `.gitignore`，不會進 git。
