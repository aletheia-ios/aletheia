#!/bin/sh
# usage: shrink-jar.sh IN.jar OUT.jar; ProGuard shrink, then ICU locale data cut to the locales the jre keeps
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
IN=$1
OUT=$2
JDK=${JAVA_HOME:?set JAVA_HOME to a JDK 21 with jmods}
LOCALES=${ICU_LOCALES:-en ar de es fr id it ja ko pl pt ru th tr vi zh}
LIBS=""

for m in $(tr ',' ' ' < "$HERE/modules.txt"); do
  LIBS="$LIBS -libraryjars $JDK/jmods/$m.jmod(!**.jar;!module-info.class)"
done

# shellcheck disable=SC2086
"${PROGUARD:-proguard}" @"$HERE/proguard.pro" -injars "$IN" -outjars "$OUT" $LIBS -printusage "$OUT.usage.txt"

# ICU falls back to root for a locale it has no data for; res_index lists the installed locales and stays
unzip -Z1 "$OUT" 'com/ibm/icu/impl/data/icudata/*.res' > "$OUT.res.txt"
PATTERN=$(echo "$LOCALES" | tr ' ' '|')
grep -E '/[a-z]{2,3}(_[A-Za-z0-9_]+)?\.res$' "$OUT.res.txt" | grep -v '/res_index\.res$' | grep -vE "/($PATTERN)(_[A-Za-z0-9_]+)?\.res$" > "$OUT.cut.txt" || true
[ ! -s "$OUT.cut.txt" ] || xargs -n 200 zip -q -d "$OUT" < "$OUT.cut.txt"

# every provider a service file names must still be in the jar (ProGuard does not keep them by itself)
unzip -Z1 "$OUT" > "$OUT.files.txt"
MISSING=$(unzip -Z1 "$OUT" 'META-INF/services/*' | while read -r f; do
  unzip -p "$OUT" "$f" | sed 's/#.*//; s/[[:space:]]//g' | grep -v '^$' | while read -r c; do
    grep -qxF "$(echo "$c" | tr . /).class" "$OUT.files.txt" || echo "$f: $c"
  done
done)

if [ -n "$MISSING" ]; then
  echo "service providers missing from $OUT:" >&2
  echo "$MISSING" >&2
  exit 1
fi
