# git для RHEL/Rocky 8: свежие версии апстрима в пакетной логике дистрибутива

Пакеты собираются **из родного spec Rocky 8** — тот же `git.spec`, что и в
AppStream, только с поднятой `Version:`. Поэтому набор подпакетов, имена,
зависимости и раскладка совпадают с дистрибутивными, а версия — свежая.

Сборка живёт внутри **Apptainer** (`rockylinux:8`), ничего на хост не ставится.

## Быстрый старт

```sh
curl -fsSL https://raw.githubusercontent.com/imsavin/git-el8-rpms/main/get.sh | bash
```

или руками:

```sh
git clone https://github.com/imsavin/git-el8-rpms
cd git-el8-rpms && ./build.sh
```

Готовые RPM — в `~/.bld/out/rpms/` (рабочую папку можно другую:
`GIT_RPMS_WORKDIR=/mnt/big ./build.sh`). Для текущей версии из `VERSIONS`
это 19 пакетов (`git-instaweb` — только с `WITH_INSTAWEB=1`, см. «Опции сборки»):

```
git git-all git-core git-core-doc git-daemon git-email git-svn gitweb gitk
git-gui git-subtree git-credential-libsecret perl-Git perl-Git-SVN
+ git-debuginfo git-debugsource git-core-debuginfo git-daemon-debuginfo
  git-credential-libsecret-debuginfo
```

На настоящей Rocky/RHEL 8 это штатный апгрейд дистрибутивного git:

```sh
dnf upgrade ./*.rpm
```

## Репозиторий

```
VERSIONS                    версия git и sha256 исходников — единственное место,
                            где версия задаётся
build.sh                    сборка: готовит входы, зовёт apptainer, показывает результат
get.sh                      «склонировать и сразу собрать» (curl | bash)
update-version.sh           ./update-version.sh 2.57.0 — поднять версию (см. ниже)
container/rocky8.def        Apptainer: dnf builddep из спека -> rpmbuild -> раскладка RPM
SPECS/git.spec              spec Rocky 8.10 с поднятой версией
SPECS/upstream/…            оригинальный spec Rocky 8.10 (git-2.43.7-1.el8_10) для сверки
SPECS/changes-from-rocky-8.10.diff
                            все наши правки спека одной диффой
SOURCES/                    файлы, которые требует spec (конфиги gitweb/git-daemon/
                            git-instaweb, unit'ы, шаблоны .gitignore, gpg-ключ Junio)
```

Исходный tar.xz в репозиторий не кладётся (11 МБ), `build.sh` качает его сам с
kernel.org и сверяет `SHA256` из `VERSIONS`; spec дополнительно проверяет
GPG-подпись Junio Hamano (`.tar.sign`).

## Новая версия git

```sh
./update-version.sh 2.57.0     # правит VERSIONS + Version: в спеке, регенерирует diff
git diff
./build.sh
```

Скрипт сверяет sha256 по официальному `sha256sums.asc`. Если апстрим что-то
переложили в дереве (бывало: `contrib/emacs`, `contrib/hg-to-git`, `*.txt` →
`*.adoc`), `rpmbuild` честно упадёт — правки смотреть в `SPECS/git.spec`.

## Опции сборки

| переменная | что делает |
|---|---|
| `GIT_RPMS_WORKDIR=/путь` | рабочая папка (по умолчанию `~/.bld`): туда же кладутся RPM |
| `WITH_TESTS=1` | гонять тестовый набор git в `%check` (+~40 минут) |
| `NO_RUST=1` | собрать без rust-компонентов (`NO_RUST=YesPlease` для make) |
| `WITH_INSTAWEB=1` | собрать подпакет `git-instaweb` (по умолчанию выключен: он тянет `httpd`) |
| `SKIP_TEST=1` | не запускать смоук-тест внутри образа |
| `APPTAINER=/путь` | другой бинарь apptainer/singularity |

Смоук-тест (`%test` в def) ставит полученные пакеты в контейнер и проверяет
`git version`, коммит, `git fsck --strict`, наличие `git-subtree`/`git-pack-objects`,
шаблоны хуков, `perl -MGit`. Он пишется в tmpfs, поэтому образ не портится, и
тот же тест можно запускать отдельно:

```sh
sudo apptainer test --writable-tmpfs ~/.bld/rocky8-git.sif
```

## Что изменено в дистрибутивном спеке

Полный список — в `SPECS/changes-from-rocky-8.10.diff` (~300 строк, в основном
удаление патчей). Кратко, для git 2.56.1:

1. `Version: 2.43.7` → `2.56.1`, удалены патчи 0–8 (всё уже в апстриме;
   проверено `patch --dry-run --fuzz=0` на 2.43.7).
2. `BuildRequires: rust cargo` — в 2.56.x часть кода на Rust (`Cargo.toml`,
   `rust-version = 1.49`, внешних крейтов нет). В RHEL8 есть rust/cargo 1.97
   из AppStream; отключается `NO_RUST=1`.
3. `%check`: цели `make test` в новых версиях нет → `DEVELOPER=1
   TEST_END_OF_MIGRATION=required make development test`.
4. Layout 2.56.x: man-исходники `.txt` → `.adoc`; удалены `contrib/hg-to-git`
   (переехал в `git-svn`), `contrib/emacs`, спец-обработка `contrib/hooks`;
   man-страница `gitremote-helpers.1` переименована в `git-gitremote-helper.1`.
5. `%configure`: `NO_TCLTK`/`NO_TKSCR` убраны из общей строки (на x86_64 нужен
   tcl/tk для `--tcltk=gpl`), остались только для не-x86_64; для `-debuginfo`
   отладочные флаги теперь уходят и Rust'у (`RUST_DEBUG_FLAGS`).
6. `git-gui`/`gitk`/`gitk-wish`: шебанг `#!/usr/bin/tclsh` → `tclsh8.6`
   (в RHEL8 `/usr/bin/tclsh` отсутствует).
7. `%preun` для `perl-Git`/`perl-Git-SVN` перенесён в `%pre`: RPM 4.14
   использует new-style скрипты, и «perl-Git-SVN requires perl-Git = %{EVR}»
   иначе нарушался при удалении.
8. `git-instaweb` — опциональный подпакет (`%bcond_with instaweb`), по
   умолчанию не собирается: он единственный тянет `httpd`. При
   `--without instaweb` из buildroot и из дерева исходников вычищаются
   `git-instaweb`, man-страница и `Documentation/*instaweb*` (по образцу
   cvs/p4), поэтому они не попадают ни в `git-core-doc`, ни в список
   распакованных файлов; `git-all` их больше не требует.

## Замечания по хосту (почему именно так)

* Сборка идёт под `sudo`: Apptainer 1.3.2 без root не может смонтировать
  `/proc` в этом ядре (`failed to mount proc filesystem: operation not permitted`
  — дочерний user namespace не даёт смонтировать свежий procfs).
* `APPTAINER_TMPDIR`/`APPTAINER_CACHEDIR` указывают на рабочую папку, а не на
  `/tmp` (в `/tmp` обычно сотня мегабайт).
* bind — строго в `/mnt`: Apptainer требует существующий каталог назначения,
  `/mnt` есть в базовом образе. В `$WORK/spec` он попадает как `/mnt/spec`,
  `$WORK/out` — как `/mnt/out`.
* Spec тянет зависимости сам через `dnf builddep`, поэтому список BR в репо
  не дублируется.

## Лицензии

`SPECS/git.spec` и `SOURCES/` — из пакета `git-2.43.7-1.el8_10.src.rpm`
(Rocky Linux, GPLv2); скрипты репозитория — MIT-0, используйте как свои.
