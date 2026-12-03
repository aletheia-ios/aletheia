#!/bin/sh
# Gate: a test that configures an image cache gives it a cache of its own (ALE-25).

cd "$(dirname "$0")/../.." || exit 1

bad=$(grep -rn 'ReaderImage\.configure(' Tests --include='*.swift' | grep -v 'in: ')

if [ -n "$bad" ]; then
    echo "tests: ReaderImage.configure( is called without in:, so it writes the shared reader cache."
    echo "That limit then leaks into every test that runs afterwards: ALE-25's readerConfigureSetsCap"
    echo "changed the global cache until it was given a private one. Make an"
    echo "ImageCache(name: \"configure-\\(UUID().uuidString)\") and pass it as in:."
    printf '%s\n' "$bad"
    exit 1
fi
