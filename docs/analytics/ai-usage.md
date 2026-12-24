# iOS の AI 利用と課金画面

この計測を含むバージョンから集計する。GA4 で platform を iOS に絞り、eventName ごとに totalUsers（人数）と eventCount（回数）を取得する。複数入口を使う人がいるため入口別人数の合算は避ける。過去版の欠測はゼロ扱いしない。

## 処理

AI 文字起こしは `ai_transcription`、議事録は `ai_minutes` に次の接尾辞を付ける。

| 接尾辞 | 記録する時点 |
|---|---|
| _started | 必要な同意を得て処理を開始。認証も含む |
| _completed | 生成結果を取得。保存操作は含めない |
| _failed | 中断以外のエラーで終了 |
| _cancelled | タスク取消、CancellationError、URL 通信のキャンセルを検出 |

source は standalone（単独画面）、combined（統合タブ）、detail（録音詳細）、shortcut（最新録音のショートカット、文字起こしのみ）。内部の認証再試行は同じ処理に含め、利用者による再実行は新しい開始として数える。議事録には端末内生成とクラウド生成を含む。文字起こしに付随する要約は除く。同意辞退や履歴閲覧は開始に含めない。強制終了や送信欠落では終端イベントが届かないため、開始と完了の差から失敗数を推定しない。

## 課金画面

A/B の画面本体が現れたとき、同じ表示中は一度だけ記録する。案内、ボタン押下、読込中は除く。既存の paywall_viewed と重なるので合算しない。

| eventName | source | 入口 |
|---|---|---|
| ai_limit_paywall_viewed | transcription_limit | 無料枠上限 |
| ai_ad_skipped_paywall_viewed | transcription_ad_skipped | 広告スキップ |
| ai_minutes_paywall_viewed | minutes_lock | 議事録ロック |

従来 feature_gate に含まれた文字起こしの2入口は既存の課金イベントでも上記 source に分かれる。GA4 で source が未登録でも入口別表示はイベント名で集計できる。処理の source 別集計にはパラメータを参照できるデータが必要。

新規イベントの明示パラメータは固定値の source のみ。本文、録音名、識別子、エラー詳細を付けない。個別処理の突合や無料体験から有料への転換推定は行わない。転換は HQ 側で契約実績を確認する。
