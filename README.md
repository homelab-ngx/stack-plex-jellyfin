# stack-plex-jellyfin

[Plex](https://www.plex.tv) and [Jellyfin](https://jellyfin.org), two media
servers for the same libraries, as a stack for [homelab-ngx](https://github.com/homelab-ngx/homelab-ngx).
[WatchState](https://github.com/arabcoders/watchstate) keeps what you
watched the same in both, and [Tautulli](https://tautulli.com) monitors Plex
Media Server.

Plex, Jellyfin and Tautulli are built from nixpkgs. WatchState runs from its
image under podman inside the stack. The stack installs under the name
`players`.

## Tautulli

Tautulli monitors Plex Media Server and keeps its play history and
statistics in SQLite under `/var/lib/tautulli`.

On first start Tautulli creates a setup login with username `tautulli` and a
random password, and writes it to `tautulli.service`'s logs. Read it from
Logs on the stack's page or `homelab services logs <stack>-tautulli`. Sign
in at `https://tautulli.<your domain>` and finish the wizard to set your own
username and password and link your Plex account.

Plex runs in the same stack, so enter `localhost` and port `32400` in the
wizard or under Settings > Plex Media Server.

Before each start the stack sets Tautulli's address and port to `0.0.0.0`
and `8181`, and turns Enable HTTP Proxy on so Caddy's forwarded headers
work. A change to those settings in Settings > Web Interface is undone at
the next start. Every other setting stays as you set it.

Tautulli supports its own username and password and Plex account sign-in. It
has no OIDC sign-in, so the stack has no variables for one.

## Jellyfin on the internet

A stack can open port 443 on the host, so an attacker who takes over Jellyfin
could try the host's other routes. Set `JELLYFIN_INTERNET_ONLY` to `yes` and
restart `jellyfin.service` to stop that. Jellyfin then answers its clients and
can open connections to public addresses and inside the stack only. It cannot
reach a tuner on your LAN or a sign-in server behind the host's proxy.

The variable does not apply to Plex, WatchState and Tautulli.

## Getting started

1. Add the stack: `homelab stacks add github:homelab-ngx/stack-plex-jellyfin`,
   or Add stack on the dashboard's Stacks page.
2. On the stack's page, set `MEDIA_DIR` to the folder with your movies and
   shows. The servers read it through the folder's group.
3. Approve the grants and start the stack.
4. Open `https://plex.<your domain>` and `https://jellyfin.<your domain>`,
   sign in, and add libraries under `/pool/media`.
5. Open `https://watchstate.<your domain>` and add both servers by their
   routes.
6. Read Tautulli's first-run password from `tautulli.service`'s logs, open
   `https://tautulli.<your domain>`, and connect it to Plex at `localhost`
   port `32400`.

Plex apps find Plex on the LAN by GDM, and DLNA players find Plex's DLNA
server by SSDP, through the host's discovery relay. Turn DLNA on in Plex's
settings for the second. Jellyfin's own LAN discovery is not relayed: its
apps connect to `https://jellyfin.<your domain>`.

For hardware transcoding, turn it on in each server's transcoder settings.
In Jellyfin choose Video Acceleration API (VAAPI) and the device
`/dev/dri/renderD128`. The stack has the VAAPI drivers for AMD GPUs and for
Intel GPUs from Broadwell (2014) on, and Intel's OpenCL drivers, which
Jellyfin needs to convert HLG. It does not have Intel's Quick Sync
(QSV) runtime, and Jellyfin fails to convert with QSV selected.
Set the transcode folders to `/var/cache/transcode/plex` and
`/var/cache/transcode/jellyfin`. That folder is the stack's scratch: the
host puts it in RAM when it has RAM to spare, with up to 8 GiB, and on
disk otherwise. It is empty after every restart and never backed up.
In RAM it can be too small for films with a high bitrate: Jellyfin then
stops with "No space left on device" in its FFmpeg log. In that case add a
folder on a disk to the stack, writable for the stack's media group, and
name it in the transcoder settings instead.
Servers set up with `/run/plex-transcode` and `/run/jellyfin-transcode`
keep working: those paths lead to the new folders.

<!-- manifest:start -->
<!-- Made from homelab-stack.json. Change the manifest, not these lines. -->

Plex and Jellyfin media servers, WatchState play-state sync and Tautulli Plex monitoring.

## Services

- [Plex](https://www.plex.tv) (`plex.service`): Media server for streaming personal movies, TV shows and music.
- [Jellyfin](https://jellyfin.org) (`jellyfin.service`): Free software media server for streaming personal movies, TV shows and music.
- [WatchState](https://github.com/arabcoders/watchstate) (`podman-watchstate.service`): Self-hosted tool that syncs play state across Plex, Jellyfin and Emby.
- [Tautulli](https://tautulli.com) (`tautulli.service`): A Python based monitoring and tracking tool for Plex Media Server.

## Grants

You approve each of these before the stack starts.

- Route: `plex.<your domain>` to port 32400 in the stack.
- Route: `jellyfin.<your domain>` to port 8096 in the stack.
- Route: `watchstate.<your domain>` to port 8088 in the stack.
- Route: `tautulli.<your domain>` to port 8181 in the stack.
- Storage: the directory in `MEDIA_DIR`, at `/pool/media` in the stack, read-write.
- GPU: the render devices of the host, `/dev/dri`.
- Port: 32400/tcp on the host to port 32400 in the stack, from the LAN of the host.
- Port: 32469/tcp on the host to port 32469 in the stack, from the LAN of the host.
- Discovery: Plex GDM searches between the LAN of the host and the stack.
- Discovery: SSDP (DLNA, UPnP) searches and announcements between the LAN of the host and the stack.
- Containers: Podman runs in the stack.

## Variables

| Name | Kind | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `MEDIA_DIR` | path | yes |  | The media libraries Plex and Jellyfin show. Its group becomes the stack's media group, which both read as. |
| `JELLYFIN_INTERNET_ONLY` | env | no |  | Set to yes when people outside your network can reach Jellyfin. Jellyfin then cannot open connections to the host or to private addresses. |

## Backup

The stack recommends these directories. None is backed up until you add it to a backup.

- Plex settings: `/var/lib/plex` in the stack.
  - Without `/Plex Media Server/Metadata/**`. Posters and descriptions. Plex downloads them again.
  - Without `/Plex Media Server/Media/**`. Preview thumbnails and other files Plex makes from the library.
  - Without `/Plex Media Server/Cache/**`. Plex's cache. It fills again.
  - Without `/Plex Media Server/Plug-in Support/Caches/**`. Plex's cache. It fills again.
  - Without `/Plex Media Server/Codecs/**`. Codecs Plex downloads when it needs them.
  - Without `/Plex Media Server/Drivers/**`. Graphics drivers Plex downloads when it needs them.
  - Without `/Plex Media Server/Updates/**`. Downloaded updates.
  - Without `/Plex Media Server/Logs/**`. Log files.
  - Without `/Plex Media Server/Crash Reports/**`. Crash reports.
  - Without `/Plex Media Server/Diagnostics/**`. Diagnostic files.
- Jellyfin settings: `/var/lib/jellyfin` in the stack.
  - Without `/metadata/**`. Posters and descriptions. Jellyfin downloads them again.
  - Without `/data/metadata/**`. Posters and descriptions. Jellyfin downloads them again.
  - Without `/data/subtitles/**`. Downloaded subtitles. Jellyfin fetches them again.
  - Without `/cache/**`. Jellyfin's cache. It fills again.
  - Without `/log/**`. Log files.
- WatchState settings: `/var/lib/watchstate` in the stack.
  - Without `/cache/**`. WatchState's cache. It fills again.
  - Without `/logs/**`. Log files.
  - Without `/profiler/**`. Diagnostic files.
- Tautulli database copy: `/var/backup/tautulli` in the stack.
- Tautulli settings: `/var/lib/tautulli` in the stack.
  - Without `/tautulli.db*`. The live database. The database copy covers it.
  - Without `/backups/**`. Tautulli's own backups. The database copy covers them.
  - Without `/cache/**`. Cached artwork and images. Tautulli downloads them again.
  - Without `/logs/**`. Log files.

A backup run starts `tautulli-dump.service` in the stack and waits for it before it copies.

## Health

An update is kept when all of this holds, and rolled back when it does not.

- `plex.service` is active.
- `jellyfin.service` is active.
- `podman-watchstate.service` is active.
- `tautulli.service` is active.

Manifest version 1.3, built with nixpkgs `nixos-unstable`. Runs on [homelab-ngx](https://github.com/homelab-ngx/homelab-ngx).

<!-- manifest:end -->

## License

MIT, see [LICENSE](LICENSE). Plex Media Server is not free software. nixpkgs
builds it as an unfree package, which this stack allows.
`icons/watchstate.png` is WatchState's logo, from
[arabcoders/watchstate](https://github.com/arabcoders/watchstate) (MIT).
