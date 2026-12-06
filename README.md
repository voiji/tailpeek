# devlink

devlink gives the dev server on your Mac a private HTTPS link. You open the link on your phone, from anywhere, and see your project change live while you or a coding agent edit it.

```sh
$ devlink
project=/Users/you/code/my-site
port=5173
started=yes
log=/Users/you/.local/state/devlink/2ad34d159bc8.log
url=https://your-mac.your-tailnet.ts.net:5173
verified=yes
first_render=2.1s
```

The link goes through [Tailscale](https://tailscale.com). Only devices that are signed in to your Tailscale account can open it. No port opens on your router, and no public URL exists.

## What it does

When you run `devlink` in a project, it does these steps:

1. It finds the dev server of the project. It looks for a process that listens on TCP from inside the project folder, and it prefers a Vite server. If nothing runs, it starts `<package manager> run dev`.
2. It serves the port on your tailnet with `tailscale serve`.
3. It requests the link through the tunnel, renders the home page once, and reports the time. A first render over 10 seconds gets a warning, because that usually means a slow import.

A server that devlink starts runs as a launchd job. It keeps running after the terminal or the agent session that started it ends. If it crashes, launchd restarts it. While it runs, `caffeinate` keeps the Mac awake.

For a dev script that is plain `vite ...`, the project needs no configuration. devlink adds `--host 127.0.0.1` and allows the tailnet name in Vite.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/wporoslo/devlink/main/install.sh | bash
```

This one command sets up everything:

1. It installs `jq` with Homebrew, if `jq` is missing.
2. It puts the `devlink` script in `~/.local/bin`, and adds that folder to your `PATH` if needed.
3. It installs the `/devlink` skill for Claude Code. The skill carries its own copy of the script.
4. If Tailscale is missing, it offers to install it with Homebrew.
5. It runs `devlink doctor`, which prints one line per prerequisite: `ok=` when it is done, `todo=` when it needs you.

The `todo=` lines are the steps that only you can do, such as signing in to Tailscale or installing it on your phone. Run `devlink doctor` again at any time to see what is left.

To update, run the same command again. To remove devlink:

```sh
curl -fsSL https://raw.githubusercontent.com/wporoslo/devlink/main/install.sh | bash -s -- --uninstall
```

You can also install only the skill, from [skills.sh](https://skills.sh): `npx skills add wporoslo/devlink`. The skill folder contains the devlink script, and the agent runs that copy. The skill downloads and installs nothing. Type `/devlink doctor` to see the `todo=` lines that are left. To use `devlink` in a terminal too, run the one-line installer.

To work on devlink itself, clone the repository and run `./install.sh` in it. From a checkout, the installer links the files, so your edits take effect at once.

## Use

```sh
devlink                 # find or start the dev server, serve it, test the link
devlink --port 5173     # use this port, skip detection
devlink status          # dev servers in the project, and every served link: alive or dead
devlink stop            # stop serving; stop the server only if devlink started it
devlink --restart       # restart a running server under devlink
devlink update          # print the update command for your kind of install
devlink doctor          # what is set up (ok=) and what is left for you (todo=)
```

In Claude Code, `/devlink` runs the script and replies with the link. It accepts the same words: `/devlink status`, `/devlink stop`, `/devlink doctor`, `/devlink 5173`.

The first time, Tailscale can ask you to enable Serve and HTTPS for your tailnet. It prints a link. Open it, enable both, and run `devlink` again.

## Limits

- devlink needs macOS, because it uses launchd and caffeinate.
- A launchd job loaded by devlink does not survive a reboot or a logout. Run `devlink` again after one. `devlink status` shows the old link as dead until you do.
- `caffeinate` stops idle sleep, and system sleep on AC power. If you close the lid on battery, the Mac still sleeps.
- If the dev script is not plain `vite`, the dev server must listen on `127.0.0.1` itself. If it listens somewhere else, devlink stops with a message.
- devlink uses `__VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS`, which Vite does not document. If a Vite release removes it, devlink stops with a message, and you set `server.allowedHosts` from `process.env.DEVLINK_HOST` in your Vite configuration.

## What the skill does on your Mac

The `/devlink` skill runs `scripts/devlink` from its own folder. It does not fetch code from the internet. Before the first run, the agent tells you what devlink changes:

- If no dev server runs, devlink starts one as a launchd job. The job keeps running after the agent session ends.
- The job keeps the Mac awake with `caffeinate` while it runs.
- `tailscale serve` makes the port available on your tailnet, and only on your tailnet.

`devlink stop` removes the link. If devlink started the job, `stop` also stops the job. The agent asks you before it restarts a dev server that you started.

## Do not use a public tunnel for this

A Vite dev server serves your source files from `/src`. A public tunnel without a login, such as a quick ngrok or cloudflared URL, lets anyone who finds the URL read your whole project.

## Test

```sh
test/run.sh
```

The test runs the installer the way `curl | bash` runs it, with a temporary home folder. Then it runs the real launchd job and caffeinate, against a fake `tailscale` command and a small fake dev server. It takes about 30 seconds and uses port 5391.

## License

MIT
