#!/usr/bin/env bash
# Install devlink in one go:
#
#   curl -fsSL https://raw.githubusercontent.com/wporoslo/devlink/main/install.sh | bash
#
# It installs jq with Homebrew if it is missing, puts the devlink script in ~/.local/bin, installs
# the /devlink skill for Claude Code, adds ~/.local/bin to your PATH, and offers to install Tailscale.
# Run it again at any time to update. To remove devlink:
#
#   curl -fsSL https://raw.githubusercontent.com/wporoslo/devlink/main/install.sh | bash -s -- --uninstall
#
# --no-skill skips the skill, for example when skills.sh installed the skill already.
# From a checkout, ./install.sh links the files instead of copying them, so edits take effect at once.
# The skill goes to $CLAUDE_CONFIG_DIR/skills if that variable is set, else ~/.claude/skills.
set -euo pipefail

raw="${DEVLINK_RAW:-https://raw.githubusercontent.com/wporoslo/devlink/main}"
bin_dir="$HOME/.local/bin"
claude_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
skill_dir="$claude_dir/skills/devlink"
old_command="$claude_dir/commands/devlink.md"

# The script lives inside the skill folder, so a skill installed from skills.sh carries it too.
script="skills/devlink/scripts/devlink"

say() { echo "devlink install: $*"; }
die() { echo "devlink install: $*" >&2; exit 1; }

# A checkout next to this file means link mode. Piped from curl, BASH_SOURCE is not a file.
here=""
if [ -f "${BASH_SOURCE[0]:-}" ] && [ -f "$(dirname "${BASH_SOURCE[0]}")/$script" ]; then
	here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
fi

# Ask a yes/no question on the terminal. With no terminal (an agent, CI), the answer is no.
ask() {
	[ -r /dev/tty ] && [ -w /dev/tty ] || return 1
	local reply
	printf 'devlink install: %s [Y/n] ' "$1" >/dev/tty
	read -r reply </dev/tty || return 1
	case "$reply" in "" | y | Y | yes) return 0 ;; *) return 1 ;; esac
}

# Put the file $1 (a path in the repository) at $2: a link in link mode, a download otherwise.
place() {
	mkdir -p "$(dirname "$2")"
	if [ -n "$here" ]; then
		ln -sfn "$here/$1" "$2"
	else
		local tmp="$2.download"
		curl -fsSL "$raw/$1" -o "$tmp" || { rm -f "$tmp"; die "could not download $raw/$1"; }
		[ -L "$2" ] && rm "$2"
		mv "$tmp" "$2"
	fi
}

no_skill=0
[ "${1:-}" != "--no-skill" ] || no_skill=1

if [ "${1:-}" = "--uninstall" ]; then
	rm -f "$bin_dir/devlink" && say "removed $bin_dir/devlink"
	rm -rf "$skill_dir" && say "removed $skill_dir"
	[ ! -L "$old_command" ] || rm "$old_command"
	say "devlink stays running for any project you did not stop. Run 'devlink stop' in it first if you want."
	exit 0
fi

[ "$(uname -s)" = Darwin ] || die "devlink needs macOS, because it runs the dev server with launchd."

# 1. jq
if ! command -v jq >/dev/null; then
	command -v brew >/dev/null || die "devlink needs jq. Install Homebrew (https://brew.sh) or jq, then run this again."
	say "installing jq with Homebrew"
	brew install jq >/dev/null
fi

# 2. The script and the skill
place "$script" "$bin_dir/devlink"
chmod +x "$bin_dir/devlink"
say "installed $bin_dir/devlink"
if [ "$no_skill" = 0 ]; then
	# Link mode links the whole skill folder. Download mode copies its two files.
	if [ -n "$here" ]; then
		[ -L "$skill_dir" ] || rm -rf "$skill_dir"
		mkdir -p "$(dirname "$skill_dir")"
		ln -sfn "$here/skills/devlink" "$skill_dir"
	else
		[ ! -L "$skill_dir" ] || rm "$skill_dir"
		place skills/devlink/SKILL.md "$skill_dir/SKILL.md"
		place "$script" "$skill_dir/scripts/devlink"
		chmod +x "$skill_dir/scripts/devlink"
	fi
	say "installed the /devlink skill in $skill_dir"
fi
# Earlier versions installed a command file. The skill replaces it.
if [ -L "$old_command" ] || { [ -f "$old_command" ] && grep -q 'devlink' "$old_command"; }; then
	rm "$old_command" && say "removed the old command file $old_command"
fi

# 3. PATH
case ":$PATH:" in
	*":$bin_dir:"*) ;;
	*)
		case "${SHELL##*/}" in
			zsh) rc="$HOME/.zshrc" ;;
			bash) rc="$HOME/.bash_profile" ;;
			*) rc="" ;;
		esac
		line='export PATH="$HOME/.local/bin:$PATH"  # added by the devlink installer'
		if [ -n "$rc" ]; then
			grep -qF "$line" "$rc" 2>/dev/null || printf '\n%s\n' "$line" >>"$rc"
			say "added ~/.local/bin to your PATH in $rc. Open a new terminal to use devlink."
		else
			say "add $bin_dir to your PATH."
		fi
		;;
esac

# 4. Tailscale
if command -v tailscale >/dev/null || [ -d /Applications/Tailscale.app ]; then
	say "Tailscale is installed"
elif command -v brew >/dev/null && ask "Tailscale is not installed. Install it now with Homebrew?"; then
	brew install --cask tailscale
else
	say "install Tailscale from https://tailscale.com/download (or: brew install --cask tailscale)"
fi

# 5. What is left for the user. doctor prints ok= and todo= lines and exits 1 if a todo remains.
echo
if PATH="$bin_dir:$PATH" "$bin_dir/devlink" doctor; then
	echo
	echo "devlink is ready. In a project, run: devlink    (or /devlink in Claude Code)"
else
	echo
	echo "devlink is installed. Do the todo= steps above, then run devlink in a project."
fi
