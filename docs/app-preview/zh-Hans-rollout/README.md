# 简体中文讲义复习预览 / ローカル制作手順

成果物は `assets/voilog-zh-Hans-lecture-iphone.mp4`（24秒）。日本語の既存動画には書き込まない。対象版1.17.6と同一製品ソースの既存Debug Simulatorアプリを操作する。課金状態は既存UserDefaultsでプレミアム表示を選び、動画内で条件を注記する。録音・保存・再生・AB・変速のモックは使わない。

1. 前回からの専用Simulator `01E26842-E3FE-4883-93EF-E3C6CD5C1A30` を使用。他担当の端末は停止しない。既存のマイク許可を利用し、新たな音声権限を操作しない。
2. 製品アプリは `/tmp/voilog-icon-build/Build/Products/Debug-iphonesimulator/VoiLog.app` の既存ビルド。`harness/` は撮影用独立Xcodeプロジェクトであり、製品の `ios/` を編集・ビルドしない。`PreviewHost` はXcodeのUIテストに必要な空ホストで、実際には `com.entaku.VoiLogDevelop` を開く。
3. `xcodegen generate --spec docs/app-preview/zh-Hans-rollout/harness/project.yml`。
4. `xcodebuild build-for-testing -project docs/app-preview/zh-Hans-rollout/harness/PreviewCaptureHarness.xcodeproj -scheme PreviewCapture -destination 'platform=iOS Simulator,id=01E26842-E3FE-4883-93EF-E3C6CD5C1A30' -derivedDataPath /tmp/voilog-zh-harness-build -jobs 2`。
5. `capture.py` の出力先を未使用の `work/capture-N` へ設定して実行。既存の本件専用ダミーだけを「更多」→「删除」で整理してから、zh-Hans・zh_CNで実操作する。日本語素材ファイルは削除しない。録画終了はプロセスへSIGINTを送り正常終了。
6. 元動画の実フレームを見て `edit.json` のカット位置を確認。初回キーボードの英語の案内は採用カットから外す。入力側シークとfpsのstart_time指定を使う。不要な待機と一部入力をカットし、各ショットは1倍速。アプリの再生速度変更はUI操作によるもの。
7. `python3 docs/app-preview/zh-Hans-rollout/render.py`。H.264 High@4.0、886×1920/30fps、BT.709、無音AAC/48kHz/ステレオ。符号化256kbps指定でも無音AACの実ビットレートは下がる。
8. `python3 docs/app-preview/zh-Hans-rollout/validate.py` と `frames.py`。全デコード・ffprobe・96抽出フレーム・代表PNGとポスターを確認。
9. Chrome拡張を優先して再生確認。接続ホストが使えなければネイティブChrome CUAで `review.html` を開き、24秒の終端まで再生する。Playwrightは使わない。

計測の読取SQLと結果は `evidence/`、修復設計は `MEASUREMENT-DESIGN.md`。`measurement-scope.patch` は未適用の差分案。BigQueryの一時クエリ結果だけを読み、永続表/ビュー/定期実行や製品SDK変更は行わない。ASCは状態のGETのみ。制作物のアップロード、提出、公開、commit/pushは行わない。
