# tailpeek

tailpeek gives the dev server on your Mac a private HTTPS link. You open the link on your phone, from anywhere, and see your project change live while you or a coding agent edit it.

```sh
$ tailpeek
project=/Users/you/code/my-site
port=5173
started=yes
log=/Users/you/.local/state/tailpeek/2ad34d159bc8.log
url=https://your-mac.your-tailnet.ts.net:5173
verified=yes
first_render=2.1s
```

The link goes through [Tailscale](https://tailscale.com). Only devices that are signed in to your Tailscale account can open it. No port opens on your router, and no public URL exists.

## What it does

When you run `tailpeek` in a project, it does these steps:

1. It finds the dev server of the project. It looks for a process that listens on TCP from inside the project folder, and it prefers a Vite server. If nothing runs, it starts `<package manager> run dev`.
2. It serves the port on your tailnet with `tailscale serve`.
3. It requests the link through the tunnel, renders the home page once, and reports the time. A first render over 10 seconds gets a warning, because that usually means a slow import.

A server that tailpeek starts runs as a launchd job. It keeps running after the terminal or the agent session that started it ends. If it crashes, launchd restarts it. While it runs, `caffeinate` keeps the Mac awake.

For a dev script that is plain `vite ...`, the project needs no configuration. tailpeek adds `--host 127.0.0.1` and allows the tailnet name in Vite.

## Install

Install tailpeek with Homebrew:

```sh
brew install voiji/tap/tailpeek
tailpeek doctor
```

Homebrew installs a tagged release, and it checks the download against a sha256 hash in the formula. It also installs `jq`. `tailpeek doctor` prints one line per prerequisite. An `ok=` line is done. A `todo=` line needs you. For example, if Tailscale is missing, it tells you to install it.

To use the `/tailpeek` skill in Claude Code, link it from the Homebrew install:

```sh
mkdir -p ~/.claude/skills
ln -sfn "$(brew --prefix)/opt/tailpeek/share/tailpeek/skills/tailpeek" ~/.claude/skills/tailpeek
```

The link points at the current version, so it keeps working after `brew upgrade tailpeek`. To remove tailpeek, run `brew uninstall tailpeek` and `rm ~/.claude/skills/tailpeek`.

### One-line installer

If you do not use Homebrew for tailpeek, this command installs it from the main branch:

```sh
curl -fsSL https://raw.githubusercontent.com/voiji/tailpeek/main/install.sh | bash
```

This one command sets up everything:

1. If `jq` is missing, it installs `jq` with Homebrew.
2. It puts the `tailpeek` script in `~/.local/bin`. If that folder is not on your `PATH`, it adds it.
3. It installs the `/tailpeek` skill for Claude Code. The skill carries its own copy of the script.
4. If Tailscale is missing, it offers to install it with Homebrew.
5. It runs `tailpeek doctor`, which prints one line per prerequisite. An `ok=` line is done. A `todo=` line needs you.

The `todo=` lines are the steps that only you can do, such as signing in to Tailscale or installing it on your phone. Run `tailpeek doctor` again at any time to see what is left.

To update, run the same command again. To remove tailpeek:

```sh
curl -fsSL https://raw.githubusercontent.com/voiji/tailpeek/main/install.sh | bash -s -- --uninstall
```

You can also install only the skill, from [skills.sh](https://skills.sh): `npx skills add voiji/tailpeek`. The skill folder contains the tailpeek script, and the agent runs that copy. The skill downloads and installs nothing. Type `/tailpeek doctor` to see the `todo=` lines that are left. To use `tailpeek` in a terminal too, run the one-line installer.

To work on tailpeek itself, clone the repository and run `./install.sh` in it. From a checkout, the installer links the files, so your edits take effect at once.

## Use

```sh
tailpeek                 # find or start the dev server, serve it, test the link
tailpeek --port 5173     # use this port, skip detection
tailpeek status          # dev servers in the project, and every served link: alive or dead
tailpeek stop            # stop serving; stop the server only if tailpeek started it
tailpeek --restart       # restart a running server under tailpeek
tailpeek --connect       # turn on Tailscale first if it is off, without a question
tailpeek update          # print the update command for your kind of install
tailpeek doctor          # what is set up (ok=) and what is left for you (todo=)
```

In Claude Code, `/tailpeek` runs the script and replies with the link. It accepts the same words: `/tailpeek status`, `/tailpeek stop`, `/tailpeek doctor`, `/tailpeek 5173`.

The first time, Tailscale can ask you to enable Serve and HTTPS for your tailnet. It prints a link. Open it, enable both, and run `tailpeek` again.

If Tailscale is off, tailpeek asks before it turns it on, because Tailscale changes networking for the whole Mac. If Tailscale does not answer, tailpeek opens the Tailscale app. If Tailscale is stopped, tailpeek runs `tailscale up`. With no terminal to ask on, tailpeek stops and tells you to run `tailpeek --connect`. If you are signed out, tailpeek stops and tells you to sign in in the Tailscale app. It never signs in for you.

## Limits

- tailpeek needs macOS, because it uses launchd and caffeinate.
- A launchd job loaded by tailpeek does not survive a reboot or a logout. Run `tailpeek` again after one. `tailpeek status` shows the old link as dead until you do.
- `caffeinate` stops idle sleep, and system sleep on AC power. If you close the lid on battery, the Mac still sleeps.
- If the dev script is not plain `vite`, the dev server must listen on `127.0.0.1` itself. If it listens somewhere else, tailpeek stops with a message.
- tailpeek uses `__VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS`, which Vite does not document. If a Vite release removes it, tailpeek stops with a message, and you set `server.allowedHosts` from `process.env.TAILPEEK_HOST` in your Vite configuration.

## What the skill does on your Mac

The `/tailpeek` skill runs `scripts/tailpeek` from its own folder. It does not fetch code from the internet. Before the first run, the agent tells you what tailpeek changes:

- If no dev server runs, tailpeek starts one as a launchd job. The job keeps running after the agent session ends.
- The job keeps the Mac awake with `caffeinate` while it runs.
- `tailscale serve` makes the port available on your tailnet, and only on your tailnet.

`tailpeek stop` removes the link. If tailpeek started the job, `stop` also stops the job. The agent asks you before it restarts a dev server that you started, and before it turns on Tailscale.

## Do not use a public tunnel for this

A Vite dev server serves your source files from `/src`. A public tunnel without a login, such as a quick ngrok or cloudflared URL, lets anyone who finds the URL read your whole project.

## Test

```sh
test/run.sh
```

The test runs the installer the way `curl | bash` runs it, with a temporary home folder. Then it runs the real launchd job and caffeinate, against a fake `tailscale` command and a small fake dev server. It takes about 30 seconds and uses port 5391.

## License

MIT
