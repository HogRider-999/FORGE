# FORGE Connect v0.1 — 手動交換 + 可選本機 MCP

## 現在就能使用的流程（不需要 Plugin / API Key）
在新版 App 開啟 More → FORGE Connect，選擇訓練／飲食／恢復資料範圍（內建可用動作庫一律包含），匯出 `forge_snapshot_YYYY-MM-DD.json`。檔案可能包含私人健康資料，請自行決定是否分享；沒有自動上傳。將匯出的 JSON 附到 ChatGPT，輸入：

> 依這份 FORGE snapshot 與我的目標分析訓練／飲食。只能使用快照中的實際動作 ID，輸出一份可下載的 forge.plan.v1 JSON。課表每週固定日期；不修改既有課表。營養目標必須符合實際需求，並說明調整原因。不要發明缺少的資料。

提供給助理的匯入格式如下，可另外附 `plugins/forge-connect/examples/plan.example.json`（純格式範例，實際不等於你的計畫）。

```json
{"schema":"forge.plan.v1","program":{"name":"Upper","days":[{"weekday":1,"name":"Upper A","exercises":[{"exercise_id":"04667c9a-fb6d-4f0a-95ce-b71726e4c834","sets":2,"reps_min":6,"reps_max":8}]}]},"nutrition_targets":{"kcal":2400,"protein":150,"carbs":270,"fat":80}}
```

`program` 或 `nutrition_targets` 可省略其中一個，不能兩個都省略。weekday 1=Monday, 7=Sunday；每週最多七個訓練日；每項動作使用快照中的現存 active ID。時間/距離動作的 reps 欄位應為 null 或省略。熱量需與 P×4+C×4+F×9 相差不超過 10%；這是數學驗證，不代表適合個人的健康目標。匯入不支援餐單或食物寫入、旋轉排程或修改已有課表，僅新週課表和營養目標。檔案最大 256 KiB。

下載生成的 JSON，返回 FORGE Connect → Choose plan JSON → 檢查課表與營養目標 → Confirm & apply。到 Training 手動選擇新建課表。App 不自動啟動訓練。

## 本機 MCP 開發套件（桌面、可選）
`plugins/forge-connect/` 附可攜 plugin manifest、stdio MCP、技能及範例。需要 Node.js 20+（建議 22+）；沒有 npm 套件或 API key。MCP 不讀手機 SQLite、不啟動網路服務。它只讀取 `~/ForgeConnect/snapshot.json`，並於 `~/ForgeConnect/drafts/` 建立新 JSON 草稿，沒有直接寫入 App 的能力。可用工具：`get_snapshot_info`、`search_exercises`、`get_records`、`create_plan_draft`。

1. 手動把手機匯出的 JSON 複製到電腦 `$HOME/ForgeConnect/snapshot.json`（Windows PowerShell：`New-Item -ItemType Directory -Force "$HOME/ForgeConnect"`，然後 `Copy-Item <下載的 JSON 路徑> "$HOME/ForgeConnect/snapshot.json"`）。
2. 用有支援本機執行的 ChatGPT Desktop / Codex 開啟 FORGE 專案；`plugins/forge-connect` 與 `.agents/plugins/marketplace.json` 提供本機 marketplace 配置。若你已有 marketplace，請合併 `forge-connect` 項目。重啟客戶端，再從 local marketplace 安裝及啟用 FORGE Connect（實際 UI/權限依帳戶版本）。
3. 或請官方 Plugin Creator 協助匯入此資料夾並驗證本機配置。若本機插件無法在你的 ChatGPT 使用，就用上面的 JSON 交換流程。
4. 用 `@FORGE Connect`（若已成功安裝）要求分析快照及建立計畫。草稿會存在 `~/ForgeConnect/drafts/forge_plan_<uuid>.json`。將草稿傳回手機並使用匯入流程。
5. `python tools/test_connect_mcp.py` 是無真實資料的本機 stdio 測試。這不等於 ChatGPT 安裝驗收或公開商店審核。刪除 snapshot.json 即可停止此本機伺服器取得既有快照；已傳給 AI 的資料不能透過此方式收回。

## 官方參考
- https://help.openai.com/en/articles/20001256-plugins-in-chatgpt — local MCP 支援與平台限制。
- https://developers.openai.com/plugins/build/plugins — plugin/marketplace 打包。
- https://developers.openai.com/plugins/deploy/desktop-only — 本機 MCP 設定及公開提交資格限制。

尚未部署遠端 MCP、雲端帳戶登入、手機即時讀寫、自動同步。不要開放本機 SQLite 或未經授權的 HTTP endpoint；若將來要手機即時連線，需建立經驗證和細分權限的遠端橋接。
