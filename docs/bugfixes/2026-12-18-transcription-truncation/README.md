# 文字起こし打ち切りの欠落防止（2026-12-18）

対象は `server/transcription`。公開デプロイ・iOS/Androidリリースは実施していない。既存未追跡差分、宣伝素材、ローカルmainの未push `ffc3fb9a` を保全し、今回6ファイルのみを最新origin/mainに積む。

## 原因の根拠と確認範囲

本人から同時に2件の `endpoint=transcribe, model=gemini-3.1-flash-lite` のMAX_TOKENS警告が報告された。今回は本番の音声/本文/秘密値を取得していない。その2件が同一要求の再試行だったか、別要求だったか、入力時間・実際の環境変数値は未確認。同じ警告の報告と、本番入力原因の特定を区別する。

修正前のコードで確認したこと:

1. 既定 `TRANSCRIBE_MAX_OUTPUT_TOKENS=65536`、thinking budget既定0。Googleの現行[モデル仕様](https://ai.google.dev/gemini-api/docs/models/gemini-3.1-flash-lite)も出力最大65,536。単純な既定上限増加の余地はない。実環境でこれより低く設定されているかは未確認。過去コードコメントには32,768で35分音声が打ち切られたとの記録があったが、今回はその音声を再測定していない。
2. 全文の二重出力削除（segments連結）は既に実装済み。今回それを新しい対策として数えない。発話量・言語・JSON構造で必要出力長は変わるため「何分まで必ず上限内」という推定はしない。
3. `logGeminiUsage` はfinishReasonを警告するだけだった。`handleTranscribe` は `resp.Text()` しかパーサへ渡さない。そのため、MAX_TOKENSでもJSONが閉じていれば成功する。
4. JSONが壊れていた場合、`transcribeWithRetry` が同じ全音声をもう1回呼び、2回失敗しても `salvageSegments` で閉じた前半だけを返す。既存テストもこの動作を成功として固定していた。2警告はこの経路と整合するが、今回の2件の相関証拠ではない。
5. 長時間音声の分割なし。生成前にGCS元音声を非同期削除。Gemini Fileはdefer削除。失敗後に同blobでやり直すことができない経路だった。
6. iOS `TranscriptionFeature` はHTTP 2xxでdecode後 `_transcriptionCompleted` → done/result/savedTextへ移る。ユーザーの保存操作が `savedRepresentation` をRepository保存へ渡す。Androidも2xx後Doneへ進む。サーバーの前半のみの200応答が「完全な結果」として表示/保存可能だった。非2xxは双方ともfailedで、成功/保存イベントには進まない（コード追跡、今回端末での再操作はしていない）。

[Google finishReason仕様](https://ai.google.dev/api/generate-content#FinishReason)に従い、JSONの構文的成功と生成完了STOPを別々に検査する。

## 変更

- `requireCompleteGeneration`: 候補が1つ、正常STOPの場合だけ受理。MAX_TOKENSは型付きエラーで直ちに別経路へ。valid JSONのprefixでも受理しない。SAFETY/不明/候補なしも成功にしない。usageMetadataが欠けていても検査/警告する。
- 同じ打ち切り入力をそのまま再送しない。3分を超える音声は最初から物理分割。打ち切り/JSON不完全/不正な区間結果は半分ずつへ分割し直す。最小復旧区間30秒、1要求の実GenerateContent呼出し最大64、親480秒（各試行240秒）を維持。transport一時エラーのみ既存の最大2試行。STOPだが壊れたJSONは従来どおり一度再取得し、復旧不能なら小区間へ進む。
- `ffprobe` で実時間を取得し、`ffmpeg` で各区間をデコード後sample単位で切り出す。16kHz/stereo PCM WAV、3分あたり約11.52MB（base64約15.36MB）。入力を時間範囲のプロンプトだけで切ったふりはしない。左/右の両チャンネルを保持。stdout出力で未確定になるWAVのRIFF/data長は、実バイト長で確定してから送信する。元ファイルは既存File API uploadのTeeReaderでprivate tempfileへ保存し、整合性検査後に使用。長音声も元File API upload自体は行う（既存整合性検査を維持するため）。ローカルtempfileは全経路でclose/remove。元入力の上限128MiB、超過は明示413。
- 全区間が正常に完了したときだけ全文を連結。打ち切った親のprefixは破棄し、両方の子の結果に置き換える。途中区間の失敗・タイムアウト・上限超過でprefixを返すことはなく、HTTP502 `TRANSCRIPTION_INCOMPLETE`、元GCS音声は削除しない。nil結果も成功にしない。partial JSONのサルベージ処理自体を削除。
- 区間内時刻を単調性/範囲で検査して録音全体の時刻へ補正。独立生成のA/B話者が同一人物とは限らないため、分割時は `3:00/A` のように区間開始をprefixに付ける。summaryは各正常区間の要約を改行連結（全体を再要約する追加APIなし）。レスポンスの既存フィールド形は維持。
- JSON応答の書き込み成功後にだけGCS削除を要求。書き込みが失敗すれば保持（ネットワーク越しの端末受信完了まで保証するものではない）。失敗時のGCSは既存lifecycle削除対象で、無期限保管を導入しない。lifecycleの現設定は今回変更/再確認していない。
- 音声/本文/UID/オブジェクト名/秘密値を新規ログへ出さない。JSON unmarshalの型エラーにも本文が混ざり得るため、エラー本文をログしない。区間時刻・要求ID・成否・トークン内訳のみを診断に使用。
- Dockerfileへffmpeg/ffprobeとCA証明書を追加、非rootで実行。複数Goファイルをビルドへ含める。

## テストと実測

2026-12-18、Go1.25.5 / macOS arm64 / ローカルffmpegで確認。外部Geminiや本番GCSは呼んでいない。合成ダミー音声だけを使用。

- `GOCACHE=/tmp/voilog-truncation-go-cache go test -race -count=1 ./...`: PASS（全パッケージ、race検出なし）。
- `go vet ./...`: PASS。
- `CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o /tmp/voilog-transcription-truncation-linux .`: PASS。
- `git diff --check`: PASS。
- 回帰: valid JSON + MAX_TOKENSでも拒否、STOP/SAFETY/未指定/候補なし、usageMetadataなし、不正JSONのprefixサルベージ禁止、二回目の正常JSONなら回復、summary欠落/空segmentsの拒否。
- 分割: 360秒合成コールバックで [0,180) の打ち切り → [0,90)+[90,180) で置換し [180,360)へ進む。前半重複なし、時刻0:00/1:30/3:00、話者スコープ分離。
- 原子性: 後半打ち切り/不正JSON/安全性停止/timeoutではresult=nil。キャンセル後に呼ばない。64回上限、fractionalな最終0.5秒の取りこぼしなし、不正時刻の拒否。
- 実音声パイプ: 4秒16kHz stereoの合成WAVを2秒×2へffmpegで物理分割。デコードしたPCMの全バイトを元WAVの対応範囲と照合して一致（境界で音声サンプルの欠落・重複なし、左右チャンネル保持、RIFFサイズの確定）。これは圧縮形式を含む全実音声の認識精度の保証ではない。
- 保存/ログ: 応答書込失敗時に元音声削除が呼ばれない、正常時の応答JSONを検証。ダミー機密本文・型エラー値がログに出ないことを検査。
- Dockerのローカルdaemonは停止中。socket権限外実行でも `Cannot connect to the Docker daemon`。**コンテナイメージのビルド/起動は未検証**。Linux実行形式のビルド成功と区別する。

## デプロイ手順（今回実行しない）

1. このコミットを含むclean checkoutを使用し、`cd server/transcription` で上記Goテスト/vetを実行。ローカルにffmpeg/ffprobeが必要。
2. Dockerが起動しているCI/作業環境で `docker build -t voilog-transcription:truncation-fix .`。イメージ内で `docker run --rm --entrypoint ffmpeg voilog-transcription:truncation-fix -version` と `--entrypoint ffprobe ... -version` を確認。環境変数と既存Secret Manager参照を渡す承認済みstagingで非rootのtempfile書込・短音声/長音声のHTTP疎通・後始末を確認。認証なしで/endpointの成功を確認した扱いにしない。
3. 既存のプロジェクト/リージョン/サービス/秘密参照/IAMを確認して使用。今回資料に秘密値は転記しない。Cloud Runの要求timeout=600s、アプリ親480s、client600sが維持されることを確認。ファイルtmpfsとPCM/JSONバッファ分を考慮し、初回stagingはmemory>=1Gi / concurrency=1を推奨。128MiB上限でも並列処理分のtmpfsを要見積り。これら設定を今回変更したわけではない。
4. 承認後の担当者が既存経路でCloud Runへ新revisionをデプロイする。例えば対象を確認済みの環境で `gcloud run deploy "$SERVICE" --source server/transcription --project "$PROJECT" --region "$REGION"`（repo rootから）。既存認証/IAMを勝手に広げず、モデル/上限/Secret参照を維持する。
5. stagingで短いダミー、3分超ダミー、意図的に低い出力上限で分割復旧、後半強制失敗で非2xx/本文なし/GCS保持を検証。API音声認識/無音区間/圧縮形式・音声境界の聞き取り精度は実サービス確認が必要。上限変更はstagingだけで行う。
6. 段階的にtrafficを移行し、request_id・window start/duration・MAX_TOKENS・completed/failed・latency/トークン消費を監視。問題時は旧revisionへ戻す（旧版では前半だけ成功する問題が再び存在するため影響を評価）。

## ユーザーの復旧と未確認

失敗時、端末の元録音を保全し、通常の再試行で再アップロードできる。GCSもlifecycle期限まで同blobによる認証付き再試行が可能。今回アプリ側は変更せず、iOSは非2xxを既存の再試行案内へ、AndroidはFailedへ進む。時間/回数上限に継続して達する場合は、元録音を短く区切って処理する必要がある。失敗区間以降の永続ジョブ/resumeや、既に旧版で保存された欠けた文字起こしの自動補完は実装していない。旧版がGCS削除済みなら、端末の元録音から再実行する。

モデルがSTOPで意味的に聞き落とすことまでは検出できない。物理分割にsample欠落がないことと、単語が境界をまたぐ場合の認識品質は別。空segmentsは誤って無音と判定して内容を落とすことを避けるため成功にせず、復旧不能なら明示失敗になる（長い無音を含む録音はstagingで要確認）。長時間処理は同期480秒内に収まらなければ全文成功を返さない。実際の35分等でのレイテンシ/品質/課金、本番2警告の入力条件、公開API挙動、実機UI操作、コンテナ実行、Cloud Run稼働確認は未実施。

振り返りcontextの「同じエラー再現と本番原因特定を区別」「SDK呼出し・送信応答・分析等の受信を分離」「main今回分のみ通常push」を適用。参照した共有学びは `/Users/entaku/repository/memo/retrospective/memory.json` の関連項目と注入context。共有メモリへの追記はしていない。

## Git反映

修正コミット `4b3b4ade7b5dc983356b48e9b30910b0cd434999` をorigin/mainへpushし、ls-remoteの一致を確認。[当該SHAのiOS CI](https://github.com/entaku0818/VoiceMemo/actions/runs/50200755247)は確認時in_progress、最終結果は未確認。サーバーのGo回帰テスト/vet/Linuxビルドは上記ローカル結果であり、iOS CI完了と混同しない。この反映記録だけ後続docsコミットで保存する。

## 2026-12-19 本番デプロイ

本人承認済み依頼書 `/Users/entaku/repository/memo/orchestration/tasks/2026-12-19-voilog-truncation-deploy.md` に基づき実施。3d95ab6d（修正4b3b4adeを含む）のgit archiveを/tmpへ展開し、通常checkoutの差分を保全した。

- project `voilog` / region `asia-northeast1` / service `voilog-transcription`。
- Cloud Build `b0c8ab68-af0c-4d74-a6df-9501539d9bf9` 成功。Dockerfileのffmpeg/CA導入と非rootイメージのビルド成功。image digest `sha256:1dce39a71c31ef872c170068abf50d217af9138524cd3791a12f6215f59ca637`。
- 旧revision `voilog-transcription-00027-sfs` → 新 `voilog-transcription-00028-pab`。無配信で起動後、health 200 / 未認証transcribe 401を確認し、新revisionへ100%移行。公開URLのhealthも200、latestReadyとtrafficを再読取確認。
- IAM/既存Secret参照/モデル維持。timeout600秒維持。memory512Mi→1Gi、concurrency80→1。128MiB元ファイルと分割PCM等の同時メモリ消費を抑えるため。
- 分離ソースの `go test ./...` PASS。初回sandboxではlocalhost bind制約で失敗、制限外再実行で成功。
- 未確認: 安全な既存Firebase認証付き検証経路が見つからず、実APIダミー音声/分割経路/認識品質は未検証。ffmpeg/ffprobeのコンテナ内コマンド実行・実分割も未検証。ビルドと起動成功を文字起こし成功とは扱わない。
- rollback: `gcloud run services update-traffic voilog-transcription --project voilog --region asia-northeast1 --to-revisions voilog-transcription-00027-sfs=100`。旧版の部分結果成功問題が戻る点に注意。現revisionのmemory/concurrency設定は次回deploy時に再評価。

デプロイ追記のGit反映コミット: `b748895274012be9413178b10559c8d1ae7071f7`。最新origin/mainから隔離checkoutでREADMEだけを反映。後続コミットはこのSHAの記録のみ。
