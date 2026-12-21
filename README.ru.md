[English](README.md) | [Українська](README.uk.md) | **Русский**

# libvirt-exporter-rebuild

[![release](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/release.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/release.yml)
[![release scan](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/scan.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/scan.yml)
[![checks](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/checks.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/checks.yml)
[![upstream](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/upstream.yml/badge.svg)](https://github.com/extoor/libvirt-exporter-rebuild/actions/workflows/upstream.yml)
[![license](https://img.shields.io/github/license/extoor/libvirt-exporter-rebuild)](LICENSE)

[prometheus-libvirt-exporter](https://github.com/inovex/prometheus-libvirt-exporter) (метрики Prometheus хостов
libvirt и их виртуальных машин), собранный из релиза upstream без известных уязвимостей HIGH / CRITICAL: бинарники
релиза для linux/amd64 и linux/arm64, без образа контейнера.

## Зачем

В бинарнике релиза upstream 2.7.0 8 находок HIGH (trivy): он собран Go 1.27.4 (6 CVE стандартной библиотеки,
исправлены в 1.27.5) и использует `golang.org/x/net` v0.63.0 (2 CVE, исправлены в v0.64.0).

## Чем отличается от upstream

| | upstream 2.7.0 | эта сборка |
|---|---|---|
| Исходники | тег v2.7.0 | тот же коммит, закреплён в `upstream.env` |
| Go | 1.27.4 | `GO_VERSION` из `upstream.env` (1.27.5) |
| Зависимости | `go.mod` upstream | `go.mod` upstream с заменами из [overrides.txt](overrides.txt) (`golang.org/x/net` v0.64.0) |
| Сборка | статическая, `netgo`, `-s -w`, версия в ldflags | то же, плюс `-trimpath` и время коммита как время файлов (воспроизводимо) |
| Платформы | Linux, FreeBSD, macOS; несколько архитектур; deb / rpm; образы | Linux amd64 и arm64, только архивы |
| Версия (`--version`) | `2.7.0` | `2.7.0-sec` (`2.7.0-sec-r<n>` для следующих сборок) |

Флаги, метрики и веб-конфигурация (`--web.config.file`: TLS, basic auth из Prometheus exporter-toolkit) — как в
upstream: см. [README upstream](https://github.com/inovex/prometheus-libvirt-exporter#readme).

## Загрузка

Релиз `v<версия>` (например, `v2.7.0-sec`) на [странице релизов](https://github.com/extoor/libvirt-exporter-rebuild/releases):

```
https://github.com/extoor/libvirt-exporter-rebuild/releases/download/v2.7.0-sec/prometheus-libvirt-exporter_2.7.0-sec_linux_amd64.tar.gz
https://github.com/extoor/libvirt-exporter-rebuild/releases/download/v2.7.0-sec/prometheus-libvirt-exporter_2.7.0-sec_linux_arm64.tar.gz
https://github.com/extoor/libvirt-exporter-rebuild/releases/download/v2.7.0-sec/SHA256SUMS
```

В корне каждого архива: `prometheus-libvirt-exporter` (статический бинарник, права 0755), `LICENSE`, `README.md`.
В `SHA256SUMS` по строке `<sha256>  <архив>` на архив. Проверка загрузки:

```sh
sha256sum -c --ignore-missing SHA256SUMS
gh attestation verify prometheus-libvirt-exporter_2.7.0-sec_linux_amd64.tar.gz -R extoor/libvirt-exporter-rebuild
```

## Использование (systemd)

```sh
tar -xzf prometheus-libvirt-exporter_2.7.0-sec_linux_amd64.tar.gz -C /tmp prometheus-libvirt-exporter
install -m 0755 /tmp/prometheus-libvirt-exporter /usr/local/bin/
```

Пример юнита, не от root (сокет только для чтения libvirtd `/var/run/libvirt/libvirt-sock-ro` по умолчанию открыт
всем пользователям, `unix_sock_ro_perms = "0777"`); проверьте его на своём хосте:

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

`web.yml` (TLS и basic auth; пароль как хеш bcrypt, например `htpasswd -nBC 12 prometheus`):

```yaml
tls_server_config:
  cert_file: /etc/prometheus-libvirt-exporter/tls.crt
  key_file: /etc/prometheus-libvirt-exporter/tls.key
basic_auth_users:
  prometheus: <хеш bcrypt>
```

Файлы должны быть доступны на чтение пользователю сервиса (при `DynamicUser=yes`: каталог, читаемый всеми, или
`LoadCredential=` / постоянные пользователь и группа).

## Версии

- релиз `<версия-upstream>-sec` (git-тег `v2.7.0-sec`), `<версия-upstream>-sec-r<n>` для пересборки той же версии
  upstream с изменениями здесь (патч-релиз Go, замены зависимостей, конфигурация сборки); см.
  [CHANGELOG.md](CHANGELOG.md);
- тег релиза создаётся один раз и никогда не переносится.

## Как собирается и проверяется

- `upstream.env` закрепляет релиз, его коммит, версию Go и ревизию; `fetch-upstream.sh` клонирует его в `./src`,
  проверяет коммит и останавливается, если у upstream изменились лицензия, конфигурация GoReleaser или юнит systemd
  (`LICENSE` и копии в `upstream/`).
- `apply-overrides.sh` (`before.hooks` GoReleaser) выполняет `go get` для каждой строки `overrides.txt`,
  `go mod tidy`, `go mod verify` в `./src` и задаёт там `toolchain` Go; сообщает о заменах, которые upstream уже
  догнал.
- `.goreleaser.yaml` собирает бинарники, архивы и `SHA256SUMS`; публикует workflow после проверок.
- `test-dist.sh`: имена и состав архивов, контрольные суммы, build info обоих бинарников (версия Go, статическая
  сборка, `-trimpath`, версия релиза, версии замен), `--version`, `--help` показывает `--web.config.file`, и запуск
  с веб-конфигурацией: HTTPS отвечает 401 без тестовых учётных данных и 200 с ними.
- `release.yml`: на каждый pull request и push — snapshot-сборка с `test-dist.sh`, `govulncheck` (модуль и
  бинарники) и trivy по `dist/` (любая HIGH / CRITICAL — ошибка); на `main`, если тега релиза ещё нет, — сборка
  релиза с теми же проверками, аттестация происхождения, затем GitHub Release (заметки из записи CHANGELOG). Раз в
  неделю — только тест. Pull requests Dependabot (actions) сливаются, когда тест зелёный; мажорные обновления
  оставляются человеку.
- `scan.yml`: ежедневное сканирование trivy бинарников последнего релиза (вкладка Security, красный значок при новой
  CVE); `upstream.yml`: ежедневная проверка нового релиза upstream и нового патч-релиза Go (красный значок, затем
  обновление вручную); `checks.yml`: gitleaks, shellcheck, actionlint, `goreleaser check`, версия в CHANGELOG.

Локальная сборка (нужны Go и GoReleaser; Go версии ниже `GO_VERSION` сам переключится на неё):

```sh
./fetch-upstream.sh
RELEASE_VERSION=$(./release-tag.sh | cut -c2-) goreleaser release --snapshot --clean
./test-dist.sh <бинарник для этой машины>   # на linux/amd64 без аргумента
```

Новый релиз upstream: прочитать его заметки, задать `LIBVIRT_EXPORTER_VERSION`, `LIBVIRT_EXPORTER_COMMIT` и
`REVISION=1` в `upstream.env`, запустить `./fetch-upstream.sh` и `./apply-overrides.sh` (убрать замены, о которых он
скажет, что они не нужны), добавить запись в CHANGELOG, push. Новый патч-релиз Go: задать `GO_VERSION`, поднять
`REVISION`, запись в CHANGELOG, push.

## Лицензия

MIT ([LICENSE](LICENSE), лицензия upstream, есть в каждом архиве): prometheus-libvirt-exporter и файлы этого
репозитория.
