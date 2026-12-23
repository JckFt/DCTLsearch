#!/bin/zsh
# Qt 5.15.2 headers (the version Resolve 21.2.2 carries), only to compile. Nothing is installed or built.
# Source: the official qtbase archive (LGPL v3 / GPL), checked against the MD5 published next to it.
set -eu
cd "${0:A:h}"; mkdir -p qt; cd qt
P=qtbase-everywhere-src-5.15.2; B=https://download.qt.io/archive/qt/5.15/5.15.2/submodules
[[ -f $P.tar.xz ]] || curl -fL --retry 2 -o $P.tar.xz $B/$P.tar.xz
[[ $(md5 -q $P.tar.xz) == 0eb522ff6c2194f9690cbdcd5b33e803 ]] || { echo "wrong checksum" >&2; exit 1; }
rm -rf $P out
tar -xf $P.tar.xz $P/bin/syncqt.pl $P/include $P/src/corelib $P/src/gui $P/src/widgets $P/sync.profile $P/.qmake.conf
for m in QtCore QtGui QtWidgets; do perl $P/bin/syncqt.pl -version 5.15.2 -outdir "$PWD/out" -module $m $P > /dev/null; done
# The configuration headers Qt's build would write: every feature the headers ask about, on unless it is another system's.
python3 -I - "$PWD/out/include" "$PWD/$P/src" <<'PY'
import re, sys, pathlib
inc, src = map(pathlib.Path, sys.argv[1:3])
off = {"reduce_relocations", "opengles2", "opengles3", "opengles31", "opengles32", "egl", "xcb", "glib", "icu", "journald", "syslog", "slog2"}
seen = set()
for module, folder in (("Core", "corelib"), ("Gui", "gui"), ("Widgets", "widgets")):
    names = set()
    for f in (src / folder).rglob("*.h"):
        names.update(re.findall(r"QT_(?:REQUIRE_)?CONFIG\((\w+)\)", f.read_text(errors="ignore")))
    (inc / f"Qt{module}" / f"qt{module.lower()}-config.h").write_text(
        "".join(f"#define QT_FEATURE_{n} {-1 if n in off else 1}\n" for n in sorted(names - seen)))
    seen |= names
(inc / "QtCore" / "qconfig.h").write_text("".join(f"#define {d}\n" for d in (
    "QT_FEATURE_shared 1", "QT_FEATURE_static -1", "QT_LARGEFILE_SUPPORT 64", "QT_VISIBILITY_AVAILABLE 1",
    'QT_VERSION_STR "5.15.2"', "QT_VERSION_MAJOR 5", "QT_VERSION_MINOR 15", "QT_VERSION_PATCH 2")))
PY
echo "Qt headers ready in $PWD/out/include"
