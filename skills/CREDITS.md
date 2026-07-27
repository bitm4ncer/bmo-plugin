# Skill Credits

Most of the skills in this directory are vendored from **Superpowers** by
Jesse Vincent (obra) and contributors, used under the MIT License.

- Source: https://github.com/obra/superpowers
- License: MIT — Copyright (c) 2025 Jesse Vincent
- Full upstream license text: [`LICENSE.superpowers`](LICENSE.superpowers)

Changes made when vendoring into the BMO plugin:
- The skill namespace `superpowers:` was rewritten to `bmo:` so cross-references
  resolve within this plugin.
- `using-superpowers/SKILL.md` was adjusted so the BMO persona (which runs as a
  subagent) still uses skills, while narrow dispatched task-executors still skip them.

Original BMO skills (not from Superpowers):
- `hacking/` — written for the BMO plugin.

Superpowers is actively developed upstream. To refresh the vendored skills, re-copy
from the upstream `skills/` directory and re-apply the `superpowers:` → `bmo:` rewrite.
