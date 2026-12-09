#!/usr/bin/env bash
# End-to-end test of tailpeek on this Mac, without a real tunnel.
#
# It runs the real launchd job and caffeinate, against a fake tailscale CLI (test/fake-tailscale)
# and a fake dev server (test/fixture). The link check through the tunnel cannot pass here, because
# the fake tailnet name does not resolve, so the test expects verified=no for it.
# Run: test/run.sh   (takes about 30 seconds; uses port 5391)
# check() runs its condition with eval, so shellcheck cannot see where these variables are read.
# shellcheck disable=SC2034
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd -P)"
tailpeek="$here/../skills/tailpeek/scripts/tailpeek"
tmp="$(mktemp -d)"
export FAKE_TS_DIR="$tmp/ts" XDG_STATE_HOME="$tmp/state" TAILPEEK_VERIFY_TRIES=1
mkdir -p "$FAKE_TS_DIR" "$tmp/bin"
ln -s "$here/fake-tailscale" "$tmp/bin/tailscale"
export PATH="$tmp/bin:$PATH"
cp -R "$here/fixture" "$tmp/project"
cd "$tmp/project" || exit 1

failures=0
pass() { echo "  ok    $1"; }
# After a failed check, show what tailpeek printed, once for each output. A CI log has nothing else.
shown=""
fail() {
	echo "  FAIL  $1"; failures=$((failures + 1))
	if [ -n "${out:-}" ] && [ "$out" != "$shown" ]; then sed 's/^/        | /' <<<"$out"; shown="$out"; fi
}
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

label() { sed -n 's/^label=//p' "$XDG_STATE_HOME"/tailpeek/*.env 2>/dev/null | head -1; }
job_pid() { launchctl print "gui/$(id -u)/$1" 2>/dev/null | awk '$1 == "pid" { print $3 }'; }
cleanup() {
	local l
	l="$(label)"
	[ -z "$l" ] || launchctl bootout "gui/$(id -u)/$l" 2>/dev/null
	rm -rf "$tmp"
}
trap cleanup EXIT

echo "0. the one-line installer, piped as from curl"
home="$tmp/home"; mkdir -p "$home"
inst="$(HOME="$home" CLAUDE_CONFIG_DIR="" SHELL=/bin/zsh PATH="/usr/bin:/bin:$(dirname "$(command -v jq)")" \
	TAILPEEK_RAW="file://$here/.." bash <"$here/../install.sh" 2>&1)"; code=$?
check "the installer exits 0" '[ "$code" = 0 ]'
check "the installer ends with the doctor lines" 'grep -q "^ok=macOS" <<<"$inst"'
check "the script is in ~/.local/bin and runs" '[ -x "$home/.local/bin/tailpeek" ] && "$home/.local/bin/tailpeek" --help >/dev/null'
check "it is a copy, not a link" '[ ! -L "$home/.local/bin/tailpeek" ]'
check "the skill is in ~/.claude/skills/tailpeek" 'cmp -s "$home/.claude/skills/tailpeek/SKILL.md" "$here/../skills/tailpeek/SKILL.md"'
check "the skill carries the script, runnable" '[ -x "$home/.claude/skills/tailpeek/scripts/tailpeek" ] && cmp -s "$home/.claude/skills/tailpeek/scripts/tailpeek" "$tailpeek"'
check "the installer adds .local/bin to the PATH in .zshrc, once" '[ "$(grep -c "added by the tailpeek installer" "$home/.zshrc")" = 1 ]'
HOME="$home" CLAUDE_CONFIG_DIR="" SHELL=/bin/zsh PATH="/usr/bin:/bin:$(dirname "$(command -v jq)")" \
	TAILPEEK_RAW="file://$here/.." bash <"$here/../install.sh" >/dev/null 2>&1
check "a second run does not add the PATH line again" '[ "$(grep -c "added by the tailpeek installer" "$home/.zshrc")" = 1 ]'
HOME="$home" CLAUDE_CONFIG_DIR="" bash -s -- --uninstall <"$here/../install.sh" >/dev/null 2>&1
check "--uninstall removes the script and the skill" '[ ! -e "$home/.local/bin/tailpeek" ] && [ ! -e "$home/.claude/skills/tailpeek" ]'
HOME="$home" CLAUDE_CONFIG_DIR="" SHELL=/bin/zsh PATH="/usr/bin:/bin:$(dirname "$(command -v jq)")" \
	TAILPEEK_RAW="file://$here/.." bash -s -- --no-skill <"$here/../install.sh" >/dev/null 2>&1
check "--no-skill installs the script but not the skill" '[ -x "$home/.local/bin/tailpeek" ] && [ ! -e "$home/.claude/skills/tailpeek" ]'

echo "1. tailpeek starts the server as a launchd job"
out="$("$tailpeek" 2>&1)"; code=$?
check "exit code 2, because the fake link cannot answer" '[ "$code" = 2 ]'
check "started=yes" 'grep -qx "started=yes" <<<"$out"'
check "port=5391" 'grep -qx "port=5391" <<<"$out"'
check "url uses the tailnet name" 'grep -qx "url=https://test-mac.example.ts.net:5391" <<<"$out"'
check "verified=no" 'grep -qx "verified=no" <<<"$out"'
lbl="$(label)"; pid="$(job_pid "$lbl")"
check "launchd runs the job" '[ -n "$pid" ]'
check "caffeinate runs beside the server" 'pgrep -P "$pid" -x caffeinate >/dev/null'
check "the tunnel's request (127.0.0.1, tailnet Host) gets 200" \
	'[ "$(curl -s -o /dev/null -w "%{http_code}" -H "Host: test-mac.example.ts.net" http://127.0.0.1:5391/@vite/client)" = 200 ]'
check "another Host gets 403" \
	'[ "$(curl -s -o /dev/null -w "%{http_code}" -H "Host: evil.example.com" http://127.0.0.1:5391/)" = 403 ]'
check "tailscale serve points at 127.0.0.1:5391" 'grep -q "serve --bg --yes --https=5391 http://127.0.0.1:5391" "$FAKE_TS_DIR/calls.log"'

echo "2. a second run finds the running server"
out="$("$tailpeek" 2>&1)"
check "started=no" 'grep -qx "started=no" <<<"$out"'

echo "3. status"
check "the link is alive" '"$tailpeek" status | grep -q "port 5391 -> 127.0.0.1:5391 (alive)"'

echo "4. launchd restarts a killed server"
# Only the 127.0.0.1 listener is the fixture. Another program can hold [::1]:5391.
server() { lsof -nP -iTCP@127.0.0.1:5391 -sTCP:LISTEN -t | head -1; }
old_server="$(server)"
kill "$old_server"
for _ in $(seq 1 30); do new_server="$(server)"; [ -n "$new_server" ] && [ "$new_server" != "$old_server" ] && break; sleep 1; done
check "a new server process took over" '[ -n "$new_server" ] && [ "$new_server" != "$old_server" ]'
check "the server answers again" 'curl -s -o /dev/null -m 2 http://127.0.0.1:5391/'

echo "5. after a reboot the link is dead, and tailpeek brings it back"
# With an empty label, 'launchctl bootout gui/<uid>/' ends the whole login session, so guard it.
[ -z "$lbl" ] || launchctl bootout "gui/$(id -u)/$lbl"; sleep 1
check "status reports the link as dead" '"$tailpeek" status | grep -q "(dead"'
out="$("$tailpeek" 2>&1)"
check "started=yes" 'grep -qx "started=yes" <<<"$out"'
check "the link is alive again" '"$tailpeek" status | grep -q "(alive)"'

echo "6. stop"
pid="$(job_pid "$lbl")"
"$tailpeek" stop >/dev/null 2>&1; sleep 1
check "the job is gone" '[ -z "$(job_pid "$lbl")" ]'
check "caffeinate is gone" '! pgrep -P "$pid" -x caffeinate >/dev/null'
check "no link is served" '"$tailpeek" status | grep -q "links: none served"'
# lsof exits 1 when nothing listens, as on a fresh CI runner. tailpeek once ended there with no message.
mkdir -p "$tmp/nolsof"; printf '#!/bin/sh\nexit 1\n' >"$tmp/nolsof/lsof"; chmod +x "$tmp/nolsof/lsof"
out="$(PATH="$tmp/nolsof:$PATH" TAILPEEK_START_TIMEOUT=2 "$tailpeek" 2>&1)"; code=$?
check "when lsof finds no listener, tailpeek still starts the server and says what went wrong" \
	'[ "$code" = 1 ] && grep -q "no dev server listened within 2s" <<<"$out"'

echo "7. doctor"
out="$("$tailpeek" doctor)"; code=$?
check "with a phone on the tailnet, no todo and exit 0" '[ "$code" = 0 ] && ! grep -q "^todo=" <<<"$out"'
check "it names the phone" 'grep -qx "ok=a phone is on your tailnet: Test Phone" <<<"$out"'
out="$(FAKE_TS_NO_PHONE=1 "$tailpeek" doctor)"; code=$?
check "without a phone, exit 1 and a todo to install Tailscale on it" '[ "$code" = 1 ] && grep -q "^todo=install Tailscale on your phone" <<<"$out"'
# macOS ships /usr/bin/jq, so build a PATH with only the commands doctor needs and no jq.
mkdir -p "$tmp/nojq"; for c in uname dirname; do ln -s "$(command -v "$c")" "$tmp/nojq/$c"; done
out="$(PATH="$tmp/bin:$tmp/nojq" /bin/bash "$tailpeek" doctor 2>&1)"; code=$?
check "without jq, exit 1, a todo to install jq, and no Tailscale lines" '[ "$code" = 1 ] && grep -qx "todo=install jq: brew install jq" <<<"$out" && ! grep -q Tailscale <<<"$out"'

echo "8. Tailscale is off"
# --port 1 makes tailpeek stop right after the Tailscale step, so no server starts here.
export TAILPEEK_CONNECT_TIMEOUT=3
ln -s "$here/fake-open" "$tmp/bin/open"
ts_set() { echo "$1" >"$FAKE_TS_DIR/state"; : >"$FAKE_TS_DIR/calls.log"; }
ts_state() { cat "$FAKE_TS_DIR/state"; }
called() { grep -q "^$1" "$FAKE_TS_DIR/calls.log"; }
ts_set Stopped
out="$("$tailpeek" --port 1 </dev/null 2>&1)"; code=$?
check "without a terminal or --connect, it stops and names --connect" '[ "$code" = 1 ] && grep -q -- "tailpeek --connect" <<<"$out"'
check "and it leaves Tailscale off" '! called up && [ "$(ts_state)" = Stopped ]'
out="$("$tailpeek" doctor)"
check "doctor gives a todo that names --connect" 'grep -q "^todo=turn on Tailscale: run .tailpeek --connect." <<<"$out"'
ts_set Stopped
out="$("$tailpeek" --port 1 --connect </dev/null 2>&1)"
check "--connect runs tailscale up when Tailscale is stopped" 'called up && [ "$(ts_state)" = Running ] && grep -q "Tailscale is on" <<<"$out"'
ts_set NotRunning
out="$("$tailpeek" --port 1 --connect </dev/null 2>&1)"
check "--connect opens the app when Tailscale does not answer, then runs tailscale up" 'called "open -a Tailscale" && called up && [ "$(ts_state)" = Running ]'
ts_set Stopped
out="$(FAKE_TS_UP_FAIL=1 "$tailpeek" --port 1 --connect </dev/null 2>&1)"; code=$?
check "a failed tailscale up stops tailpeek and shows its error" '[ "$code" = 1 ] && grep -q "did not connect within 3s (state: Stopped). fake up failed" <<<"$out"'
ts_set Stopped
out="$(FAKE_TS_UP_SLEEP=6 "$tailpeek" --port 1 --connect </dev/null 2>&1)"; code=$?
check "a slow tailscale up times out after 3s" '[ "$code" = 1 ] && grep -q "did not connect within 3s" <<<"$out"'
sleep 5
check "and the stopped tailscale up does not connect later" '[ "$(ts_state)" = Stopped ]'
ts_set NotRunning
out="$(FAKE_OPEN_STATE=NotRunning "$tailpeek" --port 1 --connect </dev/null 2>&1)"; code=$?
check "an app that does not start ends in a timeout message" '[ "$code" = 1 ] && grep -q "did not start within 3s" <<<"$out" && ! called up'
ts_set NeedsLogin
out="$("$tailpeek" --port 1 --connect </dev/null 2>&1)"; code=$?
check "signed out, even with --connect: it says to sign in and runs nothing" '[ "$code" = 1 ] && grep -q "signed out" <<<"$out" && ! called up && ! called open'
# expect(1) gives tailpeek a terminal, waits for its question, and then types the answer.
answer() {
	expect -c "set timeout 10; spawn $tailpeek --port 1; expect {Turn it on?} { send \"$1\\r\" }; expect eof" 2>&1
}
ts_set Stopped
out="$(answer n)"
check "on a terminal, it asks, and a no leaves Tailscale off" 'grep -q "Tailscale stays off" <<<"$out" && ! called up && [ "$(ts_state)" = Stopped ]'
ts_set Stopped
out="$(answer "")"
check "on a terminal, Enter turns it on" 'grep -q "Tailscale is on" <<<"$out" && called up && [ "$(ts_state)" = Running ]'

echo "9. send"
# send needs no project, so it runs from a folder without a package.json.
ts_set Running
mkdir -p "$tmp/elsewhere"; cd "$tmp/elsewhere" || exit 1
echo apk >app-debug.apk; echo notes >notes.txt
inbox="$FAKE_TS_DIR/inbox"
out="$("$tailpeek" send app-debug.apk 2>&1)"; code=$?
check "with one phone, it sends there, outside a project" '[ "$code" = 0 ] && cmp -s app-debug.apk "$inbox/100.64.0.2/app-debug.apk"'
check "it prints sent=, to= and os=" 'grep -qx "sent=app-debug.apk" <<<"$out" && grep -qx "to=test-phone" <<<"$out" && grep -qx "os=iOS" <<<"$out"'
check "it turns off the progress line, which an agent cannot read" 'called "file cp --update-interval 0"'
out="$("$tailpeek" send app-debug.apk notes.txt 2>&1)"
check "several files give one sent= line each" '[ "$(grep -c "^sent=" <<<"$out")" = 2 ] && [ -f "$inbox/100.64.0.2/notes.txt" ]'
out="$("$tailpeek" send app-debug.apk --name roosty-main-abc123.apk 2>&1)"
check "--name renames the file on the phone" 'grep -qx "sent=roosty-main-abc123.apk" <<<"$out" && [ -f "$inbox/100.64.0.2/roosty-main-abc123.apk" ]'
out="$("$tailpeek" send app-debug.apk notes.txt --name x.apk 2>&1)"; code=$?
check "--name with two files is refused" '[ "$code" = 1 ] && grep -q "one file only" <<<"$out"'
out="$("$tailpeek" send app-debug.apk --to TEST-LAPTOP 2>&1)"
check "--to picks a device by name, in any case" 'grep -qx "to=test-laptop" <<<"$out" && [ -f "$inbox/100.64.0.3/app-debug.apk" ]'
out="$("$tailpeek" send app-debug.apk --to nowhere 2>&1)"; code=$?
check "an unknown --to fails and lists the devices that can receive" '[ "$code" = 1 ] && grep -q "test-phone, test-laptop" <<<"$out"'
out="$(FAKE_TS_TWO_PHONES=1 "$tailpeek" send app-debug.apk 2>&1)"; code=$?
check "with two phones and no --to, it asks for --to and sends nothing new" '[ "$code" = 1 ] && grep -q "several phones" <<<"$out" && [ ! -d "$inbox/100.64.0.4" ]'
out="$(FAKE_TS_NO_PHONE=1 "$tailpeek" send app-debug.apk 2>&1)"; code=$?
check "with no device that can receive, it says to open Tailscale on the phone" '[ "$code" = 1 ] && grep -q "Open Tailscale on the phone" <<<"$out"'
out="$("$tailpeek" send missing.apk 2>&1)"; code=$?
check "a missing file fails before any transfer" '[ "$code" = 1 ] && grep -q "no such file: missing.apk" <<<"$out"'
out="$(FAKE_TS_CP_FAIL=1 "$tailpeek" send app-debug.apk 2>&1)"; code=$?
check "a failed transfer fails, shows the error, and prints no sent=" '[ "$code" = 1 ] && grep -q "fake file cp failed" <<<"$out" && ! grep -q "^sent=" <<<"$out"'
out="$(FAKE_TS_CP_SLEEP=6 TAILPEEK_SEND_TIMEOUT=2 "$tailpeek" send app-debug.apk --name slow.apk 2>&1)"; code=$?
check "a transfer that hangs stops after TAILPEEK_SEND_TIMEOUT" '[ "$code" = 1 ] && grep -q "did not finish within 2s" <<<"$out"'
sleep 5
check "and the stopped transfer does not land later" '[ ! -f "$inbox/100.64.0.2/slow.apk" ]'
# The tailscale command from Homebrew is a shell script that runs the app's binary without exec.
# A kill of that script alone leaves the transfer running, so test through such a wrapper too.
mkdir -p "$tmp/wrapbin"
printf '#!/bin/sh\n"%s" "$@"\n' "$here/fake-tailscale" >"$tmp/wrapbin/tailscale"; chmod +x "$tmp/wrapbin/tailscale"
out="$(PATH="$tmp/wrapbin:$PATH" FAKE_TS_CP_SLEEP=6 TAILPEEK_SEND_TIMEOUT=2 "$tailpeek" send app-debug.apk --name wrapped.apk 2>&1)"; code=$?
sleep 5
check "through a wrapper script, the timeout also stops the real transfer" '[ "$code" = 1 ] && [ ! -f "$inbox/100.64.0.2/wrapped.apk" ]'
out="$(FAKE_TS_CP_NOREPLY=1 FAKE_TS_CP_SLEEP=4 TAILPEEK_SEND_TIMEOUT=2 "$tailpeek" send app-debug.apk --name noreply.apk 2>&1)"; code=$?
check "a phone that is not replying gets a message to give Taildrop a folder" '[ "$code" = 1 ] && grep -q "give Taildrop a folder" <<<"$out"'
echo ipa >app.ipa
out="$("$tailpeek" send app.ipa 2>&1)"
check "an .ipa to an iPhone gets a warning that it cannot install" 'grep -q "cannot install an .ipa" <<<"$out"'
ts_set Stopped
out="$("$tailpeek" send app-debug.apk </dev/null 2>&1)"; code=$?
check "with Tailscale off, send also asks for --connect" '[ "$code" = 1 ] && grep -q -- "tailpeek --connect" <<<"$out" && ! called up'
out="$("$tailpeek" --to x 2>&1)"; code=$?
check "--to outside send is refused" '[ "$code" = 1 ] && grep -q "works only with send" <<<"$out"'

echo
if [ "$failures" = 0 ]; then echo "all checks passed"; else echo "$failures check(s) failed"; exit 1; fi
