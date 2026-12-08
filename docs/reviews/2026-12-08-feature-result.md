# DL改善 機能実装（2026-12-08）

状態: 機能実装・関連テスト・Debugビルド・シミュレータ画面確認完了。実機はDeveloper Disk Image非対応で代替検証。既存未追跡4項目と保留作業は保全。ストア提出・公開なし。

分担: 場面保存/絞込・検索・練習入口・統合検証をリード、話者振返り/共有と録音指定通知を同スペース担当へ分担し、リードがコード/結果を回収・確認した。

## 途中経過（当時の記録）

- 場面は既存Core Dataのtagsに保存する方式で統合。既存タグと未設定の旧録音を保持し、練習/場面の絞込を追加。
- 検索は保存済み本文・Apple結果・AI結果・議事録へ拡張。結果の種類/抜粋/対象録音名と全文共有を表示、生成APIは呼ばない。
- 話者結果は旧plain textを読める構造化保存を追加。新規AI結果の話者別表示/共有と、AppIntent経由の保存も対応。
- 指定録音のローカル通知を設定/変更/解除し、通知から対象詳細へ遷移。録音中は遷移を保留、対象削除時は通知取消・削除済リンクは案内表示。
- 既存合成会議音声53.75秒で既存APIの認証/upload/transcribe成功、3segments取得。単一音声のため話者ラベルは空。複数話者精度の確認ではない。詳細は `2026-12-08-feature/speaker-api-result.json`。
- Go関連テストは担当実行でPASS。iOS初回テストはCoreSimulator複製失敗で未実行、専用端末を作成し並列複製を無効にして再実行中。

実機候補のiPhoneへ接続確認したが、OS27.3に対し現在のXcodeのDeveloper Disk Imageをmountできず、`The developer disk image could not be mounted on this device`。実機起動・操作は未確認とし、専用iOS27シミュレータで代替。端末情報の原ログは個人識別情報を含むためローカル `/tmp/voilog-growth-device-info.log` のみ。

## 実装内容と保存範囲

- `RecordingScene` は既存tagsのJSON配列に専用キー `voilog.scene.*` を保存する。旧「会議」「練習」タグを勝手に場面へ変換しない。場面変更時も既存の任意タグを維持。場面は1録音1つ、一覧のメニューで設定/変更/未設定に戻せる。旧「練習」タグは練習入口の対象にも含める。
- 一覧に場面絞込・練習録音の入口を追加。練習録音から既存プレーヤーの速度変更・A/B区間指定へ進める。採点は追加しない。
- 検索対象は録音名、保存されたtext/Apple fullText、保存AI本文/segments/summary、保存議事録。種類別に抜粋を表示し、結果タップで対象録音名/結果種類/保存内容と共有を開く。検索中の新規生成・課金・外部送信なし。
- 話者付き結果は既存aiTranscriptionTextへバージョン付きenvelopeとして保存し、旧plain textを読込可能。UI経由/AppIntent経由とも保持。新結果に差し替わった際は古い話者選択をリセット。話者共有に他話者や会議全体の要約を混入させない。
- 通知は既存録音促進通知と別ID `voilog_review_<UUID>`。同じ録音への再設定は同IDを置換、他録音には影響しない。日時はアプリ内のDatePickerでユーザーが指定。通知本文は一般文のみ、userInfoはUUIDだけ。権限拒否/過去日時はエラー表示、設定済みの解除も可能。
- アプリdelegateが通知タップのUUIDを保持し、起動後/復帰時に再生タブの対象録音を再取得して詳細を開く。削除済みは解除可能な案内を表示。録音中はタブを奪わず保留し、完了後に開く。通知のOS依存はテスト用に差替可能にした。

Core Dataモデル・iCloudの同期実装・購入条件は変更していない。場面・構造化AI結果の端末間同期を新規実装したものではなく、既存ローカルメタデータ保存の範囲。現行CloudKit同期はtags/AI結果を送信対象としておらず、この既存制約は残る。新たな外部サービス/契約/課金/ストア更新なし。

## 制約

- 旧保存plain textには話者情報がないため、話者を捏造せず全文表示/共有とする。自動再文字起こししない。
- 新しい構造化保存を旧バージョンへ持ち込んだ場合、旧版がenvelopeをそのまま表示する可能性がある。新版では旧plainも新形式も読み取る。
- 複数話者の実音声精度、実機通知配信/通知タップは未確認。単体テストではpayload/権限分岐/ルーティングを、UI fixtureでは画面操作を検証する。fixtureの通知と音声再生はin-memory/mockであり、実OS通知や実音声の再生確認とは区別する。


## 最終検証結果

- iOS: **関連単体116件 + UI5件 = 121件成功、失敗/スキップ0**。`xcodebuild test` のアプリ/テストターゲットDebugビルドも成功。最終xcresultは `/tmp/voilog-growth-review.xcresult`。Releaseアーカイブ/提出用ビルドは今回対象外。
- [集計JSON](2026-12-08-feature/test-summary.json)、[テストログ](2026-12-08-feature/test.log)、[実行コマンド](2026-12-08-feature/verification-command.txt)。端末は専用Growth-VoiceMemo / iPhone 17 Pro / iOS27.0。元のCI共有端末は変更しない。
- 単体: RecordingGrowthTests、PlaybackFeatureTests、SpeakerReviewFeatureTests、TranscriptionFeatureTests、ReviewReminderTests、VoiceMemoAppIntentsTests、VoiceAppFeatureTests、MeetingMinutesFeatureTests、AIDataSharingConsentTests、PresetTagAndNotificationTitleTests。既存の広告アンロック/プレミアム条件も回帰確認。
- UI5件: 場面変更・練習絞込・速度/A指定、保存議事録検索と全文表示・通知保存解除、保存話者Bの絞込と共有、大文字/横向き、通知権限拒否のエラー表示と編集画面保持。
- [画面11枚一覧](2026-12-08-feature/ui/contact-sheet.jpg)。XCUIScreenの画面全体キャプチャで回収。新規操作は大文字時に縦配置し、重なりを解消。長い録音名自体は既存の省略表示を維持。横向きではリストをスクロールして下部操作へ進む。
- 初回テストのCoreSimulator複製失敗は専用端末で解消。既存の録音完了テストでOS通知サービスが停止した件は、スタック採取で既存の録音促進通知キャンセルへの直接呼出しを確認し、通知依存へ移してテストではno-opに分離。本番のキャンセル対象は従来のD1/D3のまま。最終のVoiceAppFeatureTestsは全11件成功。
- SwiftLint: 対象ファイルにfix/check実施、重大違反0。既存と同種の属性配置等の警告は残る（[対象18ファイルのログ](2026-12-08-feature/lint.log)、最終検査62警告）。テスト用サンプル名も日英カタログへ移し、コミットのローカライズゲートを通常通過。`git diff --check`成功。
- Go: リードも `GOCACHE=/tmp/voilog-speaker-go-cache go test ./... -run 'TestTranscribeWithRetry|TestJoinSegmentText|TestSalvageSegments' -count=1` を再実行し成功。[ログ](2026-12-08-feature/server-tests.log)。
- 実API: [合成会議音声53.75秒の取得結果](2026-12-08-feature/speaker-api-result.json)。既存API全工程200、3segments、話者ラベル空。実在ユーザー録音は使用せず、認証トークン・署名URLは成果物へ保存していない。

ローカライズゲート修正後、サンプル録音名を使う場面/練習・検索/通知UIの2件とDebugビルドを追加で再確認し成功（121件のうち2件を再実行）。[追加確認JSON](2026-12-08-feature/localized-test-summary.json) / [ログ](2026-12-08-feature/localized-test.log)。

## Git反映

着手ベース/反映直前のorigin/main: `34b1230dca41abc5a17d18b19a9f9b965d41d875`。main上で今回の機能・テスト・専用レビュー資料だけをコミット・通常pushした。既存4項目は含めていない。


機能・テスト・検証成果物コミット: **`c4286b0145e56fa9a21578e50f1d27ef98ce323a`**。`git push origin HEAD:refs/heads/main` 成功後、`git ls-remote origin refs/heads/main` が同SHAで一致。PR/force push/タグ/ストア提出/公開なし。コミットのローカライズゲートも通常通過。

同SHAの [iOS CI](https://github.com/entaku0818/VoiceMemo/actions/runs/48075712159) は読み取り確認時 `in_progress`。ローカルの121件成功と、GitHub上の全体CI成功は区別する。後続の本記録追記コミットのpushでもCIが起動するため、最新状態はmainのActionsで確認可能。

コミット後のstatusは着手時からの未追跡4項目のみ。専用Growth-VoiceMemoシミュレータは回収後shutdownし、他タスクの端末は変更していない。
