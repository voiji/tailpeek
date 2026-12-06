---
description: Give the current project's dev server a private live link on the tailnet, for a phone or another device
argument-hint: "[port] | status | stop | restart"
allowed-tools: Bash(devlink:*), Bash(lsof:*), Bash(tailscale status:*)
---

Run the `devlink` script (in `~/.local/bin`) for the project in the current working directory. Arguments: `$ARGUMENTS`

How to map the arguments:

- Empty: run `devlink`.
- A number: run `devlink --port <number>`.
- `status` or `stop`: run `devlink status` or `devlink stop`.
- `restart`: run `devlink --restart`.

Rules:

1. If you already know the port of a dev server that you started in this session, pass it with `--port`. Otherwise, let devlink detect it. Do not guess a port.
2. Do not start the dev server yourself. devlink starts it in the background if nothing runs, so that it outlives this session.
3. If devlink says the running server blocks the host, ask the user before you run `devlink --restart`, because that restarts a server that the user may have started.
4. If devlink says Tailscale is not running, tell the user to start the Tailscale app. Do not try to start it.

5. devlink tests the link through the tunnel. If it prints `verified=no` or exits with code 2, do not present the link as working. Report the reason from its messages, and the Tailscale link to enable Serve or HTTPS if it printed one.
6. If devlink warns that the first render was slow, pass that warning on. It points to a problem in the project, not in the tunnel.

Reply with the `url=` value from the output on its own line, so that it is easy to tap on a phone. Add one short line that says if devlink started a new server (`started=yes`) or found a running one, with the `first_render=` time, and give the `log=` path if there is one.
