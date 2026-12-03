# シンプル録音 Appプレビュー（日本語 / iPhone）

完成物と検証結果は [REPORT.md](REPORT.md)。ASCへのアップロード・提出・公開は対象外。

## 再制作

1. `xcrun simctl create VoiLog-AppPreview-YYYYMMDD com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max com.apple.CoreSimulator.SimRuntime.iOS-27-0` で撮影専用端末を作る。他担当の端末は停止しない。
2. `xcrun simctl boot "$PREVIEW_UDID"`、`xcrun simctl bootstatus "$PREVIEW_UDID" -b`。この端末のみに `xcrun simctl privacy "$PREVIEW_UDID" grant microphone com.entaku.VoiLogDevelop` を実行。
3. `xcodebuild build-for-testing -project ios/VoiLog.xcodeproj -scheme VoiLog -configuration Debug -derivedDataPath /tmp/voilog-icon-build -destination "platform=iOS Simulator,id=$PREVIEW_UDID" -skipMacroValidation -skipPackagePluginValidation -parallel-testing-enabled NO`。
4. `AppPreviewCaptureUITests` は通常実行時にはskipする撮影専用テスト。`python3 docs/app-preview/capture.py --udid "$PREVIEW_UDID" --output /tmp/voilog-app-preview-capture-NEW` でビルド済みテストの環境変数を有効にし、simctl録画と実操作を実行。出力先は毎回未使用のパスにする。
5. `capture.py` が録画開始時刻、操作ログ、生録画、xcresultを保存する。終了時は録画プロセスだけにSIGINTを送り正常終了させる。素材開始時刻と操作時刻・抽出フレームを見て `edit.json` のカット位置を調整する。
6. `python3 docs/app-preview/render.py /absolute/path/to/raw.mov`、`python3 docs/app-preview/validate.py`。
7. 完成動画全編と抽出フレームを確認。字幕、UIの読みやすさ、保存→一覧→実再生、個人情報・広告の混入を検証する。

実アプリの録音・保存・一覧再生を使用。UI・録音処理・Repositoryのモック置換なし。撮影端末には初回案内完了とプレミアムの既存UserDefaultsを起動引数で設定し、広告非表示の条件は動画内に明記する。課金購入自体は撮影しない。録音対象はデモ用のみで、実顧客データは使わない。

動画音声は意図した無音のAACステレオ。音声の品質・音量を訴求する動画ではない。字幕で操作の意味を伝える。無音AACは256kbps指定でも実ビットレートが下がるため、実測値も検証記録に残す。

## アセット管理

完成MP4・ポスター・検証記録はこのディレクトリに保存。生録画・中間エンコード・xcresult・ビルドログはローカル再制作素材として保管し、巨大なビルド生成物はGitに含めない。保存場所とSHA-256はREPORTに記載する。
