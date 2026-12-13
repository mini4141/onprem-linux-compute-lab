#!/bin/sh
# "Build": byte-compile the module and package it. $1 = extra seconds of work.
set -eu
python3 -m py_compile inventory_parser.py
mkdir -p dist
tar -czf dist/inventory_parser.tgz inventory_parser.py
echo "build host: $(hostname)  extra work: ${1:-0}s"
sleep "${1:-0}"
