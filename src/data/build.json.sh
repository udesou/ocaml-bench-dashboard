#!/bin/sh
# The dashboard code and contract version this site was built from.
set -e
commit=$(git rev-parse --short=12 HEAD 2>/dev/null || echo unknown)
if [ -n "$(git status --porcelain --untracked-files=no 2>/dev/null)" ]; then dirty=true; else dirty=false; fi
schema=$(sed -n 's/^ *"schema_version": *"\([^"]*\)".*/\1/p' schema/json/vocab.json | head -1)
printf '{"commit":"%s","dirty":%s,"schema_version":"%s"}\n' "$commit" "$dirty" "$schema"
