#!/usr/bin/env bash
set -euo pipefail

mkdir -p obj bin
as src/main.s -o obj/main.o
ld obj/main.o -o bin/main

echo "Build complete: ./bin/main"
