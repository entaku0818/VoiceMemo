# iOS Premium 比較実験（案③）

## RevenueCat 構成

2026-12-23 に rc で作成・読戻し。プロジェクト proj349e5467、App Store appaee2de4132（com.entaku.VoiLog）。
実験 expe1c6dd3d7e は draft、稼働0秒。開始・申請なし。既存の current は default のまま。

| 用途 | Offering identifier | ID |
| --- | --- | --- |
| 通常・フォールバック A | default | ofrngf4b097a709 |
| 実験 A | ios_compare_v1_a | ofrng30ec831af5 |
| 実験 B | ios_compare_v1_b | ofrngf163749c8e |

3件とも $rc_monthly → pro (prod9b18b5f623)、$rc_annual → annual (prod26448e5772)、
developerSupport → developerSupport (prodbd840c786e)。全て eligibility all。
同じ App Store 商品を参照する。商品価格、トライアル条件、既存 Offering は変更していない。
表示は localizedPriceString。B の割引は同一通貨で月額×12と年額が比較できる場合のみ整数％切り捨て。

- 専用 Audience aud75e9d20d4c9d44df は platform is ios と customAttribute:ios_compare_v1_language isAnyOf ja,en,zh-Hans,zh-Hant の AND。
- 新規・既存ユーザー対象（new_and_existing）。[参加率100%で2群に均等配分](https://www.revenuecat.com/docs/tools/experiments-v1/configuring-experiments-v1)。主指標は conversion_to_paying。
- iOS で課金画面を開く際にアプリ言語を正規化して専用属性に設定し、syncAttributesAndOfferingsIfNeeded の current を採用。
  対象外言語には other を設定する。ローカル抽選・旧割当の参照なし。旧版はこの属性を設定しない。
- current が実験 A/B で、両商品の識別子・期間・Offering context・価格表示が有効な場合だけ live。
  同期失敗、未知の Offering、不完全な実験商品、対象外言語では default の A に戻す。
  default 自体も取得不能なら A の購入を無効にし復元を残す。
  表示中は同一の Package を価格、無料適格性、購入に使用し、次の表示で再判定する。
  SDK キャッシュや同期頻度制限で切替が即時反映されない可能性がある。

## 開始前の確認

1. Debug の VOILOG_PAYWALL=A または B は表示確認専用（forced、通常商品）。削除して再起動すると自動判定。
   モック画面は --growth-review-ui-test --paywall-preview -AppleLanguages '(ja)' -AppleLocale ja_JP。
   --no-trial 追加で非適格。モックは操作・計測なし。
2. 実験は停止のまま、承認されたテスト環境で Audience の言語同期、current と購入の presented offering、
   Sandbox の購入・復元、Firebase DebugView を照合する。無料枠は統合タブを含め広告視聴で累計3回の表記と整合するか確認する。
3. 対応版の配信と評価期間・人数の合意後に RevenueCat で別途開始判断する。停止も実験側で行い、プロジェクトの current は変更しない。
   既に割り当てられた人が言語を変えた場合は、RC の所属と実表示が異なり得るため Firebase の excluded を確認する。

## 評価

RevenueCat Experiments の有料転換率を主に、無料開始、無料からの転換、返金、収益を比較する。
Firebase は experiment_id = expe1c6dd3d7e、experiment_mode = live の初回 paywall_viewed を分母に
variant、offering_id、source、paywall_language 別の paywall_purchase_attempted / completed / cancelled / failed を確認する。
package_id と store_product_id は画面で選択中の商品。復元は paywall_restore_* で別集計。
off、forced、excluded、fallback は除外。RC の参加数と画面表示数は別に扱う。
has_trial は表示時の適格性、購入完了は権利取得であり、実際の無料開始と有料転換は RevenueCat の契約状態で判断する。
