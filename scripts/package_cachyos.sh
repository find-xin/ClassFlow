#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
CACHYOS_DIR="${ROOT_DIR}/apps/cachyos"
DIST_DIR="${ROOT_DIR}/dist"
BUILD_NUM_FILE="${DIST_DIR}/.cachyos_build_number"

APP_VERSION=$(python3 - "${CACHYOS_DIR}/core/CoreVersion.h" <<'PYVERSION'
import pathlib, re, sys
source = pathlib.Path(sys.argv[1]).read_text(encoding='utf-8')
match = re.search(r'kAppVersion\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+)"', source)
if match is None:
    raise SystemExit("Missing kAppVersion in CoreVersion.h")
print(match.group(1))
PYVERSION
)

mkdir -p "${DIST_DIR}"
if [[ -n "${CLASSFLOW_BUILD_NUMBER:-}" ]]; then
  BUILD_NUMBER="${CLASSFLOW_BUILD_NUMBER}"
else
  prev=0
  if [[ -f "${BUILD_NUM_FILE}" ]]; then
    prev=$(tr -d '[:space:]' < "${BUILD_NUM_FILE}" || echo "0")
    if ! [[ "${prev}" =~ ^[0-9]+$ ]]; then
      prev=0
    fi
  fi
  BUILD_NUMBER=$((prev + 1))
fi
if ! [[ "${BUILD_NUMBER}" =~ ^[1-9][0-9]*$ ]]; then
  echo "Error: BUILD_NUMBER must be a positive integer (got '${BUILD_NUMBER}')" >&2
  exit 1
fi
echo "${BUILD_NUMBER}" > "${BUILD_NUM_FILE}"

echo "============================================================"
echo " Packaging ClassFlow for CachyOS / Arch Linux (x86_64)"
echo " Version: ${APP_VERSION}  |  Build (pkgrel): ${BUILD_NUMBER}"
echo "============================================================"

STAGE_DIR="$(mktemp -d /tmp/classflow-pkg-stage-XXXXXX)"
VERIFY_DIR="$(mktemp -d /tmp/classflow-pkg-verify-XXXXXX)"
cleanup() {
  rm -rf "${STAGE_DIR}" "${VERIFY_DIR}"
}
trap cleanup EXIT

echo "[1/5] Preparing clean PKGBUILD staging directory..."
mkdir -p "${STAGE_DIR}/cachyos"
cp -a "${CACHYOS_DIR}/core" "${STAGE_DIR}/cachyos/"
cp -a "${CACHYOS_DIR}/mcp" "${STAGE_DIR}/cachyos/"
cp -a "${CACHYOS_DIR}/platform" "${STAGE_DIR}/cachyos/"
cp -a "${CACHYOS_DIR}/app" "${STAGE_DIR}/cachyos/"
cp -a "${CACHYOS_DIR}/ui" "${STAGE_DIR}/cachyos/"
cp -a "${CACHYOS_DIR}/packaging" "${STAGE_DIR}/cachyos/"
cp -a "${CACHYOS_DIR}/CMakeLists.txt" "${STAGE_DIR}/cachyos/"
cp -a "${ROOT_DIR}/examples/antigravity/mcp_config_linux.json" "${STAGE_DIR}/cachyos/packaging/"

cp "${CACHYOS_DIR}/packaging/PKGBUILD" "${STAGE_DIR}/PKGBUILD"
sed -i -E "s/^pkgver=.*/pkgver=${APP_VERSION}/" "${STAGE_DIR}/PKGBUILD"
sed -i -E "s/^pkgrel=.*/pkgrel=${BUILD_NUMBER}/" "${STAGE_DIR}/PKGBUILD"

echo "[2/5] Running makepkg -f..."
(
  cd "${STAGE_DIR}"
  PKGDEST="${DIST_DIR}" makepkg -f --noconfirm
)

PKG_FILE="${DIST_DIR}/classflow-${APP_VERSION}-${BUILD_NUMBER}-x86_64.pkg.tar.zst"
if [[ ! -f "${PKG_FILE}" ]]; then
  echo "Error: Expected package not found at ${PKG_FILE}" >&2
  exit 1
fi

echo "[3/5] Generating SHA-256 checksum..."
(
  cd "${DIST_DIR}"
  sha256sum "$(basename "${PKG_FILE}")" > "$(basename "${PKG_FILE}").sha256"
)

echo "[4/5] Inspecting packaged payload & desktop validation..."
bsdtar -xf "${PKG_FILE}" -C "${VERIFY_DIR}"
desktop-file-validate "${VERIFY_DIR}/usr/share/applications/org.classflow.ClassFlow.desktop"
test -x "${VERIFY_DIR}/usr/bin/classflow"
test -x "${VERIFY_DIR}/usr/bin/classflow-mcp"
test -f "${VERIFY_DIR}/usr/share/icons/hicolor/scalable/apps/org.classflow.ClassFlow.svg"
test -f "${VERIFY_DIR}/usr/lib/systemd/user/classflow-notify.service"

echo "[5/5] Verifying packaged MCP transport on classflow-mcp & classflow --mcp..."
python3 "${ROOT_DIR}/scripts/test_mcp_transport.py" "${VERIFY_DIR}/usr/bin/classflow-mcp"
python3 "${ROOT_DIR}/scripts/test_mcp_transport.py" "${VERIFY_DIR}/usr/bin/classflow"

echo "============================================================"
echo " Package built & verified (NOT installed):"
echo "   Package : ${PKG_FILE}"
echo "   SHA-256 : ${PKG_FILE}.sha256"
echo "============================================================"
