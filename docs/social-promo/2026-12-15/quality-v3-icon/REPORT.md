# アイコン追加版

本人追加依頼「icon入れて」に対応。quality-v2は保全。

- MP4絶対パス: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v3-icon/voilog-social-ja-quality-v3-icon.mp4`
- ポスター: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v3-icon/poster.png`
- 編集再現: 同フォルダ `render.py`（python3で実行）。
- 投稿文・公開版照合・実録の制約: 隣のquality-v2/posts.mdとREPORT.mdを継承。アイコン追加以外の構成・文言は同一。

最後のCTA [16,21)秒に既存AppIconの黒地・白マイクを200px角で配置。元ファイル `ios/VoiLog/Assets.xcassets/AppIcon.appiconset/1024.png` を同フォルダapp-icon.pngへ保存。アプリ名の上に置き、見出しとCTAに重ねない。

21秒/1080x1920/30fps/H264/yuv420p/AAC無音。630フレーム全編デコード成功。16秒切替前後の478〜482フレームと最終629フレームをPNG保存。フレーム480からだけ表示し境界重複なし。ffprobe.json/validation.jsonに実測とSHA256を保存。実機連続目視とSNS再圧縮は未確認。投稿・キュー変更なし。旧成果物・素材は保持。
