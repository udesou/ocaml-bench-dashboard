#!/bin/sh
# The run's data exactly as this site ingested it: contract/manifest.json,
# contract/measurements/**/*.ndjson and experiment.yml, unchanged. Unzipped
# into a directory, it rebuilds the dashboard with BENCH_RUN_DIR=<dir>.
set -e
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
files=$(find contract/manifest.json contract/measurements -type f \( -name manifest.json -o -name '*.ndjson' \) | sort)
[ -f experiment.yml ] && files="$files experiment.yml"
zip -q -X "$tmp/run.zip" $files
cat "$tmp/run.zip"
