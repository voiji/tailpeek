---
name: devlink
description: Give the current project's dev server a private live link on the tailnet, to open on a phone or another device. Use when the user asks for a live link, a preview on their phone, or to share the dev server with their own devices.
argument-hint: '[port] | status | stop | restart | doctor | setup'
allowed-tools: Bash(devlink:*), Bash(command -v devlink), Bash(lsof:*), Bash(tailscale status:*)
---

Run the `devlink` command for the project in the current working directory. Arguments: `$ARGUMENTS`

How to map the arguments:

- Empty: run `devlink`.
- A number: run `devlink --port <number>`.
- `status` or `stop`: run `devlink status` or `devlink stop`.
- `restart`: run `devlink --restart`.
- `doctor`: run `devlink doctor`.
- `setup`: do only the setup below, then stop.

## Setup

First, run `command -v devlink`. If it finds nothing, devlink is not installed. Then install it with this command:

```sh
curl -fsSL https://raw.githubusercontent.com/wporoslo/devlink/main/install.sh | bash -s -- --no-skill
```

`--no-skill` tells the installer that this skill is installed already. You do not need to ask first. Your permission settings decide: either the command runs, or the user approves it. If the user declines, give them the command so that they can run it themselves, and stop.

The installer installs the `devlink` command and `jq`. It cannot install Tailscale without the user, because that needs their password. It ends with the output of `devlink doctor`: one `ok=` or `todo=` line per prerequisite.

After an install, run `$HOME/.local/bin/devlink` by its full path in this session, because your shell does not have the new `PATH` yet.

If any `todo=` line remains, show each one to the user as a short list of steps, and stop. Do not try to do these steps yourself, because they need the user: a sign-in, a password, or their phone. When the user says that they are done, run `devlink doctor` again.

## Run

Rules:

1. If you already know the port of a dev server that you started in this session, pass it with `--port`. Otherwise, let devlink detect it. Do not guess a port.
2. Do not start the dev server yourself. If nothing runs, devlink starts the server in the background. That way, the server outlives this session.
3. If devlink says the running server blocks the host, ask the user before you run `devlink --restart`. The user can own that server, and a restart stops it.
4. If devlink says Tailscale is not running, tell the user to start the Tailscale app and sign in. Do not try to start it.
5. devlink tests the link through the tunnel. If it prints `verified=no` or exits with code 2, do not present the link as working. Report the reason from its messages. If it printed a Tailscale link to enable Serve or HTTPS, give that link too.
6. If devlink warns that the first render was slow, pass that warning on. It points to a problem in the project, not in the tunnel.

Reply with the `url=` value from the output on its own line, so that it is easy to tap on a phone. Then add one short line. Say if devlink started a new server (`started=yes`) or found a running one, and give the `first_render=` time. If the output has a `log=` path, give it.
