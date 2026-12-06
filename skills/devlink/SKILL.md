---
name: devlink
description: Give the current project's dev server a private live link on the tailnet, to open on a phone or another device. Use when the user asks for a live link, a preview on their phone, or to share the dev server with their own devices.
argument-hint: '[port] | status | stop | restart'
allowed-tools: Bash(devlink:*), Bash(lsof:*), Bash(tailscale status:*)
---

Run the `devlink` command for the project in the current working directory. Arguments: `$ARGUMENTS`

How to map the arguments:

- Empty: run `devlink`.
- A number: run `devlink --port <number>`.
- `status` or `stop`: run `devlink status` or `devlink stop`.
- `restart`: run `devlink --restart`.

If `command -v devlink` finds nothing, devlink is not installed. Ask the user for permission to install it. If they agree, run this command, then continue:

```sh
curl -fsSL https://raw.githubusercontent.com/wporoslo/devlink/main/install.sh | bash
```

Rules:

1. If you already know the port of a dev server that you started in this session, pass it with `--port`. Otherwise, let devlink detect it. Do not guess a port.
2. Do not start the dev server yourself. If nothing runs, devlink starts the server in the background. That way, the server outlives this session.
3. If devlink says the running server blocks the host, ask the user before you run `devlink --restart`. The user can own that server, and a restart stops it.
4. If devlink says Tailscale is not running, tell the user to start the Tailscale app and sign in. Do not try to start it.
5. devlink tests the link through the tunnel. If it prints `verified=no` or exits with code 2, do not present the link as working. Report the reason from its messages. If it printed a Tailscale link to enable Serve or HTTPS, give that link too.
6. If devlink warns that the first render was slow, pass that warning on. It points to a problem in the project, not in the tunnel.

Reply with the `url=` value from the output on its own line, so that it is easy to tap on a phone. Then add one short line. Say if devlink started a new server (`started=yes`) or found a running one, and give the `first_render=` time. If the output has a `log=` path, give it.
