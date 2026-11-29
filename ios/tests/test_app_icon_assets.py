"""Cross-check icon registration, generated assets and localized labels without Xcode."""
import importlib.util
import json
from pathlib import Path
import re
import unittest
from PIL import Image

IOS = Path(__file__).resolve().parents[1]
ASSETS = IOS / 'VoiLog/Assets.xcassets'
spec = importlib.util.spec_from_file_location('icons', IOS / 'generate_alt_icons.py')
icons = importlib.util.module_from_spec(spec)
spec.loader.exec_module(icons)


class AppIconAssetsTests(unittest.TestCase):
    def test_registration_and_legacy_ids(self):
        feature = (IOS / 'VoiLog/Setting/AppIconFeature.swift').read_text()
        ids = re.findall(r'case \w+ = "(AppIcon_\w+)"', feature)
        self.assertEqual(set(ids), {'AppIcon_' + name for name in icons.COLORS})
        self.assertEqual(len(ids), 13)
        for name in ['Blue', 'Red', 'Green', 'Purple', 'Orange', 'Pink']:
            self.assertIn('AppIcon_' + name, ids)
        project = (IOS / 'VoiLog.xcodeproj/project.pbxproj').read_text()
        configs = re.findall(r'ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = "([^"]+)"', project)
        self.assertEqual(len(configs), 2)
        for config in configs:
            self.assertEqual(set(config.split()), set(ids))

    def test_iphone_ipad_sizes_and_preview_match(self):
        required = {'iphone': {(20, 2), (20, 3), (29, 2), (29, 3), (40, 2), (40, 3), (60, 2), (60, 3)},
                    'ipad': {(20, 1), (20, 2), (29, 1), (29, 2), (40, 1), (40, 2), (76, 1), (76, 2), (83.5, 2)}}
        for name in icons.COLORS:
            directory = ASSETS / f'AppIcon_{name}.appiconset'
            entries = json.loads((directory / 'Contents.json').read_text())['images']
            for idiom, sizes in required.items():
                actual = {(float(e['size'].split('x')[0]), int(e['scale'][0])) for e in entries if e['idiom'] == idiom}
                self.assertTrue(sizes <= actual, (name, idiom))
            for entry in entries:
                pixels = round(float(entry['size'].split('x')[0]) * int(entry['scale'][0]))
                image = Image.open(directory / entry['filename'])
                self.assertEqual(image.size, (pixels, pixels))
                self.assertEqual(image.convert('RGBA').getchannel('A').getextrema(), (255, 255))
            preview = Image.open(ASSETS / f'AppIconPreview_{name}.imageset/icon.png')
            full = Image.open(directory / '1024.png')
            self.assertEqual(preview.tobytes(), full.tobytes())

    def test_colors_are_distinct_and_design_is_preserved(self):
        self.assertEqual(len(set(icons.COLORS.values())), 13)
        source = Image.open(ASSETS / 'AppIcon.appiconset/1024.png').convert('RGBA')
        for name, rgb in icons.COLORS.items():
            actual = Image.open(ASSETS / f'AppIcon_{name}.appiconset/1024.png').convert('RGBA')
            self.assertEqual(actual.getpixel((0, 0))[:3], rgb)
            # The white microphone remains byte-identical for every palette choice.
            for original, pixel in zip(source.getdata(), actual.getdata()):
                if min(original[:3]) > 240:
                    self.assertEqual(pixel, original)

    def test_new_labels_cover_supported_locales(self):
        strings = json.loads((IOS / 'VoiLog/Locate/Localizable.xcstrings').read_text())['strings']
        locales = {'en', 'ja', 'de', 'es', 'fr', 'it', 'pt-PT', 'ru', 'tr', 'vi', 'zh-Hans', 'zh-Hant'}
        for key in ['ティール', 'シアン', 'ネイビー', 'ライム', 'ゴールド', 'ブラウン', 'スレート']:
            self.assertTrue(locales <= set(strings[key]['localizations']))


if __name__ == '__main__':
    unittest.main()
