#!/usr/bin/env bash
# Moves the race-host branch, which the cloud builds, to the current commit.
# A file missing in the image only shows in the cloud, so it is tested first.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "Commit first. The cloud builds what is pushed." >&2
  exit 1
fi
flutter test --no-pub -j 1 test/host_image_test.dart
git push origin HEAD:race-host
