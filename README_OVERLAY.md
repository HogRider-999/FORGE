# FORGE v0.5.0 — 累積更新（375 → 583 動作、睡眠日期、Connect）

這份 ZIP 以 v0.4.0、Night Ring 375 動作與 Catalog v3 原始碼合併為基準。**只需要套用這一份 ZIP**。不包含 Android、Windows 平台專案，不是 APK。資料庫仍為 Schema 5。

## 安裝
1. 在舊版 App 的 Settings → Data & privacy 匯出備份；在電腦備份專案，勿解除安裝手機 App。
2. 將這份 ZIP 解壓後，與既有 FORGE 專案合併（不是取代整個專案）。覆蓋 `lib/` 相同路徑檔案，合併 `test/`、`docs/`、`references/`、`tools/`。`pubspec.yaml` 相對 v0.4.0 僅更新版本；若你的本機新增過套件，請保留現有依賴並調整版本即可。
3. `plugins/` 與 `.agents/plugins/marketplace.json` 為可選的桌面 MCP 開發套件；有既有 marketplace 時合併項目，不覆蓋其他插件。普通 Flutter 編譯不需要 Node。
4. 在原 FORGE 根目錄執行：

```powershell
dart format lib test
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

以相同套件 ID、相容簽署金鑰安裝新版 APK，避免遺失既有資料。若出現編譯錯誤，保留原始碼與錯誤訊息，不要清除 App 資料。

## 新增/改善
- 睡眠區間使用開始時的本地日期：12/10 23:43 → 12/11 07:57 歸到 12/10。UTC 起訖與秒數不變。新的計時開始時記錄本地日期，裝置切換時區也不改新區間的歸檔日。
- 已有的 wake-date 舊紀錄於讀取時一次性遷移；僅在存儲醒來日符合目前裝置時區時推算入睡日；有衝突的手動每日時數不覆蓋，舊資料備份至 SQLite preferences `sleep_log_migration_backup_v2`（隨正常備份保存）。舊版沒有手動/自動來源欄位，因此恰好等於舊計時加總的手動值仍可能被判定為自動值。原始區間備份可用於人工恢復。遷移不更動其他恢復數值。
- Night Ring 保留睜眼、閉眼、微幅呼吸；更緊湊，標示上次睡眠、入睡與醒來日期，點擊歷史列可跳至對應日期；日期可直接用日曆選擇。當今天剛醒來且上次睡眠歸到昨天，Recovery 預設查看昨天。
- 583 個內建動作（原 375 + 208），啟動自動增量匯入。保留既有 ID、自訂、收藏與封存。Exercise Library 和訓練新增動作支援雙語交叉搜尋；已存的名稱仍不強制翻譯。實際可見數量視封存及同名自訂而變。
- More / Settings → FORGE Connect：選擇資料類別和範圍，匯出 JSON；匯入新週課表或營養目標，檢查 ID、組數、次數範圍、週日程、熱量與三大營養素一致性。確認後以 SQLite 交易套用；不改既有課表與歷史，不自動切換課表。重複相同 JSON 內容會被拒絕。營養目標若包含在計畫內，確認後會替換現有目標。
- 可選本機 MCP 工具可讀取快照、搜尋動作、讀取記錄、建立計畫草稿。不是已連接的 ChatGPT Plugin，未配置任何遠端服務或帳戶權限。詳見 `docs/forge_handoff/FORGE_CONNECT.md`。

## 限制
此套件以現有歷史上傳 ZIP 建立，未看見你電腦在 375 動作版後另外修改的內容。Flutter/Dart SDK、完整平台工程與實機不在此環境，未執行 Flutter Analyzer、Flutter 測試或 APK/Windows 編譯。Node MCP stdio 真實測試、SQLite SQL 測試與 ZIP 檔案檢查通過。條碼 Scan、Label OCR、完整食品庫、進階訓練技巧、背景通知、遠端 MCP、LAN/cloud 同步仍不是本次實作。未評定 90 分。
