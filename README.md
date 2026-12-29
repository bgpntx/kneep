# 🎵 Kneep — Navidrome Jukebox Web Player

A retro-styled web interface for controlling [Navidrome](https://www.navidrome.org/)'s Jukebox mode. Manage music playback on your server from any device — with a classic Winamp aesthetic.

![License](https://img.shields.io/badge/license-MIT-blue.svg)
![React](https://img.shields.io/badge/React-18.3-61dafb.svg)
![Vite](https://img.shields.io/badge/Vite-8.4-646cff.svg)

## Screenshot

![Kneep player — Now Playing and queue](docs/player.jpg)

## Features

- ~~**🎨 Modern UI** — Beautiful glassmorphic design with smooth animations~~ Old classic Winamp style 😜
- **Jukebox Control** — Play, pause, skip, shuffle, repeat, volume
- **Drag & Drop Queue** — Reorder your playlist with drag and drop (press and hold on touch screens)
- **Library Search** — Real-time search, click to add
- **Random Song** — Add random tracks with one click, by artists not in the queue yet
- **🤖 AI Playlist** — Generate 100-track queue from your Last.fm top artists (500+ scrobbles)
- **💎 Discovery Playlist** — Hidden gems: 100 random tracks from artists with <500 scrobbles
- **Last.fm Scrobbling** — Automatic scrobble with tab-hidden catch-up
- **Album Art** — High-quality cover art display
- **Media Session API** — Control from OS media keys / lock screen
- **Responsive** — Desktop, tablet, and mobile
- **Docker + HTTPS** — Production-ready with Nginx reverse proxy

## Prerequisites

- [Navidrome](https://www.navidrome.org/) server with Jukebox mode enabled
- [Docker](https://www.docker.com/) and Docker Compose
- [Node.js](https://nodejs.org/) 20.19+ or 22.12+ (for development)
- An ALSA audio device on the server ([MPV](https://mpv.io/) is installed in the Navidrome image)
- An SSL certificate and key (required: the player is served over HTTPS only)

## Quick Start

```bash
git clone https://github.com/bgpntx/kneep.git
cd kneep
cp .env.example .env    # Edit with your Last.fm keys
```

### Configure

1. Copy `docker-compose.example.yml` to `docker-compose.yml` and update it for your host: volume paths for the music library, the data directory and the SSL certificate and key; the audio device in `ND_MPV_CMD_TEMPLATE`; the audio group GID in `group_add`
2. Edit `navidrome.toml` — set audio device, jukebox settings, scanner schedule
3. Edit `nginx.default.conf` — update `server_name` and the `Access-Control-Allow-Origin` origin to your host; remove the last server block (`navidrome.vps.pw`), it is specific to this setup

### Build & Deploy

```bash
npm ci
npm run build
docker compose up -d
```

To redeploy after pulling changes, use the rebuild script. It builds the frontend in a Node container and restarts a container only when its config file changed:

```bash
bash rebuild.sh
```

### Access

| Port | Protocol | Description |
|------|----------|-------------|
| 8080 | HTTP | Redirects to `https://<host>/` (port 443, not 8443) |
| 8443 | HTTPS | Web interface |
| 4533 | HTTPS | Navidrome itself (web UI and API) behind the proxy |

## Development

```bash
npm install
npm run dev       # http://localhost:5173
```

The dev server proxies `/rest/*` to `localhost:4533` and `/lastfm/*` to Last.fm API (configurable in `vite.config.js`). For the 🤖 and 💎 buttons it needs `LASTFM_USERNAME` and `LASTFM_API_KEY` in its environment.

## Project Structure

```
kneep/
├── docs/                      # README screenshot
├── public/                    # Static assets
├── src/
│   ├── api/
│   │   ├── subsonic.js        # Subsonic API client (auth, jukebox, scrobble)
│   │   └── lastfm.js          # Last.fm API client (top artists, discovery)
│   ├── components/
│   │   └── QueueItem.jsx      # Drag & drop queue item
│   ├── utils/
│   │   ├── helpers.js         # Time formatting
│   │   ├── md5.js             # MD5 hash (Subsonic auth requirement)
│   │   └── playbackManager.js # Playback state persistence
│   ├── App.jsx                # Main application component
│   ├── App.css                # Styles
│   └── main.jsx               # Entry point
├── docker-compose.example.yml # Docker services (copy to docker-compose.yml)
├── Dockerfile                 # Navidrome + MPV image
├── index.html                 # Vite entry page
├── Jenkinsfile                # CI/CD pipeline
├── nginx.default.conf         # Nginx proxy config
├── navidrome.toml             # Navidrome config
├── rebuild.sh                 # Redeploy script
├── sndtest.sh                 # Host audio and folder permission check
└── vite.config.js             # Vite config
```

## Architecture

```
┌──────────────────────────────────────────────┐
│  Docker Compose                              │
│                                              │
│  ┌────────────────────────────────────────┐  │
│  │  Nginx (nginx:alpine)                  │  │
│  │  :8080 HTTP → HTTPS redirect           │  │
│  │  :8443 HTTPS → serves React SPA        │  │
│  │  :4533 HTTPS → proxy to Navidrome      │  │
│  └──────────────┬─────────────────────────┘  │
│                 │                             │
│  ┌──────────────▼─────────────────────────┐  │
│  │  Navidrome (navidrome-mpv)             │  │
│  │  :4533 internal                        │  │
│  │  Jukebox API → MPV → ALSA → /dev/snd  │  │
│  └────────────────────────────────────────┘  │
└──────────────────────────────────────────────┘
```

## Configuration

### Environment Variables (`.env`)

```bash
LASTFM_API_KEY=your_key    # Last.fm API key (for Navidrome scrobbling)
LASTFM_SECRET=your_secret  # Last.fm secret (for Navidrome scrobbling)
```

### AI Playlist Setup

The 🤖 button generates a 100-track queue from your Last.fm listening history. nginx adds the Last.fm user and API key to the requests, so they never reach the browser. Get a key at [last.fm/api](https://www.last.fm/api/account/create), then send both to the server:

```bash
LASTFM_USERNAME=... LASTFM_API_KEY=... ./push-lastfm.sh SSH_HOST
```

The 🤖 feature fetches your top artists with 500+ scrobbles, finds their tracks in Navidrome, and randomly picks 100 to add to the queue.

The 💎 Discovery button does the inverse — it picks from artists with fewer than 500 scrobbles, surfacing tracks you rarely listen to.

If either finds fewer than 100 tracks, the rest of the queue is filled with random tracks from the library.

### Navidrome (`navidrome.toml`)

Key settings:

| Setting | Default | Description |
|---------|---------|-------------|
| `Jukebox.Enabled` | `true` | Enable server-side playback |
| `Jukebox.Devices` | `U24XL` | ALSA audio device name |
| `SessionTimeout` | `24h` | Authentication session lifetime |
| `Scanner.Schedule` | `@every 24h` | Library scan interval |

### First-Time Login

1. Open the web player
2. Enter your Navidrome **username** and **password** at the bottom
3. Leave **Server URL** empty if using the Nginx proxy

## Troubleshooting

### No Audio

```bash
docker exec navidrome which mpv          # Check MPV installed
docker exec navidrome aplay -L           # List audio devices
ls -l /dev/snd/                          # Check device permissions
bash sndtest.sh                          # Host check: audio group, /dev/snd, folders (set the user and paths at its top first)
docker compose logs -f navidrome         # Check logs
```

### Authentication Issues

- Check that Navidrome is reachable at the configured URL
- Clear browser localStorage and re-login
- Check `SessionTimeout` in `navidrome.toml`

### Docker Issues

```bash
docker compose ps                        # Container status
docker compose logs -f                   # All logs
docker compose build --no-cache && docker compose up -d  # Full rebuild
```

### Permission Denied on `/dev/snd`

```bash
sudo usermod -aG audio $(whoami)         # Add user to audio group
getent group audio                       # Verify audio GID matches docker-compose.yml
```

## Security

- Token/salt auth follows [Subsonic API](http://www.subsonic.org/pages/api.jsp) standard
- Credentials stored in browser `localStorage` (no server-side session)
- HTTPS with your own certificate (for example from Let's Encrypt)
- Music library mounted read-only
- CORS on `/rest/` restricted to the origin set in `nginx.default.conf`

## License

[MIT](LICENSE)

## Acknowledgments

- [Navidrome](https://www.navidrome.org/) — Music server
- [React](https://react.dev/) — UI framework
- [Vite](https://vitejs.dev/) — Build tool
- [MPV](https://mpv.io/) — Media player
- [@dnd-kit](https://dndkit.com/) — Drag and drop
