# PROJECT_GUIDE.md — Kneep

## Опис
Веб-інтерфейс для керування Jukebox-режимом Navidrome. React SPA зі стилем Winamp.

## Архітектура

```
src/
  api/subsonic.js          — Subsonic API клієнт (auth, jukebox control, scrobble)
  api/lastfm.js            — Last.fm API клієнт (топ-виконавці та виконавці з малою кількістю скроблів)
  components/QueueItem.jsx — Drag & drop елемент черги
  utils/md5.js             — MD5 хеш для автентифікації
  utils/helpers.js         — Форматування часу
  utils/playbackManager.js — Persistence стану відтворення (localStorage)
  App.jsx                  — Головний компонент (UI + логіка)
  App.css                  — Стилі
  main.jsx                 — Entry point
```

## Стек
- React 18 + Vite 8
- @dnd-kit (drag & drop для черги; на дотикових екранах трек береться після утримання)
- Docker (Navidrome + Nginx)
- Jenkins CI/CD

## Розробка
```bash
npm install
npm run dev     # localhost:5173
npm run build   # production → dist/
```

## Деплой
```bash
bash rebuild.sh   # або через Jenkins
```
Гілка одна — `main`: у неї заходять усі зміни (короткими гілками через PR або, для дрібниць, прямим комітом), і з неї ж Jenkins деплоїть після кожного пушу.

Jenkinsfile підключається по SSH, оновлює чекаут лише через fast-forward (`git merge --ff-only`, без `reset --hard`: версію Navidrome у `Dockerfile` на сервері міняє окремий інструмент) і запускає `rebuild.sh`. Куди деплоїти, задають глобальні змінні Jenkins `PROD_IP_KNEEP`, `PROD_PORT_KNEEP`, `PROD_USER_KNEEP`, `DEPLOY_BRANCH_KNEEP`; без них збірка зупиняється з поясненням. Якщо в пуші не змінилось нічого з коду й конфігів (`src/`, `public/`, `package*.json`, `vite.config.js`, `Dockerfile`, `nginx.default.conf`, `navidrome.toml`, `rebuild.sh`), Jenkins деплой пропускає (збірка `NOT_BUILT`).

`rebuild.sh`:
- збирає фронтенд у контейнері `node` і синхронізує його в `dist/` (nginx монтує саме цю теку);
- перезапускає `jukebox-web` / `navidrome`, лише якщо від останнього успішного деплою (`refs/deploy/kneep`) змінився `nginx.default.conf` / `navidrome.toml`;
- образ Navidrome не перезбирає.

Сервер завантажується в Ubuntu або FreeBSD, і деплой іде в ту систему, яка зараз запущена. У FreeBSD плеєр працює без контейнерів, тому `rebuild.sh` там:
- так само збирає фронтенд у `dist/`;
- генерує `/usr/local/etc/nginx/kneep.conf` із `nginx.default.conf` (інші шляхи й порти) і, якщо він змінився, перечитує конфіг nginx;
- перезапускає Navidrome, якщо змінився `navidrome.toml`. Відмінності хоста (порт, mpv, звуковий пристрій) задає `/usr/local/etc/navidrome/env`.

`navidrome.vps.pw` має власний сертифікат на сервері: Pi передає TLS цього імені далі, не розшифровуючи (репо `raspie`), бо сам шифрує повільно. Сертифікат випускає й подовжує Caddy на Pi, а раз на день надсилає його сюди; `install-cert.sh` перевіряє його, кладе в `/nvme1/ssl/navidrome.vps.pw` (спільна для обох систем тека) і перечитує конфіг nginx. В Ubuntu цю теку монтує в `jukebox-web` спільний compose: `/nvme1/ssl/navidrome.vps.pw:/etc/nginx/ssl/navidrome.vps.pw:ro`.

База Navidrome в обох систем спільна, тому його версія має бути однакова: після зміни `Dockerfile` оновити й пакет у FreeBSD.

Контейнери описані не в цьому репозиторії: на проді це спільний compose-проєкт рівнем вище (`../docker-compose.yml`). `docker-compose.example.yml` — приклад для окремого запуску.

## AI Playlist (кнопка 🤖)
Генерує Up Next із 100 рандомних треків на основі Last.fm бібліотеки:
1. Отримує топ виконавців з Last.fm (500+ скроблів)
2. Шукає їх треки в Navidrome
3. Рандомно обирає 100 та додає в чергу; якщо знайшлося менше, добирає випадковими треками з бібліотеки

## Discovery Playlist (кнопка 💎)
Обернена функція до AI Playlist — генерує чергу з "прихованих перлин":
1. Отримує виконавців з Last.fm з <500 скроблів (макс. 1000 артистів, з кінця списку)
2. Перемішує список артистів та шукає їх треки в Navidrome (зупиняється після 300 знайдених)
3. Рандомно обирає 100 та додає в чергу; якщо знайшлося менше, добирає випадковими треками з бібліотеки

Обидві функції використовують одні й ті ж налаштування.

## Налаштування Last.fm
Nginx проксює `/lastfm/` → `ws.audioscrobbler.com` і сам додає користувача й API key, тож у браузер вони не потрапляють. Ключ зберігається в 1Password (запис `lastfm`). На сервер, у `/nvme1/ssl/lastfm` (спільна для обох систем тека), ключ та ім'я користувача надсилає з Mac `push-lastfm.sh`; повторювати треба лише після зміни ключа:
```bash
LASTFM_USERNAME=... LASTFM_API_KEY=op://Personal/lastfm/credential op run -- ./push-lastfm.sh localnest
```
В Ubuntu цю теку має монтувати в `jukebox-web` спільний compose: `/nvme1/ssl/lastfm:/etc/nginx/lastfm:ro`.

## Конфігурація
- `navidrome.toml` — налаштування Navidrome сервера
- `docker-compose.example.yml` — приклад Docker-сервісів (на проді їх описує спільний compose-проєкт)
- `nginx.default.conf` — HTTPS proxy, проксі для Last.fm API
- `.env` — секрети Last.fm (див `.env.example`)

