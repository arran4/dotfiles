import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / "sync-codex-tui.py"
SKELETON = HERE / "skel/.codex/config.toml"


class SyncCodexTuiTests(unittest.TestCase):
  def setUp(self):
    self.temp = tempfile.TemporaryDirectory()
    self.addCleanup(self.temp.cleanup)
    self.home = Path(self.temp.name)
    self.config = self.home / ".codex/config.toml"
    self.config.parent.mkdir()

  def run_sync(self):
    return subprocess.run([sys.executable, str(SCRIPT), str(self.config), str(SKELETON)], capture_output=True)

  def test_update_preserves_unrelated_values_and_comments(self):
    self.config.write_text('# keep comment\nmodel = "custom"\n[tui]\nalternate_screen = "always"\nraw_output_mode = false\n[tui.keymap.chat]\nedit_queued_message = "alt-up"\n[projects."/workspace"]\ntrust_level = "trusted"\n')
    before = tomllib.loads(self.config.read_text())
    self.assertEqual(self.run_sync().returncode, 0)
    before["tui"].update(alternate_screen="never", raw_output_mode=True)
    self.assertEqual(tomllib.loads(self.config.read_text()), before)
    self.assertIn("# keep comment", self.config.read_text())
    self.assertEqual(self.config.stat().st_mode & 0o777, 0o600)
    stamp = self.config.stat().st_mtime_ns
    content = self.config.read_bytes()
    self.assertEqual(self.run_sync().returncode, 0)
    self.assertEqual(self.config.read_bytes(), content)
    self.assertEqual(self.config.stat().st_mtime_ns, stamp)

  def test_missing_and_implicit_tui_table(self):
    for content in ('model = "custom"\n', '[tui.keymap.chat]\nedit_queued_message = "alt-up"\n'):
      with self.subTest(content=content):
        self.config.write_text(content)
        self.assertEqual(self.run_sync().returncode, 0)
        parsed = tomllib.loads(self.config.read_text())
        self.assertEqual(parsed["tui"]["alternate_screen"], "never")
        self.assertIs(parsed["tui"]["raw_output_mode"], True)
        if "keymap" in content:
          self.assertEqual(parsed["tui"]["keymap"]["chat"]["edit_queued_message"], "alt-up")

  def test_invalid_or_symlinked_config_is_untouched(self):
    for content in ('[invalid\n', 'tui = "invalid"\n'):
      self.config.write_text(content)
      self.assertNotEqual(self.run_sync().returncode, 0)
      self.assertEqual(self.config.read_text(), content)
    self.config.unlink()
    target = self.home / "other.toml"
    target.write_text('model = "custom"\n')
    self.config.symlink_to(target)
    self.assertNotEqual(self.run_sync().returncode, 0)
    self.assertTrue(self.config.is_symlink())
    self.assertEqual(target.read_text(), 'model = "custom"\n')


if __name__ == "__main__":
  unittest.main()
