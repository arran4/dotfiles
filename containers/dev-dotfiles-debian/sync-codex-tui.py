#!/usr/bin/env python3
"""Apply the image-managed Codex terminal settings without replacing user config."""
import os
import sys
import tempfile
from collections.abc import MutableMapping
from pathlib import Path

import tomlkit
from tomlkit.exceptions import TOMLKitError


def sync(config, skeleton):
  if config.parent.is_symlink() or config.is_symlink() or not config.is_file():
    raise ValueError("unsafe or missing configuration")
  defaults = tomlkit.parse(skeleton.read_text(encoding="utf-8"))["tui"]
  original = config.read_bytes()
  document = tomlkit.parse(original.decode("utf-8"))
  if "tui" not in document:
    document["tui"] = tomlkit.table()
  tui = document["tui"]
  if not isinstance(tui, MutableMapping):
    raise ValueError("invalid TUI table")
  changed = False
  for key in ("alternate_screen", "raw_output_mode"):
    if key not in tui or type(tui[key]) is not type(defaults[key]) or tui[key] != defaults[key]:
      tui[key] = defaults[key]
      changed = True
  if not changed:
    return

  # Validate the result before replacing the original; mkstemp creates mode 0600.
  updated = tomlkit.dumps(document)
  tomlkit.parse(updated)
  fd, name = tempfile.mkstemp(prefix=".config.toml.", dir=config.parent)
  try:
    with os.fdopen(fd, "wb") as stream:
      stream.write(updated.encode("utf-8"))
    if config.is_symlink() or config.read_bytes() != original:
      raise ValueError("configuration changed during update")
    os.replace(name, config)
  finally:
    Path(name).unlink(missing_ok=True)


if __name__ == "__main__":
  try:
    sync(Path(sys.argv[1]), Path(sys.argv[2]))
  except (OSError, ValueError, TypeError, KeyError, TOMLKitError):
    # Configuration may contain sensitive values; do not print parse exceptions.
    print("Could not update Codex TUI settings; original config left untouched.", file=sys.stderr)
    sys.exit(1)
