# WindowGlow

專為 **macOS Dark Mode** 設計的極輕量視窗邊界微光小工具（Menu Bar 常駐，無 Dock 圖示、免額外系統隱私權限）。

當多個深色視窗重疊在一起時，幫助你一眼辨識目前滑鼠指到哪一層視窗、邊界在哪裡，同時保持原生低調質感、絕不刺眼。

## 下載與安裝

支援 macOS 13 以上的 Apple Silicon 和 Intel Mac。

1. 從 [GitHub Releases](https://github.com/Kamiyu94/window-glow/releases/latest) 下載 `WindowGlow-版本號-macOS-universal.dmg`。
2. 開啟 DMG，將 **WindowGlow.app** 拖到 **Applications**。若已啟動舊版，請先從選單列結束。
3. 從「應用程式」啟動 WindowGlow。點選右上角的視窗圖示，就能暫停、調整設定或結束。

此版本採用本機臨時簽章（ad hoc），未經 Apple 公證。macOS 可能阻擋首次啟動。請先確認來源，或依下方步驟自行編譯。

若要核對檔案，將 DMG 和對應的 `.sha256` 放在同一個資料夾，在該資料夾執行以下指令（以 v0.1.2 為例）。

```bash
shasum -a 256 -c WindowGlow-0.1.2-macOS-universal.dmg.sha256
```

## 核心設計

1. **跨層級 Z-Order 兩段式微光**
   - **第 1 層（當前焦點視窗）**：滑鼠在中間閱讀或打字時保持 `0%` 不干擾；靠近四周邊緣或標題列時亮起 `35%`。
   - **第 2、3...N 層（背景重疊視窗）**：滑鼠移到露出區域立即**微亮 `13%`**（確認點下去會選到誰）；靠近它的邊緣或標題列時**加亮至 `35%`**（確認可直接拖曳／縮放）。
   - **邊緣判定**會向外延伸 `5 pt`，並把視窗頂端 `38 pt` 視為標題列。這是依視窗位置估算的範圍，各 App 的實際拖曳和縮放區域可能不同。
2. **真實層級遮擋（Natural Z-Order Occlusion）**
   - 預設將微光邊框插在「目標視窗正上方、更上層視窗正下方」，被上層遮住的部分自然隱藏不穿透（也可在選單切換為「透視完整框線」）。
3. **macOS 原生視覺細節**
   - 採用 `.continuous` 連續曲率圓角、頂光垂直漸層描邊與柔和外光暈，並附帶 `40ms` 跨視窗防抖與平滑淡入淡出。
   - 100% 滑鼠穿透（`ignoresMouseEvents = true`），拖曳視窗時即時鎖定跟隨。

## 自訂邊框（v0.1.2 起）

點選選單列的 WindowGlow 圖示，打開「邊框顏色與亮度…」。用 macOS 調色盤選色，拖曳下方的「線條亮度」滑桿，就能預覽靠近視窗邊緣時的效果。設定會自動儲存。

亮度可調整為原本的 10% 到 200%，預設為 100%。例如調到 150% 時，預設背景微亮從 13% 變為 19.5%，邊緣加亮從 35% 變為 52.5%。實際不透明度最高為 100%，已關閉的區域仍維持關閉。

「微光色調」可切換回預設色或上次的自訂色。「重置為預設值」會清除自訂色，恢復月光白及 100% 亮度。

## 編譯與執行

需要 macOS 13.0+ 與支援 Swift 5.9 以上的 Xcode Command Line Tools (`xcode-select --install`)。

```bash
chmod +x Scripts/build_app.sh
./Scripts/build_app.sh
open build/WindowGlow.app
```

啟動後右上角 Menu Bar 會出現視窗圖示，可隨時調整微亮／加亮強度、感應範圍、線條粗細與色調。

## 製作通用安裝包

```bash
./Scripts/package_release.sh
```

腳本會讀取 `Resources/Info.plist` 的版本號和最低系統版本，編譯 `arm64` 與 `x86_64`，合併並驗證簽章，再將 DMG 和 SHA-256 校驗檔輸出到 `build/`。原有的 `build/WindowGlow.app` 會保留。
