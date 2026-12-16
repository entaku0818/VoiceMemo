# 声品質改善版 v5

本人依頼「声品質あげて」。macOS標準Kyokoから、ローカルVoxCPM2 4bit/MLXによる専用CM向け合成声へ差し替え。実在人物の声は使わない。外部API送信・新規課金・BGMなし。モデル参照: https://huggingface.co/mlx-community/VoxCPM2-4bit （Apache-2.0表示を2026-12-16確認）。

- MP4: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v5-natural/voilog-social-ja-quality-v5-natural.mp4`
- 音声: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v5-natural/narration.wav`
- 台本/生成時間: 同フォルダ `narration.json`。
- 再現: `generate.py` → `render.py`。生成はVoiceYourTextの既存 `.venv` とローカルVoxCPM2モデルをオフラインで使用。generate.pyの既存環境パス参照を明記。参照音声は同フォルダ `synthetic-reference.wav`。元はVoiceYourTextのCM用にテキスト指示から作成したオリジナル合成声（seed71、成人女性・落ち着いた標準日本語・明瞭なCMナレーションという指示）。本人の声や第三者の録音からのクローンではない。

全5台詞を生成し直した。冒頭音声の先頭0.75秒と末尾3.55秒以降を除去。silencedetectで先頭0–0.812秒/末尾3.441秒以降が無音であることを確認し、発話前後の余白を残して切った。文中の間は維持。速度/音高変更なし。65Hz以下を整理し、目標-16LUFS/true peak -1.5dBへ調整。AAC256kbps。実測はloudness.log。

21秒、630フレーム、1080x1920/30fps/H264/yuv420p。映像はアイコン入りv3をstream copyし、字幕・全境界・実録部分は同一。全編デコード成功、全台詞が割当区間内に収まることを確認。SHAはvalidation.json。旧v4も保全。

声の自然さ・発音・好みはモデルが音声入力を知覚できず未聴取。改善方式と技術確認を、聴感評価済みという表現に置き換えない。ユーザー用プレイヤーで再生する。公開版の機能照合・制約はquality-v2/REPORT.md、ポスターはquality-v3-icon/poster.png、投稿文はquality-v4-voice/posts.mdを継承（紹介ナレーションと明示）。投稿/キュー差替えなし。
