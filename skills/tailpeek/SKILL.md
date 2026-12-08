---
name: tailpeek
description: Give the current project's dev server a private live link on the tailnet, to open on a phone or another device, or send a file such as a fresh app build to the phone with Taildrop. Use when the user asks for a live link, a preview on their phone, to share the dev server with their own devices, or to get a build onto their phone.
argument-hint: '[port] | status | stop | restart | doctor | send <file>'
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/tailpeek" *)
---

The tailpeek script comes with this skill, in `scripts/tailpeek` next to this file. Run it with `bash "${CLAUDE_SKILL_DIR}/scripts/tailpeek"`, in the project in the current working directory. In an agent that does not fill in `${CLAUDE_SKILL_DIR}`, use the full path of this skill folder. Do not download or install tailpeek from anywhere else.

Arguments: `$ARGUMENTS`

How to map the arguments:

- Empty: run the script with no arguments.
- A number: add `--port <number>`.
- `status`, `stop` or `doctor`: add that word.
- `restart`: add `--restart`.
- `connect`: add `--connect`.
- `send` and a file path: add `send <file>`. Pass `--to <device>` and `--name <name>` only when the user names them.

## What tailpeek changes on this Mac

Tell the user these facts before the first run in a session that can start a server:

- If no dev server runs, tailpeek starts one as a launchd background job (a job that macOS runs and restarts). The job keeps the Mac awake with `caffeinate`, and it keeps running after this session ends.
- If Tailscale is off and you pass `--connect`, tailpeek turns it on. This changes networking for the whole Mac.
- tailpeek serves the dev server port with `tailscale serve`. Only devices that are signed in to the user's Tailscale account can open the link.
- `/tailpeek stop` removes the link. If tailpeek started the job, `stop` also stops the job.
- `send` starts no server and serves nothing. It copies the file to the user's own device with Taildrop.

## Prerequisites

If tailpeek says that something is missing, run the script with `doctor`. It prints one line per prerequisite. An `ok=` line is done. A `todo=` line needs the user.

Show each `todo=` line to the user as a short list of steps, and stop. Do not do these steps yourself. The one exception is a todo that names `--connect`: follow rule 4. They need the user: a sign-in, a password, an install with Homebrew, or their phone. When the user says that they are done, run `doctor` again.

## Rules

1. If you already know the port of a dev server that you started in this session, pass it with `--port`. Otherwise, let tailpeek detect it. Do not guess a port.
2. Do not start the dev server yourself. If nothing runs, tailpeek starts it as the launchd job above.
3. If tailpeek says the running server blocks the host, ask the user before you run it with `--restart`. The user can own that server, and a restart stops it.
4. If tailpeek says Tailscale is off and names `--connect`, ask the user before you turn it on. Tailscale changes networking for the whole Mac, and perhaps the user turned it off on purpose. If the user agrees, run the script again with `--connect`. If tailpeek says Tailscale is signed out, tell the user to sign in in the Tailscale app. Do not try to sign in.
5. tailpeek tests the link through the tunnel. If it prints `verified=no` or exits with code 2, do not present the link as working. Report the reason from its messages. If it printed a Tailscale link to enable Serve or HTTPS, give that link too.
6. If tailpeek warns that the first render was slow, pass that warning on. It points to a problem in the project, not in the tunnel.

7. For `send`, a `sent=` line means that the phone received the file, not that the app installed. Do not say that the build is installed. Tell the user that the file is on the phone, and that they install it there. If `send` stops and asks for `--to`, show the user the devices it lists and ask which one.

After `send`, reply with the `sent=` and `to=` values in one line.

For the other commands, reply with the `url=` value from the output on its own line, so that it is easy to tap on a phone. Then add one short line. Say if tailpeek started a new server (`started=yes`) or found a running one, and give the `first_render=` time. If the output has a `log=` path, give it.
