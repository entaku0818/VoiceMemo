# シンプル録音 機能計測（2026-12-08）

状態: 固定属性の計測実装・関連79単体/5UI（84件）・Debugビルド成功。live SDK adapter明示後の9単体/3UIも再確認成功。SDKローカルイベント処理とHTTP 204を確認したが、DebugView反映は未確認。既存未追跡4項目・保留作業は保全。ストア公開なし。

## 経路と送信データ

既存 `FirebaseAnalyticsClient.logEvent` → 既存Firebase Analytics SDKを再利用。新SDK/契約/課金/ユーザーID設定なし。`RecordingGrowthEvent` は閉じたenumからイベント名と文字列属性を生成する。全イベントの `schema_version=1`。既存のrecording_started/completed/savedやplaybackイベントを重ねて送らない。

録音名、録音UUID、検索語、文字起こし/議事録/共有本文、話者ラベル、任意タグ、URL、日時、エラーメッセージはカスタムイベントへ含めない。UUID/検索語は画面遷移・ローカル重複抑止にのみ使う。結果数は0/1/2〜5/6以上のbucketで、件数そのものを送らない。SDKが従来収集する自動パラメータやアプリインスタンス識別子まで無くしたという意味ではない。

SDKのcollection/consent設定は変更・強制有効化しない。コード内に今回の `setAnalyticsCollectionEnabled` / `setConsent` 追加はない。SDKの停止設定下では同じ既存経路の送信が止まる。既存アプリ独自の計測同意/停止UIは確認できず、今回追加していない。録音のクラウド送信同意とAnalyticsは別の経路で、AI同意をAnalytics同意として流用しない。

## イベント表

| イベント | 固定属性（schema_version以外） | 発火点・解釈 |
|---|---|---|
| recording_scene_set | scene=unset/conversation/meeting/voice_practice/presentation、outcome=applied | 実際に異なる場面へ変更した時。ローカル状態へ適用し既存保存経路を呼ぶ。保存APIがVoidのため永続保存の成功ACKではない |
| recording_scene_filtered | filter=all/unset/practice/conversation/meeting/voice_practice/presentation | Pickerの実変更のみ。同じ値の再通知は送らない |
| recording_search_executed | result_bucket=none/one/few/many | 空でない検索のキーボード確定、または結果タップ時に未確定なら直前に1回。bucketは場面/時間フィルタ適用後の録音件数 |
| recording_search_result_opened | source=title/transcript/aiTranscript/minutes | 有効な検索結果の明示タップ。対象がなくなった/不一致なら送らない |
| practice_playback | scene=voice_practice/presentation/legacy_practice、outcome=requested/completed/failed | 練習録音の一覧から開始/再開操作でrequested。プレーヤー完了の戻り値でcompleted/failed、例外でfailed。キャンセルは失敗にしない。requestedは音が実際に聞こえた証拠ではない |
| speaker_review_filtered | selection=all/identified/unassigned | 話者選択が変わった時。実際の話者名/A/B等は送らない |
| speaker_share_started | selection=all/identified/unassigned | 明示共有操作で1回。二重タップ/表示中の再通知は抑止 |
| speaker_share_finished | outcome=completed/cancelled/failed | UIActivityViewControllerの完了ハンドラだけを根拠とする。シートを閉じただけではcompletedにしない。completedはOSが報告するコピー等の操作完了で、受け手への配達確認ではない |
| review_reminder_scheduled | operation=set/update、outcome=success/permission_denied/invalid_date/system_failure | ユーザーの保存試行ごと。successはOS/注入clientの登録APIが正常終了したこと。実通知の配信成功ではない |
| review_reminder_cancelled | outcome=requested | ユーザーの解除操作のみ。録音削除の内部キャンセルでは送らない。OS APIがVoidなので成功ACKではない |
| review_reminder_opened | outcome=success/missing/deferred | pendingルートを消費して対象存在確認後、または録音中の保留時。同じ保留対象への重複通知は抑止。successは対象詳細を開く状態へ遷移したこと。通知配信数ではない |

`legacy_practice` は旧固定タグ「練習」だけを表す固定カテゴリ。任意タグの値ではない。検索文字の各キー入力、SwiftUI body/onAppear、通知設定の読み込み、話者結果の再描画では発火させない。同じ検索の連続確定は抑止し、検索語/場面/時間条件が変われば次の確定を別操作とする。イベント送信処理は画面描画に置かず、Reducerの確定Actionまたは副作用の完了点へ置いた。

共有はShareLinkから既存ShareSheetへ移し、完了ハンドラを追加した。従来のShareSheet利用箇所には既定nilで影響しない。完了待ちフラグはシート表示フラグと分け、dismiss→完了の順でも完了を捏造・二重計測しない。OSからコールバックが得られない中断ではfinishedは観測不能。

計測テストで再生失敗後の既存timerが残ることを検出し、playbackFinished時に既存cancellable effectを停止するよう修正。新しい計測のためにtimerや再描画を回数として利用しない。

## ファネルの読み方

イベント総数をそのままDLや録音単位のCVRにしない。今回の属性だけでは同じ録音・同じ検索語の厳密な紐付けはできない（識別子を送らない設計）。既存SDKのアプリインスタンス/セッションを集計内部で使い、出力は集約値のみとする。

1. **録音後の利用**: 既存recording_started → recording_completed → recording_savedを起点に、同一セッションまたは事前に定めた7日以内でscene_set(applied)、practice_playback(requested)、検索、共有、通知設定への到達を順序付きで比較。録音個体ではなく利用者/セッション単位の導線採用率。
2. **検索**: 検索を確定したセッション数 → none以外を含むセッション数 → その後search_result_openedがあるセッション数。複数検索があるため、生のopen件数/execute件数を1検索ごとの正確なCTRとは呼ばない。
3. **練習**: practiceフィルタ/場面選択 → practice_playback(requested)。completed/failedはプレーヤー呼出しの観測結果で、音声品質や練習達成を保証しない。ABリピート/停止/新しい録音への切替によるキャンセルを失敗に混ぜない。
4. **話者共有**: speaker_review_filtered → speaker_share_started → finished(completed)。cancelled/failed/未観測は分ける。OS完了は相手側での受信・読了とは別。
5. **振り返り**: reminder_scheduled(success)の採用率と失敗内訳 → reminder_opened(success/missing/deferred)。通知IDを送らないため設定1件ごとの開封率・配信率は出せない。deferredの後にsuccessとなることはあり、別人・別通知と決めつけない。
6. **再利用**: 各機能を使った同一インスタンスの別セッション/別日における再度の操作を集計する。同じ録音の再利用や同じ話者の再利用とは断定しない。D1/D7は日付定義と観測成熟期間を固定する。

既存 `scripts/analytics/first_recording.sql` / `country_cohorts.sql` に合わせ、公開済みの計測搭載版・公開時刻・production bundle・観測期間を明示し、debug_mode/firebase_debugと開発bundleを除外する。欠測/収集停止/未成熟期間/分母0はゼロ成功率にしない。現在は未配信の開発版なので、DL改善や一般利用者の採用率・再利用率は判断しない。今回の検証トラフィックも効果集計から除外する。

## App Privacy差分

[公開ストア](https://apps.apple.com/us/app/id6443528409)の現行構造化データを取得した結果、TrackingとNot Linkedの表示カテゴリはIdentifiersのみ。[取得要約](2026-12-08-feature-analytics/public-privacy.json)。HTML全体に別の分類名が含まれるかではなく、当該アプリのprivacyTypesを抽出した。

今回の固定属性でも「機能操作・成否」の利用状況データが増える。[Appleの定義](https://developer.apple.com/app-store/app-privacy-details/)のUsage Data / Product InteractionとAnalytics目的について、既存のSDK識別子との関連・用途も含め申告照合が必要。既存の `docs/app-preview/zh-Hans-rollout/PRIVACY-CHECK.md` にある不足が解消したとは扱わない。新たに録音本文/検索履歴本文/録音IDを送るものではないが、「固定属性なので申告差分なし」とは判定しない。App Privacy回答変更/Publishは行っていない。

## 検証と受信

- SDK呼出し: `RecordingGrowthAnalyticsTests` のspyで固定payload、キー入力/連続確定の抑止、検索確定→結果open順序、場面同値、プレーヤー成功/失敗/一時停止、話者共有の二重完了/順序、通知の成功/失敗分類/解除/ルーティングを検証。録音名・UUID・本文・話者名・任意エラーのsentinelがpayloadに現れないことを確認する。
- 実SDK: DEBUG専用fixture引数 `--growth-analytics-sdk-probe` の時だけ既存Firebaseを構成。`-FIRDebugEnabled`で合成サンプルのUI操作を実行する。通常fixtureは既存どおり外部送信なし。収集設定は変更しない。
- 受信: ログイン済みの既存voilogプロジェクト / GA4 property336479548のDebugViewをChromeで開いた。開始時も実操作後も開発端末0・待機中を表示。Firebase内とGA4 property全体の両DebugViewを確認した。SDK logEvent呼出し、SDKローカルログ、HTTP送信、DebugViewの受信表示は別の証拠として扱う。
- [Firebase DebugView手順](https://firebase.google.com/docs/analytics/debugview)。debugイベントが通常レポート/BigQueryへ含まれるかはproperty設定にも依存するため、既存の開発トラフィック除外条件を維持する。

## Git

着手時 main / origin/mainは `c48136d8d1afac50b51744fb576a5496970541c6`。今回差分だけを必要検証後commit/push済み。全体CIは起動/状態を記録し、長時間は無制限に待たない。PR・ストア公開・審査提出なし。


### 最終検証結果と受信の段階

| 段階 | 結果 | 根拠 |
|---|---|---|
| fixed payload / SDK呼出しのspy | PASS、関連79単体。新規計測テスト9件を含む | [84件の結果JSON](2026-12-08-feature-analytics/test-summary.json)、[ログ](2026-12-08-feature-analytics/test.log) |
| UI・Debug build | PASS、場面/検索/練習/共有コピー/通知/拒否/大文字等の5UI | 同上。専用Growth-VoiceMemo、iPhone17Pro / iOS27.0。実機は先の機能作業と同じDDI非対応で未実施 |
| 明示live SDK adapterの追加確認 | PASS、9単体+3UI（上記の再実行、ユニーク件数へ加算しない） | [追加JSON](2026-12-08-feature-analytics/sdk-test-summary.json)、[追加ログ](2026-12-08-feature-analytics/sdk-test.log)、[コマンド](2026-12-08-feature-analytics/sdk-test-command.txt) |
| SDKローカル処理 | recording_scene_set / recording_scene_filtered / speaker_share_finished をログで確認 | [識別子を除いたSDKログ要約](2026-12-08-feature-analytics/sdk-transport.log) |
| SDKネットワーク送信 | I-ACS023044、Successful upload / HTTP204を確認 | 同上。SDK collection enabledもログで観測したが、本作業から設定を有効化したものではない |
| DebugViewのイベント表示 | **未確認**。開発端末0・イベント待機中 | [確認証拠JSON](2026-12-08-feature-analytics/receipt-evidence.json)。Firebase内/GA4 property336479548全体で確認 |

HTTP204は送信先の応答で、各カスタムイベントがGA4のDebugView/レポートへ保存・表示された保証ではない。全11イベントの実受信が確認できたとは報告しない。受信反映が見えない原因は未特定で、開発bundleと既存Firebase設定のbundle不一致警告、実行環境/反映遅延等を本番障害の原因と断定していない。既存の収集/同意設定を迂回していない。SDK自動パラメータ・識別子を含む生ログは/tmpへ一時採取し、要約後に削除。成果物には固定名/状態だけを残した。

SwiftLint fix/check実施、重大違反0（既存と同種の警告は残る。[ログ](2026-12-08-feature-analytics/lint.log)）。`git diff --check`成功。テスト中の再生失敗timer残存を修正後、全79単体が再成功。共有コピーのUI要素はButtonではなくCellであることをキャプチャ/階層で確認してテストを修正し、実コピー完了操作も成功した。これを任意の送信先への配達成功とはしない。

今回の計測搭載版はストア未配信。一般利用者の利用/成功率/再利用率/DL効果は未観測であり、推測値を置かない。次の配信時にはApp Privacy照合と計測搭載公開版/公開時刻の確定、DebugView等で残るイベントの受信確認を区別して行う。

検証後、専用シミュレータで `-FIRDebugDisabled` / `-noFIRAnalyticsDebugEnabled` を指定して検証モードを解除し、アプリ・端末を停止した。収集/同意設定は変更していない。


計測実装/検証成果物コミット: **`61d8e9c5d0c6c16ab51cc9b28d688c829e07a94c`**。通常push成功後 `git ls-remote origin refs/heads/main` が同SHAで一致。既存未追跡4項目だけが残り、今回差分へ含めていない。コミットのローカライズゲートも通常通過。

同SHAの [iOS CI](https://github.com/entaku0818/VoiceMemo/actions/runs/48082630798) は確認時 `in_progress`。ユーザー指示に従い、全体CIを無制限に待たず、ローカル成功と区別して結果を返却する。このSHA記録の後続コミットでもCIが起動し得るため、最新mainのActionsを参照する。
