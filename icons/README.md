# Custom logos

English | [Chinese](README.zh-TW.md)

AI Usage Bar uses image files in this folder first:

- `codex.png` (or `.pdf`, `.svg`)
- `claude.png` (or `.pdf`, `.svg`)

Single-color images on a transparent background work best: their color follows the menu bar (white or black).
After adding them, click the "Updated" line in the menu.

You can also put them in `~/Library/Application Support/AIUsageBar/icons/`.

## icons.json

To use images from other locations, or images inside other apps, put an `icons.json` in the project folder:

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

Each entry is tried in order, and the first one that loads is used. `build.sh` copies the file to
`~/Library/Application Support/AIUsageBar/`.
