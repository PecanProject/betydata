#!/usr/bin/env bash
set -euo pipefail

# The hosted runner can have a newer system Quarto. Install the site's pinned
# release separately so verification and publishing use the same renderer.
version=1.10.19
archive="quarto-${version}-linux-amd64.tar.gz"
cd "$RUNNER_TEMP"
curl --fail --silent --show-error --location --retry 3 \
  "https://github.com/quarto-dev/quarto-cli/releases/download/v${version}/${archive}" \
  --output "$archive"
echo "8e38c2b2df6a6dbd369ea16e15acded6894545258d13a02f777f81ad18fd7973  $archive" | sha256sum --check
tar -xzf "$archive"
echo "$RUNNER_TEMP/quarto-${version}/bin" >> "$GITHUB_PATH"
