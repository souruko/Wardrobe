#!/bin/sh
# Run the Wardrobe suite as both an English client and a German/French one.
#
#   cd Wardrobe && sh tests/run_all.sh

set -e

LUA=${LUA:-lua5.1}

echo "--- English client ---"
$LUA tests/run.lua

echo
echo "--- German / French client ---"
$LUA tests/run.lua euro

echo
echo "both locales pass"
