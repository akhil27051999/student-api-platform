#!/usr/bin/env bash
# Verify the vendored Helm charts in helm/vendor:
#   1. every .tgz matches SHA256SUMS (what upstream published when vendored)
#   2. every unpacked chart dir holds exactly the files of its .tgz, byte for byte
# Argo CD deploys the unpacked dirs (it can't read a .tgz from Git), so (2) is
# what ties the deployed chart to the checksummed archive. No network, no temp files.
set -euo pipefail

cd "$(dirname "$0")/../helm/vendor"

shasum -a 256 -c SHA256SUMS

fail=0
for dir in */; do
  dir=${dir%/}
  archive="$dir.tgz"
  [ -f "$archive" ] || { echo "$dir/: no $archive"; fail=1; continue; }
  # Archive members are <chart-name>/<path>; the dir is <chart-name>-<version>/<path>.
  top=$(tar -tzf "$archive" | head -1 | cut -d/ -f1)
  members=$(tar -tzf "$archive" | grep -v '/$' | sed "s|^$top/||" | sort)
  files=$(cd "$dir" && find . -type f | sed 's|^\./||' | sort)
  if [ "$members" != "$files" ]; then
    echo "$dir/: file list differs from $archive"
    diff <(echo "$members") <(echo "$files") | head -10 || true
    fail=1
    continue
  fi
  while IFS= read -r f; do
    if ! tar -xzOf "$archive" "$top/$f" | cmp -s - "$dir/$f"; then
      echo "$dir/$f: content differs from $archive"
      fail=1
    fi
  done <<< "$members"
  [ "$fail" -eq 0 ] && echo "$dir/: matches $archive ($(echo "$members" | wc -l | tr -d ' ') files)"
done
exit "$fail"
