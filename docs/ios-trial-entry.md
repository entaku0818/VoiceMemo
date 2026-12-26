# シンプル録音 iOSの無料体験と有料転換

GA4 の iOS で、イベント名と登録済みの entry_source を指定してイベント数を確認する。paywall_viewed → paywall_purchase_attempted → paywall_purchase_completed は画面操作。has_trial は適格性だけを示す。

- paywall_trial_started は本番で購入成功後、購入IDに一致する検証済みStoreKit取引が無料体験かつ0円だった場合。無料体験の開始元を固定する。
- paywall_trial_converted は同じoriginalID・同じ商品で、次の取引が有料更新だった場合のみ。初回期限後28日までを対象とし、検出時点で取消済みの取引は除外する。通常の再更新は加算しない。送信後の返金は遡及しない。
- settings は設定、cloud_sync は同期、audio_editor は編集、monthly_launch は起動時、monthly_after_recording は保存後、trial_promotion は10回録音案内、transcription_limit は文字起こし上限、transcription_ad_skipped は広告スキップ、minutes_lock は議事録、playlist_limit はプレイリスト上限、app_icon はアイコン設定。旧 feature_gate は機能を区別できない。
- GA4のイベント日は検出日。両イベントの trial_start_day はUTCの開始日（Unix日数）。期間の違う件数同士を割らない。新規パラメータは未登録。取引IDはGA4に渡さない。
- iOS 17.2以上。起動・復帰時に再照合するため、再訪なし・端末変更・再インストール・購入時の取引取得失敗・別商品への移行は漏れ得る。端末記録は期限後90日を過ぎた照合で削除。未検出を失効とみなさない。

RevenueCat の trial_conversion_rate を App Store に限定し、Placement別の Trial Starts / Conversions / Expirations / Pending を確認する。購入の presentedOfferingContext に既存のplacementがない場合に限り入口を付加。ダッシュボード未定義の入口が集計されるかは本番受信後に検証する。No placementは不明とし、確定転換率は Conversions ÷ (Conversions + Expirations)。GA4とは別に照合する。過去分の入口は復元しない。
