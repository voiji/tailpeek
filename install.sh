#!/usr/bin/env bash
# Install devlink by linking it from this checkout, so a `git pull` here updates it.
#
#   ./install.sh             link the script into ~/.local/bin and the /devlink command into Claude Code
#   ./install.sh --uninstall remove both links
#
# The command goes to $CLAUDE_CONFIG_DIR/commands if that variable is set, else ~/.claude/commands.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd -P)"
bin_dir="$HOME/.local/bin"
cmd_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/commands"

link() {
	local src="$1" dst="$2"
	mkdir -p "$(dirname "$dst")"
	if [ -e "$dst" ] && [ ! -L "$dst" ]; then
		# A real file is in the way. Keep it unless it is identical to ours.
		cmp -s "$src" "$dst" || { echo "install: $dst exists and differs from $src. Move it away first." >&2; exit 1; }
	fi
	ln -sfn "$src" "$dst"
	echo "linked $dst -> $src"
}

if [ "${1:-}" = "--uninstall" ]; then
	for f in "$bin_dir/devlink" "$cmd_dir/devlink.md"; do
		[ -L "$f" ] && rm "$f" && echo "removed $f"
	done
	exit 0
fi

[ "$(uname -s)" = Darwin ] || { echo "install: devlink needs macOS (it runs the dev server with launchd)." >&2; exit 1; }

link "$here/devlink" "$bin_dir/devlink"
link "$here/commands/devlink.md" "$cmd_dir/devlink.md"

missing=""
for tool in tailscale jq curl lsof; do command -v "$tool" >/dev/null || missing="$missing $tool"; done
[ -z "$missing" ] || echo "install: also install:$missing (for example with Homebrew)."
case ":$PATH:" in *":$bin_dir:"*) ;; *) echo "install: add $bin_dir to your PATH." ;; esac
echo "done. Run 'devlink' in a project, or '/devlink' in Claude Code."
