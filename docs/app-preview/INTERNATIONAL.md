# VoiceMemo 海外獲得の読取調査

観測日: **2026-12-03（JST）**。対象: App Storeのシンプル録音 / VoiLog、`6443528409` / `com.entaku.VoiLog`。AndroidのGoogle Play DLは含めない。日本語Appプレビューは維持し、掲載変更・プレビュー提出・英語動画制作は行っていない。

**11月の新規DL379件のうち、日本64件、海外315件（83.1%）。「日本以外に刺さっていない」を獲得件数の意味で捉えると、今回のデータとは一致しない。** ただし世界合計379件は小さく、海外61市場に分散している。用途への適合、初回録音到達、継続、課金の成功を示す数字ではない。

第一の検証候補は **中国のApp Store × 講義の聞き直し**。海外最多の新規DL53件、そのうち検索経由48件があり、簡体字の掲載・UI翻訳とABリピート/速度変更の既存機能を利用できる。国別DLから用途を特定できるわけではなく、用途はこれから確かめる仮説とする。英語動画の追加を最初の解決策には置かない。

## 379DLの照合と定義

- 期間: Appleレポートの **Date列 2026-11-01〜2026-11-30**。processingDateの月で切らず、イベント日で集計。JSTへの独自変換はしていない。
- 対象レポート: **App Downloads Standard**、`Counts`、`Download Type = First-time download` のみ。
- 既存集計元: `/Users/entaku/repository/memo/.analytics_cache.json` → `appstore.simple_recorder` → 11月の `units`。30日すべてに値があり、合計379。
- `/Users/entaku/repository/memo/scripts/generate_analytics_chart.py` の `APPSTORE_METRICS` でも同じフィルタを使用。今回、既存ONGOINGレポートの全セグメントを取り直し、**月合計だけでなく30日の日別値もすべて一致**した。
- Appleの定義は、Apple Accountを基準に初めてアプリを取得したイベント。ユニークな実人数・新しい端末数・初回起動人数ではない。[Apple: Downloads](https://developer.apple.com/documentation/analytics-reports/app-download)
- **379は再DL込みではない。** 同期間のRedownloadは52件。初回＋再DLなら431件。別区分としてAuto-update 13,319、Manual update 638、Restore 256も返るが、379にはいずれも加えていない。
- 国は **App StoreのTerritory**。国籍、現在地、実際に使われたUI言語を示さない。

証跡: [cache-reconciliation.json](international-evidence/cache-reconciliation.json)、[analytics.json](international-evidence/analytics.json)、[country-summary.json](international-evidence/country-summary.json)。

## 国別の新規DLと掲載接点

表示・閲覧・セッションは今回返ったStandardレポートの合計値。11月のDLとは別のイベント集合で、行をユーザー単位で結合したファネルではない。

| 市場 | 新規DL | 世界新規DL比 | うち検索経由DL | 表示 Counts | ページ閲覧 Counts | Sessions* |
|---|---:|---:|---:|---:|---:|---:|
| 日本 JP | 64 | 16.9% | 50 | 3,257 | 190 | 2,163 |
| 中国 CN | 53 | 14.0% | 48 | 832 | 48 | 253 |
| ドイツ DE | 26 | 6.9% | 11 | 376 | 29 | 90 |
| 米国 US | 25 | 6.6% | 12 | 394 | 47 | 64 |
| ブラジル BR | 15 | 4.0% | 8 | 247 | 23 | 113 |
| ベトナム VN | 14 | 3.7% | 14 | 708 | 18 | 104 |
| スペイン ES | 13 | 3.4% | — | 65 | 15 | 14 |
| フランス FR | 13 | 3.4% | — | 164 | 23 | 152 |
| カナダ CA | 12 | 3.2% | — | 240 | 11 | 127 |
| メキシコ MX | 11 | 2.9% | — | 164 | 12 | 37 |
| トルコ TR | 10 | 2.6% | — | 352 | 10 | 28 |
| 英国 GB | 9 | 2.4% | 3 | 403 | 14 | 28 |
| ポーランド PL | 9 | 2.4% | — | 31 | 8 | 13 |
| ロシア RU | 9 | 2.4% | — | 347 | 17 | 30 |
| **海外合計** | **315** | **83.1%** | **180** | **7,449** | **422** | **1,828** |
| **世界合計** | **379** | **100%** | **230** | **10,706** | **612** | **3,991** |

「—」はこの表では省略した内訳で、ゼロの意味ではない。新規DLが返ったのは62市場（日本＋海外61）。全市場と全流入内訳は `analytics.json`、主要集約は `country-summary.json`。

| 新規DLの流入 | 日本 | 海外 | 世界 |
|---|---:|---:|---:|
| App Store search | 50 | 180 | 230 |
| App referrer | 8 | 125 | 133 |
| Web referrer | 4 | 6 | 10 |
| App Store browse | 2 | 4 | 6 |
| 合計 | 64 | 315 | 379 |

海外は検索57.1%、アプリ参照39.7%。**検索にはApple Adsも含まれるため、180件をすべて自然検索とは呼ばない。** Standardには検索語・参照アプリ名・参照サイト名・Campaignがなく、アプリ参照125件を特定の広告や自アプリ送客へ帰属させることもできない。

### 完全性・欠測・比較の限界

1. DAILYインスタンスの全セグメントを取得し、同じDateのデータは最新processingDateの一式で置換した。DAILY/WEEKLY/MONTHLYを混ぜず、重複行の日跨ぎ加算を避けている。[Apple: データの確定・訂正](https://developer.apple.com/documentation/analytics-reports/data-completeness-corrections)
2. 取得できた最新processingDateは12/02。DLの確定目安は2日なので、11/30分まで含む11月の379を照合できた。一方、表示・閲覧は3日、Sessionsは5日が目安。**11/30の表示・閲覧、および11/28〜30のSessionsは暫定値を含み得る。** 月次確定レポートの生成目安12/05前であり、これらを完全確定の11月値と扱わない。
3. 表示・閲覧の返却スキーマは `Counts` のみで、`Unique Counts` は返っていない。表示回数は人数ではなく、月間のユニーク到達でもない。ページを開かず検索結果等からDLできるため、例えば中国53DL÷48閲覧を「110%のCVR」とは扱わない。新規DL÷表示も独自の比率に過ぎず、Apple標準の転換率とは別。[Apple: Discovery and Engagement](https://developer.apple.com/documentation/analytics-reports/app-store-discovery-and-engagement)
4. Sessionsは分析共有に同意したユーザーのイベントで、プライバシー条件もある。既存ユーザーを含む3,991件を379新規DLの分母・分子に使わない。日本がSessionsの54.2%を占めることと、新規DLの83.1%が海外であることは両立する。**この比較から海外の継続率が低いとは結論できない。** [Apple: Sessions](https://developer.apple.com/documentation/analytics-reports/app-sessions)
5. 返却のない国・日・イベントを、本調査は推測でゼロ補完していない。用途別イベント、国別の同一獲得コホートでの初回録音成功/D1/D7/課金は未取得。地域の市場規模、競合水準、広告費、獲得単価も今回未取得。

## 海外の公開掲載

確認対象は **現在公開中1.17.6**（ASC `READY_FOR_SALE`、version ID `7f9067d6-738e-4e2f-a336-0906df531ea5`）。公開lookupのrelease dateは **11/30 09:41:57 UTC**。したがって12/03の掲載スナップショットを、11月全体で同じ掲載が配信された証拠とはしない。

ASCをGETで読み取り、公開lookupの国指定レスポンスと、そこから返った実スクショを別に取得した。国指定のみのlookupでは以下のタイトルを確認。初回の `lang=en_us` 指定結果は英語表示の別観測として保存し、各国の標準表示と混同していない。

| 国/ロケール | 公開lookupで確認したタイトル | 公開中版に紐づくASCサブタイトル |
|---|---|---|
| 米国 / en-US | Simple Voice Recorder AI Notes | Transcribe meetings & lectures |
| 英国 / en-GB | Simple Voice Recorder & Memo | Meeting, lecture & interview |
| ドイツ / de-DE | Einfache Sprachaufnahme | Meetings & Ideen aufnehmen |
| 中国 / zh-Hans | 简易语音录音机 - 音频 | 会议录音·一键开始 |
| 日本 / ja | シンプル録音 - ボイスレコーダー・文字起こし | 会議・講義の音声メモ、AI議事録と要約 |

サブタイトル・キーワードは公開中版に紐づくASC設定値の確認。サブタイトルを公開Web HTML上で直接照合しようとした取得はHTTP429だったため、HTMLで確認済みとはしない。キーワードは一般公開ページで見えないため、ASC読取結果を根拠とする。

主要キーワード:

- en-US: `audio,memo,dictation,speech,text,minutes,interview,background,playback,repeat,study,journal`
- en-GB: `transcribe,dictation,background,long,podcast,minutes,seminar,stereo,audio,notes,journal,speech`
- de-DE: `Interview,Meeting,Vorlesung,Podcast,Transkription,Memo,Hintergrund,Hochwertig,Audio,Tagebuch,Notizen`
- zh-Hans: `采访,会议,讲座,播客,转录,备忘录,后台,高音质,音频,日记,录音,录音机,语音,会议记录,课堂录音`

### スクショ・プレビューの実物

- ASCの公開中版に**50ロケール、各iPhone8枚＋iPad7枚、計750枚**。全件 `COMPLETE`。App Previewは50ロケールとも登録アセット0件。ローカル完成MP4が掲載済みという意味ではない。
- 公開lookupが返すiPhoneスクショは、調べた11市場で各8枚。米国・ドイツ・中国については**実際に公開lookupが返したURLの1〜3枚目を取得して目視**した。ASC CDN画像とのURL文字列は異なるが、対応する構成・翻訳を実物で照合できた。
- 米国は1枚目がワンタップ録音、2枚目が自分のペースで聞き返す・速度/ABリピート、3枚目が会議/講義/インタビュー。ドイツ・中国も同じ構成をそれぞれ現地語で表示し、画面内の例示タイトルも翻訳されている。
- ASCに紐づく米国の8枚も目視し、後半にトリミング、ロック中録音、プレイリスト、文字起こし、AI要約を確認。公開ストアで今回目視したのは先頭3枚であり、全50言語・全750画像の翻訳品質を目視監査したわけではない。
- **海外の掲載が日本語のまま、英語画像がない、海外プレビューだけ欠けている、とは言えない。** プレビューは日本語も未掲載。すでに翻訳と複数用途の訴求があるため、次は特定用途での理解・初回成功を確かめる方が原因を切り分けやすい。

実物: [米国の公開画像](international-evidence/storefront-us-sheet.jpg)、[ドイツの公開画像](international-evidence/storefront-de-sheet.jpg)、[中国の公開画像](international-evidence/storefront-cn-sheet.jpg)、[ASCに紐づく英語8枚](international-evidence/public-en-US-sheet.jpg)。

公開タイトル・説明・画像URLは [public-default-lookups.json](international-evidence/public-default-lookups.json)、画像URL/ハッシュは [storefront-image-manifest.json](international-evidence/storefront-image-manifest.json)。ASC側は [asc-live-localizations.json](international-evidence/asc-live-localizations.json)、[asc-live-assets.json](international-evidence/asc-live-assets.json)。

### アプリ内言語

公開lookupには44言語コード項目（重複を除くISOコード43種類）。提出archiveには45個の `.lproj`、実ソースの `.xcstrings` にも45ロケールの翻訳データがある。地域別言語がISOコードへまとめられるため、数字をそのまま同一の「完全対応言語数」とはしない。

英語・ドイツ語・簡体字は各611キーの翻訳データを確認。ほかの一部ロケールは492/587キー等で、宣言と全画面の翻訳品質は別問題。**今回、海外言語で起動→録音→保存→ABリピートまでの実機操作や、翻訳の自然さまでは確認していない。** 以前の「12言語」という説明より、現在の実ソース・提出archive・公開情報を優先した。証跡: [app-languages.json](international-evidence/app-languages.json)。

## どこが課題か

| 仮説 | 観測できたこと | 今回の判断 |
|---|---|---|
| 海外で見つけられていない | 海外表示7,449、検索経由新規180。中国は検索48、米国12 | 海外での発見がゼロという仮説は合わない。ただし国別の露出量は小さく、需要・検索順位・市場規模未取得のため十分に発見されているとも断定しない |
| 掲載で選ばれない | 米国閲覧47/新規25、ドイツ29/26、中国48/53。翻訳済み画像を公開実物で確認 | 同一ユーザーのファネルではないためCVR不良を認定できない。用途が会議・講義・インタビューに広がり、1用途の理解を検証する余地はある |
| 利用後に続かない | 海外Sessions1,828、日本2,163。ただし既存・共有同意ユーザーのみ | D1/D7や初回録音率がなく未判定。日本とのSessions/新規DLの比率比較で離脱を推定しない |
| 英語動画がないため獲得できない | プレビューはどのロケールも未掲載。海外新規315 | 因果関係の根拠なし。中国が最大の海外流入でもあり、英語動画の一律追加を優先する段階ではない |

## 次に1国・1用途で検証する候補（提案のみ）

**第一候補: 中国のApp Store × 講義を録音して、難しい箇所を繰り返し聞く学習者。** 国の選定はDL/検索流入、用途の選定は既存機能と掲載内容の整合からの仮説であり、中国ユーザーが実際に講義用途を選んだ証拠ではない。

根拠:

- 海外最多53新規DL、48が検索経由。米国25/検索12、ドイツ26/検索11より、1市場で観測された検索起点の獲得が多い。
- すでに簡体字の公開スクショ、講座/授業録音のキーワード、UI翻訳がある。新しい言語一式や新機能を作る前に、現在の理解と操作の問題を確認できる。
- ABリピートと速度変更は講義の聞き直しに具体的な使い道がある。現在の先頭3枚は会議・講義・取材の併記なので、その中の1用途を理解できるかを試せる。

**最初の小規模検証案:** 本人が実施を承認した後、中国ストア利用・簡体字読解のある講義復習ユーザー5人を対象に、現在の公開先頭3枚を見せ、何に使うかを自分の言葉で説明してもらう。本人が用意したダミー講義音声で、現行アプリの録音→保存→指定区間のABリピート→速度変更を操作してもらう。メッセージ送信・募集・面談予約は今回していない。

- 観測: 用途の第一想起、講義復習として使う意思と理由、初回録音/保存成功、AB区間設定成功、迷った語句/操作。字幕や動画の好みだけを聞かない。
- 次へ進める目安: 5人中4人が説明補助なしに用途を説明し主要操作を完了できるか。これは小規模な定性判定で、市場全体の80%成功率という統計的主張にはしない。
- 3人以上が「使い道は分かるが操作の動きが分からない」なら、中国語の実操作プレビューを次の候補にする。「用途が自分に関係ない」なら用途仮説を見直す。「保存/再生で失敗」なら動画より先に実機の問題を確認する。
- 継続の判断には、同一の国別初回起動コホートで録音成功率とD1/D7を取得し、計測受信を確認する。単なるSessions合計で代替しない。
- 掲載施策を後日試す場合は、1国・1用途・1訴求に絞り、検索/参照の構成と比較可能な期間・獲得後指標を揃える。中国でも月53件規模なので、2週間の小差を勝敗や統計的有意差と呼ばない。必要な検出差・サンプル量を先に定める。

**次点:** 米国×講義復習（新規25/検索12、既存英語UI・画像あり）。英語動画へ進む場合の候補だが、英語圏だけを海外全体の代理にはしない。ドイツ×講義復習も新規26/検索11があるが、15件がアプリ参照であり、検索面だけの検証と混ぜない。

## 保存・権限・再取得

すべてGETによる既存レポート・公開情報の読取。新規Analytics Report要求、広告/予算変更、掲載変更、動画制作はしていない。正規の既存分析取得モジュールを使い、認証値・JWT・署名付きセグメントURLは証跡に保存していない。

`international_collect.py` で同じ既存3レポートを再取得できる。収集元のキャッシュと共有メモリも手動確認。共有メモリの「期間・地域・流入を揃える」「同一コホートで初回主要操作を測る」「需要量と候補語を区別する」を適用した。未信頼のフックに確認を委ねていない。

日本語動画のSHA-256は調査前後とも `ccc1c681d8fdd09c549277076777eff039b9f2efcaa50b621c32d134d45a2a33`。既存動画・REPORT・掲載素材は変更していない。
