# ナレーション追加版

本人追加依頼「声入れて」。アイコン入りv3映像を再エンコードせず保持し、日本語紹介ナレーションを追加。旧無音版も保全。

- MP4: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v4-voice/voilog-social-ja-quality-v4-voice.mp4`
- 音声: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v4-voice/narration.wav`
- 再現: 同フォルダ `render.py`、台本と配置時刻は `narration.json`。
- ポスター/公開機能照合: quality-v3-icon/poster.png、quality-v2/REPORT.mdを継承。

macOS内蔵Kyoko、速度210、外部生成サービス・課金・BGMなし。0秒「忘れる前に、声でメモ。」、3秒「思いついたことを、話して残す。」、7秒「名前を付けて保存。」、11秒「あとから、すぐに聴き返せます。」、16秒「シンプル録音。アップストアで検索。」。音声は実際の録音内容ではなく紹介ナレーション。投稿文へ「音声は紹介ナレーションです」を追記する。

21秒/1080x1920/30fps/630フレーム、H264/yuv420p、AAC192kbps。全編デコード成功。映像stream copyのためv3の字幕/境界/アイコンは同一。各音声は割当時間内で切れずに収まり、速度変更なし。loudnorm目標-16LUFS/true peak -1.5dB、実測はloudness.log。試聴用音声を出力したが、この実行モデルは音声知覚非対応のため発音/自然さを聴取済みとはしない。ユーザー確認用にローカルプレイヤーで再生。SNS再圧縮未確認。投稿・キュー差替えなし。
