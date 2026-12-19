# 自訂 Logo

[English](README.md) | Chinese

把圖檔放在這個資料夾，AI Usage Bar 就會優先使用：

- `codex.png`（或 `.pdf`、`.svg`）
- `claude.png`（或 `.pdf`、`.svg`）

透明背景的單色圖效果最好，顏色會自動變成選單列的白色或黑色。放好之後在選單按一下「更新時間」。

也可以放在 `~/Library/Application Support/AIUsageBar/icons/`。

## icons.json

想用其他位置的圖檔，或其他 App 裡的圖片，可以在專案資料夾放一個 `icons.json`：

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

每個項目依序嘗試，最後採用第一個讀到的。`build.sh` 會把它複製到
`~/Library/Application Support/AIUsageBar/`。
