# iOS 日本語・英語・簡体字・繁体字の課金画面の比較実験（案③）

初期状態は停止。Store/PaywallExperiment.swift の enabled は false。リモート設定は使わない。
通常の表示契機と購入・復元処理は共通。A は現行、B は比較表。年額を初期選択し、取得失敗時は月額に切り替える。
A・B の表示価格には RevenueCat の localizedPriceString をそのまま使う。言語から通貨を決めない。
B の割引は同一通貨コードで1か月と1年の通常価格が取得できた場合のみ、(月額×12−年額)÷(月額×12) の整数％を切り捨て表示する。
欠損、期間不一致、通貨不一致、ゼロ、1％未満は非表示。無料期間は割引率に含めない。

## 開始前と停止

1. Debug の Scheme 環境変数 VOILOG_PAYWALL を A または B にして通常導線を確認する。解除には変数を削除して再起動する。
   画像確認用はさらに起動引数 --growth-review-ui-test --paywall-preview -AppleLanguages '(ja)' -AppleLocale ja_JP を指定。
   このモードはモック価格・7日間適格、操作不可、計測なし。--no-trial を追加すると非適格表示。実決済の確認には使わない。
   言語と地域の組は ja / ja_JP、en / en_US、zh-Hans / zh_CN、zh-Hant / zh_TW。
   画像用の例では順に JPY 25%、USD 24%、CNY 28%、TWD 22%。本番価格ではない。
2. 開始前に Sandbox で年額・月額、適格・対象外、キャンセル・復元、Firebase DebugView の source と群を検証する。
   統合タブを含め無料のAI文字起こしが表記どおり広告視聴で累計3回かも確認する。
   Firebase で experiment_id、experiment_mode、variant、source、paywall_language をイベント単位のカスタムディメンションとして用意するか BigQuery を使う。
3. 評価期間と必要人数を事前に決め、承認後 enabled を true に変更してテスト・リリースする。
   アプリの表示言語が ja、en、zh-Hans、zh-Hant（地域付きも含む）のインストールに初回抽選（各50%）を行い UserDefaults に保存。対象言語間の切替では同じ群を保持。再インストール・別端末では再抽選の可能性あり。
   停止は false に戻した版を配信する。旧版は更新まで継続するため即時停止はできない。別実験では key を更新する。

## 評価

既存割当を維持するため実験キーは paywall_ja_compare_v1 のまま。対象外言語は A（excluded）。

- experiment_id = paywall_ja_compare_v1 かつ experiment_mode = live のみ。off、excluded、forced は除外。
  paywall_viewed の初回露出ユーザーを分母に variant と初回 source、初回 paywall_language ごとに paywall_purchase_attempted、paywall_purchase_completed のユニーク率を比較。
  同一 user_pseudo_id の重複露出を除き、両群に出た端末は別集計。paywall_purchase_cancelled / failed と paywall_restore_* は分離。
  paywall_products_loaded は取得失敗時にも出るため annual_available と monthly_available を併用する。
- RevenueCat には live の画面表示時のみ顧客属性 paywall_ja_compare_v1 を A/B で設定。
  開始前にテスト環境で属性同期を確認し、本番 webhook の subscriber_attributes に含まれる同名属性の value を初回購入時に固定して保存。
  同一 original_transaction_id の INITIAL_PURCHASE と RENEWAL を結び、イベントIDで重複排除。Sandbox、属性欠落、対象期間外の新規購入は除外して件数を別記する。
  TRIAL 開始者のうち無料期間を経過した人を分母に is_trial_conversion が true の更新率を比較。即時有料購入、返金、純収益も群別に確認する。
  顧客属性は非同期で、停止後も残る。Firebase の has_trial は表示時の適格性、購入完了は権利取得を示す。実際の有料転換は RevenueCat で判定する。
