[English](README.md) | **Українська** | [Русский](README.ru.md)

# libvirt-exporter-rebuild

[![release](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/release.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/release.yml)
[![release scan](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/scan.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/scan.yml)
[![checks](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/checks.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/checks.yml)
[![upstream](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/upstream.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/upstream.yml)
[![license](https://img.shields.io/github/license/extoor/libvirt-exporter-rebuild)](LICENSE)

[prometheus-libvirt-exporter](https://github.com/inovex/prometheus-libvirt-exporter) (метрики Prometheus хостів
libvirt та їхніх віртуальних машин), зібраний з релізу upstream без відомих вразливостей HIGH / CRITICAL: бінарники
релізу для linux/amd64 і linux/arm64, без образу контейнера.

## Навіщо

У бінарнику релізу upstream 2.7.0 8 знахідок HIGH (trivy): він зібраний Go 1.27.4 (6 CVE стандартної бібліотеки,
виправлені в 1.27.5) і використовує `golang.org/x/net` v0.63.0 (2 CVE, виправлені у v0.64.0).

## Чим відрізняється від upstream

| | upstream 2.7.0 | ця збірка |
|---|---|---|
| Сирці | тег v2.7.0 | той самий коміт, закріплений в `upstream.env` |
| Go | 1.27.4 | `GO_VERSION` з `upstream.env` (1.27.5) |
| Залежності | `go.mod` upstream | `go.mod` upstream із замінами з [overrides.txt](overrides.txt) (`golang.org/x/net` v0.64.0) |
| Збірка | статична, `netgo`, `-s -w`, версія в ldflags | те саме, плюс `-trimpath` і час коміту як час файлів (відтворювано) |
| Платформи | Linux, FreeBSD, macOS; кілька архітектур; deb / rpm; образи | Linux amd64 і arm64, лише архіви |
| Версія (`--version`) | `2.7.0` | `2.7.0-sec` (`2.7.0-sec-r<n>` для наступних збірок) |

Прапорці, метрики та вебконфігурація (`--web.config.file`: TLS, basic auth з Prometheus exporter-toolkit) — як в
upstream: див. [README upstream](https://github.com/inovex/prometheus-libvirt-exporter#readme).

## Завантаження

Реліз `v<версія>` (наприклад, `v2.7.0-sec`) на [сторінці релізів](https://github.com/extoor/libvirt-exporter-rebuild/releases):

```
https://github.com/extoor/libvirt-exporter-rebuild/releases/download/v2.7.0-sec/prometheus-libvirt-exporter_2.7.0-sec_linux_amd64.tar.gz
https://github.com/extoor/libvirt-exporter-rebuild/releases/download/v2.7.0-sec/prometheus-libvirt-exporter_2.7.0-sec_linux_arm64.tar.gz
https://github.com/extoor/libvirt-exporter-rebuild/releases/download/v2.7.0-sec/SHA256SUMS
```

У корені кожного архіву: `prometheus-libvirt-exporter` (статичний бінарник, права 0755), `LICENSE`, `README.md`.
У `SHA256SUMS` по рядку `<sha256>  <архів>` на архів. Перевірка завантаження:

```sh
sha256sum -c --ignore-missing SHA256SUMS
gh attestation verify prometheus-libvirt-exporter_2.7.0-sec_linux_amd64.tar.gz -R extoor/libvirt-exporter-rebuild
```

## Використання (systemd)

```sh
tar -xzf prometheus-libvirt-exporter_2.7.0-sec_linux_amd64.tar.gz -C /tmp prometheus-libvirt-exporter
install -m 0755 /tmp/prometheus-libvirt-exporter /usr/local/bin/
```

Приклад юніта, не від root (сокет лише для читання libvirtd `/var/run/libvirt/libvirt-sock-ro` типово відкритий
усім користувачам, `unix_sock_ro_perms = "0777"`); перевірте його на своєму хості:

```ini
# /etc/systemd/system/prometheus-libvirt-exporter.service
[Unit]
Description=Prometheus libvirt exporter
After=network-online.target libvirtd.service
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/prometheus-libvirt-exporter --web.listen-address=:9177 \
  --web.config.file=/etc/prometheus-libvirt-exporter/web.yml
DynamicUser=yes
NoNewPrivileges=yes
CapabilityBoundingSet=
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
MemoryMax=128M
TasksMax=64
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

`web.yml` (TLS і basic auth; пароль як хеш bcrypt, наприклад `htpasswd -nBC 12 prometheus`):

```yaml
tls_server_config:
  cert_file: /etc/prometheus-libvirt-exporter/tls.crt
  key_file: /etc/prometheus-libvirt-exporter/tls.key
basic_auth_users:
  prometheus: <хеш bcrypt>
```

Файли мають бути доступні для читання користувачу сервісу (з `DynamicUser=yes`: каталог, який читають усі, або
`LoadCredential=` / постійні користувач і група).

## Версії

- реліз `<версія-upstream>-sec` (git-тег `v2.7.0-sec`), `<версія-upstream>-sec-r<n>` для перезбірки тієї самої
  версії upstream зі змінами тут (патч-реліз Go, заміни залежностей, конфігурація збірки); див.
  [CHANGELOG.md](CHANGELOG.md);
- тег релізу створюється один раз і ніколи не переноситься.

## Як збирається і перевіряється

- `upstream.env` закріплює реліз, його коміт, версію Go і ревізію; `fetch-upstream.sh` клонує його в `./src`,
  перевіряє коміт і зупиняється, якщо в upstream змінилися ліцензія, конфігурація GoReleaser або юніт systemd
  (`LICENSE` і копії в `upstream/`).
- `apply-overrides.sh` (`before.hooks` GoReleaser) виконує `go get` для кожного рядка `overrides.txt`,
  `go mod tidy`, `go mod verify` у `./src` і задає там `toolchain` Go; повідомляє про заміни, які upstream уже
  наздогнав.
- `.goreleaser.yaml` збирає бінарники, архіви і `SHA256SUMS`; публікує workflow після перевірок.
- `test-dist.sh`: імена і склад архівів, контрольні суми, build info обох бінарників (версія Go, статична збірка,
  `-trimpath`, версія релізу, версії замін), `--version`, `--help` показує `--web.config.file`, і запуск з
  вебконфігурацією: HTTPS відповідає 401 без тестових облікових даних і 200 з ними.
- `release.yml`: на кожен pull request і push — snapshot-збірка з `test-dist.sh`, `govulncheck` (модуль і
  бінарники) і trivy по `dist/` (будь-яка HIGH / CRITICAL — помилка); на `main`, якщо тегу релізу ще немає, — збірка
  релізу з тими самими перевірками, атестація походження, потім GitHub Release (нотатки з запису CHANGELOG). Щотижня
  — лише тест. Pull requests Dependabot (actions) зливаються, коли тест зелений; мажорні оновлення залишаються
  людині.
- `scan.yml`: щоденне сканування trivy бінарників останнього релізу (вкладка Security, червоний значок за нової
  CVE); `upstream.yml`: щоденна перевірка нового релізу upstream і нового патч-релізу Go (червоний значок, потім
  оновлення вручну); `checks.yml`: gitleaks, shellcheck, actionlint, `goreleaser check`, версія в CHANGELOG.

Локальна збірка (потрібні Go і GoReleaser; Go версії, нижчої за `GO_VERSION`, сам перемкнеться на неї):

```sh
./fetch-upstream.sh
RELEASE_VERSION=$(./release-tag.sh | cut -c2-) goreleaser release --snapshot --clean
./test-dist.sh <бінарник для цієї машини>   # на linux/amd64 без аргументу
```

Новий реліз upstream: прочитати його нотатки, задати `LIBVIRT_EXPORTER_VERSION`, `LIBVIRT_EXPORTER_COMMIT` і
`REVISION=1` в `upstream.env`, запустити `./fetch-upstream.sh` і `./apply-overrides.sh` (прибрати заміни, про які
він скаже, що вони не потрібні), додати запис у CHANGELOG, push. Новий патч-реліз Go: задати `GO_VERSION`, підняти
`REVISION`, запис у CHANGELOG, push.

## Ліцензія

MIT ([LICENSE](LICENSE), ліцензія upstream, є в кожному архіві): prometheus-libvirt-exporter і файли цього
репозиторію.
