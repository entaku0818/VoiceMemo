# シンプル録音 iOSの無料体験と有料転換

GA4 の iOS で、イベント名と登録済みの entry_source を指定してイベント数を確認する。paywall_viewed → paywall_purchase_attempted → paywall_purchase_completed は画面操作。has_trial は適格性だけを示す。

- paywall_trial_started は本番で購入成功後、購入IDに一致する検証済みStoreKit取引が無料体験かつ0円だった場合。無料体験の開始元を固定する。
- paywall_trial_converted は同じoriginalID・同じ商品で、次の取引が有料更新だった場合のみ。初回期限後28日までを対象とし、検出時点で取消済みの取引は除外する。通常の再更新は加算しない。送信後の返金は遡及しない。
- settings は設定、cloud_sync は同期、audio_editor は編集、monthly_launch は起動時、monthly_after_recording は保存後、trial_promotion は10回録音案内、transcription_limit は文字起こし上限、transcription_ad_skipped は広告スキップ、minutes_lock は議事録、playlist_limit はプレイリスト上限、app_icon はアイコン設定。旧 feature_gate は機能を区別できない。
- GA4のイベント日は検出日。両イベントの trial_start_day はUTCの開始日（Unix日数）。期間の違う件数同士を割らない。新規パラメータは未登録。取引IDはGA4に渡さない。
- iOS 17.2以上。起動・復帰時に再照合するため、再訪なし・端末変更・再インストール・購入時の取引取得失敗・別商品への移行は漏れ得る。端末記録は期限後90日を過ぎた照合で削除。未検出を失効とみなさない。

RevenueCat の trial_conversion_rate を App Store に限定し、Placement別の Trial Starts / Conversions / Expirations / Pending を確認する。購入の presentedOfferingContext に既存のplacementがない場合に限り入口を付加。ダッシュボード未定義の入口が集計されるかは本番受信後に検証する。No placementは不明とし、確定転換率は Conversions ÷ (Conversions + Expirations)。GA4とは別に照合する。過去分の入口は復元しない。

## iOSの購入タイミング

GA4 336479548 でプラットフォームを iOS、アプリバージョンを対応版に絞り、イベント名 × entry_source × 以下のうち1項目ずつを集計する。2026-12-26に5項目をEVENTで登録し、Admin APIとData API metadataで確認した。以前のイベントには遡及しない。空欄・(not set)・unknownは別掲し、母数と欠損を併記する。

| パラメータ | 端末で観測した値 |
|---|---|
| pw_recordings | 新規インストールからの保存成功数。0、1、2〜4、5〜9、10〜29、30以上。チュートリアルを含み削除しても減らない |
| pw_age | 初回起動から24時間単位で0、1〜6、7〜29、30日以上 |
| pw_transcribed | ai_transcription_completed を一度でも観測したか。議事録・広告解放は含まない |
| pw_quota | 広告解放枠の残あり、最後の解放から5分未満、5分以上、消費日時不明。失敗時も解放済みになり得る。入口との因果は示さない |
| pw_last_duration | 最後に保存成功した録音の長さ。なし、1分未満、1〜5分未満、5〜30分未満、30分以上。文字起こし対象と異なることがある |

既存端末の起動日と累計は不明。旧カウンタにはチュートリアルの欠落や保存失敗があるため流用しない。既存端末の文字起こし経験と直近時間は対応版で成功を観測するまで不明。再インストールなどで履歴が切れる。

商品取得開始時の条件を固定し、取得後の paywall_viewed から paywall_purchase_attempted、completed / cancelled / failed、無料体験開始と後日の初回有料転換にも引き継ぐ。取得中の離脱は表示に含まれない。新規項目は区分のみ。ユーザー数は入口や結果をまたいで重複する。

paywall_paid_purchase は無料体験を経ない本番の検証済み正額購入（割引、再購入を含む）。StoreKitの購入理由、正の価格、購入処理と一致する取引、利用権有効を確認する。更新は除く。検証不能なら処理完了だけが残り得る。売上やユニークな初課金人数には使わない。無料体験後の初回有料更新は paywall_trial_converted で別集計する。実績はRevenueCatのApp Store集計と照合する。
