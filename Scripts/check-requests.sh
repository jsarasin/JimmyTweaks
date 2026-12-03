#!/bin/bash
# Compatibility alias; this suite has one owner in the shared runner.
set -euo pipefail
exec bash "$(dirname "${BASH_SOURCE[0]}")/test.sh" requests "$@"
