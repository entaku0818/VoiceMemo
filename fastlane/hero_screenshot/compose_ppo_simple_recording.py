"""Generate only the JA iPhone first screenshot for the listen-back PPO draft."""
from pathlib import Path
import compose

if __name__ == '__main__':
    compose.COPY['ja']['recorder'] = ('ワンタップで録音、', 'あとで聞き返す')
    destination = Path(__file__).resolve().parents[1] / 'screenshots_ppo/ja/simple-recording-listenback/0_APP_IPHONE_67_0.png'
    destination.parent.mkdir(parents=True, exist_ok=True)
    compose.v5('ja').save(destination, 'PNG')
    print(destination)
