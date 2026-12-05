#!/bin/sh
set -eu

cd "$CI_PRIMARY_REPOSITORY_PATH"
sh MihonRuntime/fetch-runtime.sh
