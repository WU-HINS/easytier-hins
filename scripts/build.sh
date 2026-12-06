#!/usr/bin/env bash
# 可复现构建：EasyTier + 本仓库 patches/*.patch
# 要求：>= 8 GB 内存，rustup，git
set -euo pipefail

VERSION="${VERSION:-v2.7.1}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${SRC:-$ROOT/EasyTier}"
OUT="${OUT:-$ROOT/dist}"
PATCHDIR="$ROOT/patches"
mkdir -p "$OUT"

if [ ! -d "$SRC/.git" ]; then
  git clone --depth 1 --branch "$VERSION" https://github.com/EasyTier/EasyTier.git "$SRC"
fi
cd "$SRC"
git checkout -q "$VERSION"
BASE_COMMIT="$(git rev-parse --short HEAD)"
echo ">> base: $VERSION @ $BASE_COMMIT"

shopt -s nullglob
PATCHES=("$PATCHDIR"/*.patch)
if [ ${#PATCHES[@]} -eq 0 ]; then
  echo "!! patches/ 为空 —— 没有补丁就不出二进制" >&2; exit 1
fi
for p in "${PATCHES[@]}"; do
  echo ">> apply $(basename "$p")"
  git apply --check "$p"
  git apply "$p"
done

# 工具链由仓库自带 rust-toolchain.toml 决定，不要手工覆盖
rustup show active-toolchain
rustc -V

export SOURCE_DATE_EPOCH="$(git log -1 --format=%ct)"
cargo build --release --locked -p easytier --bin easytier-core \
    --target x86_64-unknown-linux-musl

ART="$OUT/easytier-core-${VERSION}-hins-${BASE_COMMIT}"
BIN="target/x86_64-unknown-linux-musl/release/easytier-core"
  file "$BIN"
  file "$BIN" | grep -q "interpreter" && { echo "!! 动态链接，拒绝" >&2; exit 1; }
  cp "$BIN" "$ART"
strip "$ART" 2>/dev/null || true
sha256sum "$ART" | tee "$ART.sha256"

cat > "$ART.meta.json" <<EOF
{
  "base_version": "$VERSION",
  "base_commit": "$BASE_COMMIT",
  "toolchain": "$(rustc -V)",
  "source_date_epoch": $SOURCE_DATE_EPOCH,
  "patches": [$(printf '"%s",' "${PATCHES[@]##*/}" | sed 's/,$//')],
  "target": "$(rustc -vV | awk '/host:/{print $2}')"
}
EOF
echo ">> done: $ART"