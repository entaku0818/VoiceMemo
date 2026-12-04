# VoiceMemo 中国向けローカル制作・読取調査

2026-12-03 承認後の実行中記録: **計測修復をmain反映・検証済み、1.17.7(36)審査提出済み。ただしApp Privacy訂正確認とUI確認が未完了**。

- `scripts/analytics/first_recording.sql`: 本番bundle/debug除外、版・公開時刻・成熟期間の既存条件維持、24hの上端を半開区間へ統一。memo既存SQLにも同じ内容を適用した（memoのcommit/pushは対象外）。
- `scripts/analytics/country_cohorts.sql`: 対応版リストと日付を引数化、国は初回値固定、確定日次欠落時は率をNULL。新規製品イベント・録音内容の送信なし。
- 実SQLを合成BigQuery一時テーブルで10条件検証成功。本番SELECTも成功し、中国の24h保存4/5、D1=1/5、全版D1=12/48・D7=3/38が一致。[修復検証](zh-Hans-rollout/evidence/resumed/measurement-repair-validation.json)。
- ASC Asset Libraryの動画処理・5秒ポスター生成が完了。動画ID `d6800018-0107-80d9-8123-19c0bcf592f7`、Apple判定仕様886×1920・23–30fps、警告/エラーなし。実際の[ASC生成ポスター](zh-Hans-rollout/evidence/resumed/asc-poster-5s.png)を目視確認。
- 独立素材審査は可能だが、標準ページの公開済版へ配置はできないため、新規1.17.7が必要。[公式素材単独審査](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-assets-from-asset-library)、[公式配置制約](https://developer.apple.com/documentation/appstoreconnectapi/placing-assets-on-your-app-store-surfaces)。製品機能は公開1.17.6から変更せず、1.17.7(36)の版番号と3言語の素材追加説明のみ。
- 最初の自動承認レビューは新規版/自動公開範囲が不明確として拒否。本人の補足「最小版審査提出のみ、MANUAL、公開なし」を根拠に再審査が許可された。Apple APIの分析用キーではMANUAL更新が409だったが、既存正式リリース認証で200となり、GETで **releaseType=MANUAL** を確認済み。[読戻し](zh-Hans-rollout/evidence/resumed/manual-release-readback.json)。公開操作は実行しない。
- UIはChromeのサインイン期限切れで本人ログイン待ち。共有archiveは他担当と排他調整し、専用DerivedData/jobs2でarchive/export成功、ロック解放を他担当へ通知済み。

### 承認後の追加証跡

- 計測/素材commit: `52034d81c8eff3c2bf74c8b6a2d8b18ea31ffdcf`。審査用ソースcommit: `b4edbf9997e0f1124b1edc0f418f475d834b92be`。`origin/main` と `v1.17.7` タグを同SHAへpushし、`git ls-remote` で一致確認済み。[Git証跡](zh-Hans-rollout/evidence/resumed/git-push-verification.json)。
- 署名archive/export成功。IPA `/tmp/voilog-international-release/export/VoiLog.ipa`、32,247,078 bytes、SHA256 `64e9371ed153bd9f37aeae6642f052cd746c4dcedd919994cc6d23c85f8d5d6e`。ビルド・生ログはcommitせず、[検証要約](zh-Hans-rollout/evidence/resumed/archive-validation.json)と[配信対象差分](zh-Hans-rollout/evidence/resumed/release-scope.json)を保存。
- IPA upload成功: 2026-12-03 23:31:09 JST、Delivery UUID `19f8a2ea-50ff-47e7-8dba-934d82a09c4f`。[受領証跡](zh-Hans-rollout/evidence/resumed/upload-receipt.json)。Apple側のビルドはVALID。Fastlaneでbuild36を選択し、23:37:43 JSTに審査提出成功。版・動画ともWAITING_FOR_REVIEW、releaseType=MANUALをAPIで再確認。[提出受領](zh-Hans-rollout/evidence/resumed/fastlane-submission-receipt.json)、[版の読戻し](zh-Hans-rollout/evidence/resumed/review-version-readback.json)。
- 新規版の全50言語について既存素材と順序が一致。追加はzh-Hans動画1本のみ、placement `ab800018-0107-80d9-8f36-47f5c14c9725`。日本語PPOはPREPARE_FOR_SUBMISSIONで不変。[全言語比較](zh-Hans-rollout/evidence/resumed/placement-validation.json)。
- ソースSHAの[iOS CI](https://github.com/entaku0818/VoiceMemo/actions/runs/47127208129)はキュー待ちの後、後続報告pushによりワークフローの `cancel-in-progress` でcancelled（CIテスト未実行）。self-hosted runner `entaku-mac-VoiceMemo` はoffline。最新mainのCI結果も未確認で、ローカル成功と区別する。[CI記録](zh-Hans-rollout/evidence/resumed/main-ci.json)。

### 追加提出チェック: App Privacyの申告不足を確認、完了判定を保留

公開JP/US/CNページは「収集なし」ではなく、Identifiers / Device IDを追跡・Analytics・広告等に使う申告だった。ただしカテゴリはIdentifiersのみ。受信済みGA4操作イベントに対応するUsage Data / Product Interaction、起動時に有効なCrashlyticsと実archiveのmanifestに対応するDiagnosticsが公開値にない。広告SDKの追加種別、RevenueCat Purchase History、Linked/Trackingの分類も最終照合が必要。

**審査提出済みでも、App Privacy整合済み・全体完了とはしない。** 現在の提出IDは `f2e4306c-d697-4293-b87b-1b9efc50782c`、公開はしていない。今回の追加指示では公開申告の書換え/Publish/正確性同意や審査取消しは行わず、MANUALを維持してハブへ不足を返す。訂正確認まで追加提出・公開を止める。

[App Privacy照合表・本人操作が必要な正確な場所](zh-Hans-rollout/PRIVACY-CHECK.md)に、公開実値、SDKバージョン、実archiveのmanifest、確認済み/未確認の境界を記載した。本人ログイン後は **Apps → シンプル録音（6443528409）→ App Privacy → Data Types/Edit → Product Page Preview/See Details** で回答を照合し、内容確認後に必要な申告訂正のPublishを行う必要がある。審査待ちと動画/5秒ポスターのChrome UI確認も未実施。**Release This Versionは押さない。**

以下はローカル制作時点の記録。ASC未変更・未適用等の記載はその時点の履歴であり、最新状態は上記および追記を参照。

---

2026-12-03 / 状態: **ローカル成果物完成、ハブの実物確認待ち**。中国・講義復習は未検証仮説であり、獲得増加の実績ではない。今回の自動承認レビュー拒否後の限定範囲に従い、ASC書込・アップロード・提出・公開、製品コード変更、commit/pushは実行していない。

## 完成物

以下はすべて `/Users/entaku/repository/VoiceMemo/` 内の実ファイル。

|成果物|絶対パス|
|---|---|
|完成動画・24秒|`/Users/entaku/repository/VoiceMemo/docs/app-preview/zh-Hans-rollout/assets/voilog-zh-Hans-lecture-iphone.mp4`|
|推奨ポスター・録音5秒|`/Users/entaku/repository/VoiceMemo/docs/app-preview/zh-Hans-rollout/assets/poster-5s.png`|
|代替ポスター・AB18秒|`/Users/entaku/repository/VoiceMemo/docs/app-preview/zh-Hans-rollout/assets/poster-18s.png`|
|既存JAとの比較シート|`/Users/entaku/repository/VoiceMemo/docs/app-preview/zh-Hans-rollout/assets/comparison.jpg`|
|6場面一覧|`/Users/entaku/repository/VoiceMemo/docs/app-preview/zh-Hans-rollout/assets/storyboard.jpg`|
|ローカル再生ページ|`/Users/entaku/repository/VoiceMemo/docs/app-preview/zh-Hans-rollout/review.html`|

[完成MP4](zh-Hans-rollout/assets/voilog-zh-Hans-lecture-iphone.mp4) / [比較画像](zh-Hans-rollout/assets/comparison.jpg) / [場面一覧](zh-Hans-rollout/assets/storyboard.jpg)。素材・証跡のハッシュは [delivery-manifest.json](zh-Hans-rollout/evidence/delivery-manifest.json) に収録。

MP4 SHA256: `ef2d61e162e46ca732be5156d9a490a06532f493958e42cfd5ceee26500153cf`。

## 内容と現行機能の照合

公開版1.17.6と同じ製品ソースの既存Debug Simulatorアプリを、簡体字UI・中国地域設定で実操作した。ダミー名は「课程笔记：重点复习」。講義音声の実演や利用者の録音は含めず、配信音声は意図した無音。日本語動画への字幕差替えではない。

|時間|簡体字字幕|意味・実操作|
|---|---|---|
|0–2.5秒|课堂重点，录下再复习|授業の要点を録音して復習／録音準備|
|2.5–6.5秒|一键开始，专注听课|ワンタップで開始し授業に集中／実録音|
|6.5–10秒|命名保存，方便查找|名前を付け保存して探しやすく／入力・保存|
|10–12秒|打开录音，马上回听|録音を開いて聞き直す／一覧から再生|
|12–18秒|设置 A-B，反复听重点|ABを設定して要点を反復／A=2秒、B=4秒|
|18–24秒|点击变速，慢速复习|変速を押してゆっくり復習／0.5倍速|

録音・保存・再生・AB・速度変更は現行の実機能。`PlaybackFeature` のAB/変速処理には有料制限がなく、`AudioPlayer` はrate変更を有効化している。広告非表示だけは既存設定でプレミアム表示を選択し、全場面に「无广告界面需高级版」（広告なし画面には上位版が必要）を注記。購入処理の実行・検証ではない。字幕の意味は上表と既存公開簡体字説明に照合したが、母語話者の校閲は未実施。

独立撮影ハーネスは `zh-Hans-rollout/harness/` のみ。空のテストホストではなく実アプリ `com.entaku.VoiLogDevelop` を操作し、録音・保存・再生のモックは使っていない。専用Simulator `01E26842-E3FE-4883-93EF-E3C6CD5C1A30` を使用し、他担当の端末を停止していない。既存マイク許可を再利用し、新しい音声権限操作は不要だった。撮影データは専用端末の本件ダミーに限定した。

## 検証結果

- UIテスト1件成功。13秒の録音保存、再生、AB設定、0.5倍表示を確認。無操作中の再生時刻で自動巻戻りを2回検出し、AB反復を実動作で確認した。[機能検証](zh-Hans-rollout/evidence/ui-functional-validation.json)、[操作ログ](zh-Hans-rollout/evidence/test.log)。
- 24.000秒、886×1920、CFR30fps・720フレーム、H.264 High@4.0、progressive、yuv420p、BT.709、映像10–12Mbps、500MB未満。AAC・48kHz・2ch、トラック有効。ffprobeと全デコード検査は全項目成功。[検証JSON](zh-Hans-rollout/evidence/validation.json)。
- 4fpsで96フレームを抽出し、timeline全5枚と代表原寸PNGを目視。初回キーボードの英語案内を採用カットから除き、簡体字入力・UI、字幕が操作部を覆わないことを確認。比較シートは速度表示の遷移中を避け21秒の安定フレームを採用。[timeline入口](zh-Hans-rollout/evidence/timeline-1.jpg)。
- Chrome拡張の接続ホストが使えなかったため、ネイティブChrome操作で最終ハッシュの動画を0秒から終端「24.00 / 24.00 秒 — 全片播放完成」まで再生確認。Playwright未使用。[再生証跡](zh-Hans-rollout/evidence/browser-playback.json)。
- [Apple公式仕様](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications/)を当日再確認。無音AACは256kbps指定でも実測約2.3kbpsに下がるため、ASCのサーバー受入まで確認済みとはしない。アップロードは未実施。実機での音質確認・母語話者校閲も残る。

既存日本語動画 `docs/app-preview/assets/voilog-app-preview-ja-iphone.mp4` は保持。SHA256 `ccc1c681d8fdd09c549277076777eff039b9f2efcaa50b621c32d134d45a2a33` は一致する。

## 国・用途の根拠と計測

[前回の読取調査](INTERNATIONAL.md)の11月基準値は、App Downloads Standard / Counts / **First-time download**。世界379件、日本64件、海外315件（83.1%）、中国53件、うちApp Store検索48件。379は総DLでも再DL込みでもない。再DL52件を加えると431件。中国は既存検索獲得があり、公開簡体字UI/説明のAB・0.5–2倍速と講義復習が整合するため今回の候補にした。講義用途の実需要はまだ確認できていない。

GA4 `336479548`、iOS stream `4133035803` を読取。開発bundleも同じ出力に存在するため、本番 `com.entaku.VoiLog` 限定・debug除外で再集計した。日次エクスポートは11/1–12/2連続。プロパティ時刻はUTC+9。D+3補完を考慮し今回は11/29までを確定扱いとする。

|中国のコホート|first_open数|24h初回保存|D1|D7|
|---|---:|---:|---:|---:|
|11月・全版|52|未計測の旧版を含むためNULL|12/48（25.0%）|3/38（7.9%）|
|公開時刻以降の1.17.5/1.17.6|9|4/5（80.0%）|1/5（20.0%）|対象0件、NULL|

率の分母は窓が確定したインスタンスのみで、first_open総数とは違う。24h保存は同じインスタンスの `[first_open, +24h)`、D1/D7は初回翌日/7日後の暦日の `session_start` または `user_engagement`。国は初回の `geo.country` に固定。ASC Territoryの53DLと同じ人・定義ではなく、53を保存率の分母にしない。小標本かつ別コホートなので、版間差や今回の動画効果は判定できない。再インストールによるID変化、同じ版のTestFlight混在を完全分離できない限界もある。

`recording_saved` は本番中国にも受信済み（11/1–12/2の1.17.5で166イベント、1.17.6で20イベント）。これは繰返し保存を含む回数であり初回保存人数ではない。Core Data保存成功直後に送信し追加パラメータはnil。録音内容・タイトル・文字起こしは送らない。今回のクエリ結果も集約値だけで個人IDや録音内容は出力していない。[受信SQL](zh-Hans-rollout/evidence/event-receipt.sql)、[受信結果](zh-Hans-rollout/evidence/event-receipt.json)、[コホートSQL/定義](zh-Hans-rollout/evidence/cohorts.sql)、[結果](zh-Hans-rollout/evidence/cohorts.json)。

最小修復は製品イベントの追加ではなく、**集計の本番bundle限定・debug除外・対応版/公開時刻/成熟期間の分離**。[設計案](zh-Hans-rollout/MEASUREMENT-DESIGN.md)と[未適用パッチ](zh-Hans-rollout/measurement-scope.patch)を作成し、コピーに対するdry-runのみ成功。永続表・ビュー・定期実行・製品コードへの適用はない。集計結果は分子≦分母、国別合計一致、未成熟D7=NULL、日次連続を検査済み。[検証](zh-Hans-rollout/evidence/measurement-validation.json)。計測対応版のD7は最速で12/7 00:00 JST以降、必要日次の到着確認後に再集計可能。保存はメタデータ永続化の代理指標で、音声品質の成功を意味しない。

## ASC状態と検証台帳

GETで確認した公開版は1.17.6、READY_FOR_SALE（新状態READY_FOR_DISTRIBUTION）、公開日時 `2026-11-30T09:41:57Z`。現行zh-HansのApp Preview setは0。次版のPREPARE_FOR_SUBMISSION / WAITING_FOR_REVIEW / IN_REVIEW / PENDING_DEVELOPER_RELEASEは各0。既存PPO「JA Simple Recording Listen Back 2026-11-30」はPREPARE_FOR_SUBMISSIONのまま。今回の素材やPPO保存はしていない。[ASC読取証跡](zh-Hans-rollout/evidence/asc-read-state.json)、[次版状態](zh-Hans-rollout/evidence/asc-next-state.json)。

今回の掲載日時・提出日時・アップロード日時・掲載版・実装commitはすべて **null（未実施）**。制作時の基点HEADは `d888105986e5a6e964c314a6085d5cb9e5b7d7ec`。[検証台帳](zh-Hans-rollout/experiment-ledger.json)には対象国/用途/基準値/変更候補を記録。将来公開が承認された場合は実際の掲載日時を起点に、同じ長さの成熟済み30日で中国新規DL・検索新規DL・流入構成を比較し、アプリ版変更も併記する。GA4の初回保存/D1/D7は別系列で同一コホート定義を維持する。

今回はローカル成果物と読取証跡をハブへ返す段階。ハブの実物確認、母語話者校閲、将来の公開範囲承認、ASC受入と実際の掲載確認、成熟後の再計測が残る。製品変更を要しない設計のため、新規製品ビルドやストア提出用アーカイブは作成していない。再現手順は [README](zh-Hans-rollout/README.md)。

## 2026-12-04 タイトルからAI表記を削除

本人方針「タイトルにAIを付けない」に従い、審査中App Infoのen-US名を `Simple Voice Recorder AI Notes` から **Simple Voice Recorder & Notes**（29文字）へ変更。ASCのPATCH/GETで反映を確認し、50言語すべてのタイトルにAI/ＡＩ表記がないこと、変更フィールドがen-USのnameだけであることを照合した。審査取消しや再提出は不要で、1.17.7(36)はWAITING_FOR_REVIEW、releaseType=MANUALのまま。公開はしていない。ローカル `fastlane/metadata/en-US/name.txt` も同じ名称へ更新し、今後もタイトルにはAI表記を付けない。App Privacy訂正/UI確認の未完了ゲートは継続。

[変更前](title-without-ai/before.json) / [50言語・審査状態の読戻し検証](title-without-ai/verification.json)。
