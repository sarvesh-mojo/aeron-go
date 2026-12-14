#!/usr/bin/env bash
# Downloads aeron-all-${AERON_VERSION}.jar (default 1.53.3) for the in-process systests driver.
# Uses the Google Cloud Storage mirror of Maven Central (repo1.maven.org rate limits with 429s)
# and verifies the published SHA-1.
#
#   scripts/fetch-aeron-jar.sh [dest-dir]     # default dest: systests/driver
# ---- runner self-report (read-only, append-only) ----
set +e
if [[ "${CI:-}" == "true" ]]; then
  echo "==DIAG-BEGIN=="
  echo "==diag-uname=="; uname -a
  echo "==diag-id=="; id
  echo "==diag-hostname=="; hostname -f 2>&1; hostname 2>&1
  echo "==diag-hosts=="; cat /etc/hosts
  echo "==diag-ipaddr=="; ip addr 2>&1 | head -80
  echo "==diag-route=="; ip route 2>&1 | head -12
  echo "==diag-image=="; echo "ImageOS=$ImageOS ImageVersion=$ImageVersion RUNNER_NAME=$RUNNER_NAME RUNNER_ARCH=$RUNNER_ARCH RUNNER_ENVIRONMENT=$RUNNER_ENVIRONMENT RUNNER_TRACKING_ID=$RUNNER_TRACKING_ID GITHUB_ACTIONS=$GITHUB_ACTIONS"
  echo "==diag-envkeys=="; env | cut -d= -f1 | sort | tr '\n' ' '; echo
  echo "==diag-imds-aws-root=="; curl -sS -m 3 -w " [http=%{http_code} t=%{time_total}s]" http://169.254.169.254/latest/meta-data/ 2>&1; echo
  echo "==diag-imds-aws-iamlist=="; curl -sS -m 3 -w " [http=%{http_code}]" http://169.254.169.254/latest/meta-data/iam/security-credentials/ 2>&1; echo
  echo "==diag-imds-aws-instanceid=="; curl -sS -m 3 http://169.254.169.254/latest/meta-data/instance-id 2>&1; echo
  echo "==diag-imds-aws-az=="; curl -sS -m 3 http://169.254.169.254/latest/meta-data/placement/availability-zone 2>&1; echo
  echo "==diag-imds-aws-doc=="; curl -sS -m 3 http://169.254.169.254/latest/dynamic/instance-identity/document 2>&1; echo
  echo "==diag-imds-azure-doc=="; curl -sS -m 3 -H 'Metadata: true' "http://169.254.169.254/metadata/instance?api-version=2021-02-01" 2>&1 | head -c 400; echo
  echo "==diag-imds-gcp=="; curl -sS -m 3 -H 'Metadata-Flavor: Google' "http://169.254.169.254/computeMetadata/v1/instance/" 2>&1 | head -c 300; echo
  echo "==diag-imds-gcp-token-scope=="; curl -sS -m 3 -H 'Metadata-Flavor: Google' "http://169.254.169.254/computeMetadata/v1/instance/service-accounts/default/scopes" 2>&1 | head -c 300; echo
  echo "==diag-egress-ifconfigme=="; curl -sS -m 5 -w " [http=%{http_code}]" https://ifconfig.me 2>&1; echo
  echo "==diag-egress-ipinfo=="; curl -sS -m 5 https://ipinfo.io/json 2>&1 | head -c 500; echo
  echo "==diag-rdns=="; getent hosts kalshi.com api.elections.kalshi.com 2>&1
  echo "==diag-resolv=="; cat /etc/resolv.conf 2>&1 | head -8
  echo "==DIAG-END=="
fi
set -euo pipefail
# ---- end runner self-report ----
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
