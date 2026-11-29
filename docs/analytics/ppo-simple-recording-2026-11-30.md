# 日本語・録音と聞き返し訴求のPPO（2026-11-30）

状態: App Store Connect下書き作成済み（PREPARE_FOR_SUBMISSION）。画像はローカル検証済み、未アップロード・未審査提出・未開始。

実験: JA Simple Recording Listen Back 2026-11-30
ID: b667ee9c-d787-42f3-8f06-b3af020b86f4
[App Store Connect PPO](https://appstoreconnect.apple.com/apps/6443528409/distribution/optimization)

## 仮説と変更
「録音」検索の人が求める単純な録音・再生の利点を先に示すと転換率が改善する、という仮説。順位上昇や需要の存在はこの実験で立証しない。
日本語iPhone 6.7の1枚目だけを「ワンタップで録音、／あとで聞き返す」に変更。タイトル・サブタイトル・keywords、2枚目以降、iPad、他言語は固定。新しいAI APIは使わない。

## 開始保留の理由
現在配信中1.17.5は「会議も講義も、ワンタップで録音」。審査待ち1.17.6は「ワンタップで／すぐ録音」で、他のスクショも変更予定。並行開始すると版更新が混ざるため、1.17.6の公開と対照セットの一致を開始条件にする。審査待ち版は変更していない。
旧実験JA Recording Use Case 2026-10-23はAPIでSTOPPED（11/14終了）を確認。ほかの実験はなし。新規下書きは本件1件のみ。

## 開始前チェック
1. 1.17.6がREADY_FOR_DISTRIBUTIONであることを再取得し、実際の日本語対照スクショとローカル基準のハッシュを照合する。
2. 処理区のAPP_IPHONE_67セットへ候補1枚目と、対照と同一の残り画像を正しい順序で設定する。単に候補1枚だけのセットにして他画像を消さない。iPad等は継承し変更しない。
3. 実験プレビューで差分が1枚目の見出しのみと確認し、同時実験・別メタデータ変更がないことを確認して審査提出する。
4. 審査通過後に開始状態・開始日時を読み戻して記録する。未開始を実施済みと報告しない。

## 評価
対照50%・処理区50%の1処理区。日本語ローカライズ対象であり、日本国内や完全一致語「録音」の流入だけを無作為化する実験ではない。地域別JPを分離できる場合のみJPと記載する。
Apple PPOの転換率、各群の露出数/ダウンロード数、相対改善率とAppleが表示する不確実性・信頼度を同じ期間で記録する。PPOとApp Analyticsの別定義の分母を混ぜない。最低14日を計画し、Appleの最大90日以内で観測。期間到達や点推定のプラスだけで勝者としない。信頼度不足なら結論保留、90日で不明なら不明として終了。版更新等の交絡は記録し再評価する。開始前にAppleで得られる実測ベースラインと想定改善率から所要量を確認する（現時点では未取得、サンプル数を捏造しない）。

## 検証
1320×2868 RGB、目視確認済み。1.17.6対照画像との全画素比較の差分は(x124,y213)-(x1199,y510)の見出し範囲のみ。再生成スクリプトはfastlane/hero_screenshot/compose_ppo_simple_recording.py。通常のscreenshots配下は変更なし。

出典: 2026-11-30 ASC API（appStoreVersions / appStoreVersionExperimentsV2 / appScreenshotSets）。
Apple公式: https://developer.apple.com/help/app-store-connect/create-product-page-optimization-tests/overview-of-product-page-optimization
