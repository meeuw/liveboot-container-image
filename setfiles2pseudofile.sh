#!/bin/bash
set -eu
sed -E 's|^\./(.*) matched by (.*)|"\1" x security.selinux=\2|' | sed 's|\\|\\\\|g'
