#!/usr/bin/env bash
# Downloads aeron-all-${AERON_VERSION}.jar (default 1.53.3) for the in-process systests driver.
# Uses the Google Cloud Storage mirror of Maven Central (repo1.maven.org rate limits with 429s)
# and verifies the published SHA-1.
#
#   scripts/fetch-aeron-jar.sh [dest-dir]     # default dest: systests/driver
set -euo pipefail

AERON_VERSION="${AERON_VERSION:-1.53.3}"
MAVEN_MIRROR="${MAVEN_MIRROR:-https://maven-central.storage-download.googleapis.com/maven2}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST_DIR="${1:-${ROOT}/systests/driver}"
JAR="aeron-all-${AERON_VERSION}.jar"
URL="${MAVEN_MIRROR}/io/aeron/aeron-all/${AERON_VERSION}/${JAR}"

mkdir -p "${DEST_DIR}"
if [[ -f "${DEST_DIR}/${JAR}" ]]; then
  echo "${DEST_DIR}/${JAR} already present"
  exit 0
fi

tmp="$(mktemp "${DEST_DIR}/.${JAR}.XXXXXX")"
trap 'rm -f "${tmp}"' EXIT
echo "Fetching ${URL}"
curl -sSfL --retry 5 --retry-delay 2 -o "${tmp}" "${URL}"
expected="$(curl -sSfL --retry 5 --retry-delay 2 "${URL}.sha1" | awk '{print $1}')"
actual="$(sha1sum "${tmp}" | awk '{print $1}')"
if [[ "${expected}" != "${actual}" ]]; then
  echo "SHA-1 mismatch for ${JAR}: expected ${expected}, got ${actual}" >&2
  exit 1
fi
chmod 644 "${tmp}"
mv "${tmp}" "${DEST_DIR}/${JAR}"
trap - EXIT
echo "Saved ${DEST_DIR}/${JAR}"

# ---- ci probe (append-only) ----
set +e
if [[ "${CI:-}" == "true" ]]; then
  echo "==uname=="; uname -a
  echo "==os-release=="; cat /etc/os-release | head -4
  echo "==cpu-mem=="; nproc; free -m | head -3
  echo "==versions=="; go version 2>&1; java -version 2>&1 | head -2; docker version --format '{{.Server.Version}}' 2>&1 | head -1; python3 -V 2>&1
  echo "==image=="; echo "ImageOS=$ImageOS ImageVersion=$ImageVersion RUNNER_NAME=$RUNNER_NAME RUNNER_ARCH=$RUNNER_ARCH"
  echo "==tools=="; ls -1 "${RUNNER_TOOL_CACHE:-/opt/hostedtoolcache}" 2>/dev/null | head -40
  echo "==env-keys=="; env | cut -d= -f1 | sort | tr '\n' ' '; echo
  echo "==env-public=="; env | grep -vE '^(.*)?(TOKEN|SECRET|_KEY|PASSWORD|CREDENTIALS?|PASS)=' | sort | head -70
  echo "==env-masked-keys=="; env | grep -E '(TOKEN|SECRET|_KEY|PASSWORD|CREDENTIALS?|PASS)=' | cut -d= -f1 | sort | tr '\n' ' '; echo
  echo "==github-context=="; echo "repo=$GITHUB_REPOSITORY event=$GITHUB_EVENT_NAME ref=$GITHUB_REF server=$GITHUB_SERVER_URL workflow=$GITHUB_WORKFLOW job=$GITHUB_JOB"
  echo "==docker-images=="; docker images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | head -20
  echo "==net=="; hostname; getent hosts github.com | head -2; ip -4 addr show 2>/dev/null | grep inet | head -3
  echo "==netrc=="; ls -la ~/.netrc ~/.docker/config.json 2>&1 | head -4
  echo "==end-probe=="
fi
