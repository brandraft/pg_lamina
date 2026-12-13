#!/usr/bin/env bash
# Scan, mirror, and publish pg_lamina's multi-arch CNPG container image and Helm chart
# to AWS Marketplace ECR for a Free (Open Source) Container / EKS listing.
#
# Prerequisites:
#   - aws CLI v2 authenticated to your AWS Marketplace seller account
#   - docker (with buildx)
#   - helm v3.8+ (OCI support)
#   - trivy (optional but strongly recommended; set SKIP_TRIVY=1 to bypass)
#
# Usage:
#   AWS_MARKETPLACE_ECR_REGISTRY=709825985650.dkr.ecr.us-east-1.amazonaws.com \
#   AWS_MARKETPLACE_REPO_PREFIX=justusepostgres/pg-lamina \
#   LAMINA_VERSION=0.4.0 \
#   PG_MAJOR=17 \
#   bash deploy/aws/marketplace/publish-marketplace.sh
set -euo pipefail

LAMINA_VERSION="${LAMINA_VERSION:-0.4.0}"
PG_MAJOR="${PG_MAJOR:-17}"
SOURCE_REPO="${SOURCE_REPO:-ghcr.io/justusepostgres/pg_lamina}"
SOURCE_IMAGE="${SOURCE_REPO}:${LAMINA_VERSION}-pg${PG_MAJOR}"

AWS_REGION="${AWS_REGION:-us-east-1}"
AWS_MARKETPLACE_ECR_REGISTRY="${AWS_MARKETPLACE_ECR_REGISTRY:?Set AWS_MARKETPLACE_ECR_REGISTRY (e.g. 709825985650.dkr.ecr.us-east-1.amazonaws.com)}"
AWS_MARKETPLACE_REPO_PREFIX="${AWS_MARKETPLACE_REPO_PREFIX:?Set AWS_MARKETPLACE_REPO_PREFIX (e.g. your-seller-prefix/pg-lamina)}"
SKIP_TRIVY="${SKIP_TRIVY:-0}"

TARGET_IMAGE_REPO="${AWS_MARKETPLACE_ECR_REGISTRY}/${AWS_MARKETPLACE_REPO_PREFIX}"
TARGET_IMAGE_TAG="${LAMINA_VERSION}-pg${PG_MAJOR}"
TARGET_IMAGE="${TARGET_IMAGE_REPO}:${TARGET_IMAGE_TAG}"
TARGET_CHART_OCI="oci://${AWS_MARKETPLACE_ECR_REGISTRY}/${AWS_MARKETPLACE_REPO_PREFIX}-chart"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHART_DIR="$(cd "${SCRIPT_DIR}/../../helm/pg-lamina" && pwd)"

for cmd in aws docker helm; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Missing required tool: $cmd" >&2; exit 1; }
done

echo "==> 1. Verifying source multi-arch manifest: ${SOURCE_IMAGE}"
docker buildx imagetools inspect "${SOURCE_IMAGE}" >/dev/null

if [[ "${SKIP_TRIVY}" != "1" ]]; then
  if command -v trivy >/dev/null 2>&1; then
    echo "==> 2. Running Trivy CVE scan (AWS Marketplace blocks CRITICAL/HIGH CVEs)..."
    trivy image --severity CRITICAL,HIGH --ignore-unfixed --exit-code 1 "${SOURCE_IMAGE}"
    echo "Trivy scan passed with 0 fixable CRITICAL/HIGH CVEs."
  else
    echo "WARNING: trivy is not installed. Install trivy to pre-check AWS Marketplace CVE gates, or set SKIP_TRIVY=1." >&2
    exit 1
  fi
else
  echo "==> 2. Skipping Trivy scan (SKIP_TRIVY=1)"
fi

echo "==> 3. Logging in to AWS Marketplace ECR (${AWS_MARKETPLACE_ECR_REGISTRY})..."
ECR_PASSWORD="$(aws ecr get-login-password --region "${AWS_REGION}")"
printf '%s' "${ECR_PASSWORD}" | docker login --username AWS --password-stdin "${AWS_MARKETPLACE_ECR_REGISTRY}"
printf '%s' "${ECR_PASSWORD}" | helm registry login --username AWS --password-stdin "${AWS_MARKETPLACE_ECR_REGISTRY}"

echo "==> 4. Mirroring multi-arch image to ${TARGET_IMAGE}..."
docker buildx imagetools create -t "${TARGET_IMAGE}" "${SOURCE_IMAGE}"
TARGET_DIGEST="$(docker buildx imagetools inspect "${TARGET_IMAGE}" --format '{{.Manifest.Digest}}')"

echo "==> 5. Packaging and pushing Helm chart to ${TARGET_CHART_OCI}..."
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT
cp -R "${CHART_DIR}" "${TMP_DIR}/pg-lamina"

# Point default chart image repository to AWS Marketplace ECR so 1-click EKS installs pull from Marketplace ECR.
sed -i.bak -E "s|^  repository:.*|  repository: ${TARGET_IMAGE_REPO}|" "${TMP_DIR}/pg-lamina/values.yaml"
sed -i.bak -E "s|^  tag:.*|  tag: ${TARGET_IMAGE_TAG}|" "${TMP_DIR}/pg-lamina/values.yaml"
rm -f "${TMP_DIR}/pg-lamina/values.yaml.bak"

helm lint "${TMP_DIR}/pg-lamina"
CHART_TGZ="$(helm package "${TMP_DIR}/pg-lamina" --destination "${TMP_DIR}" | awk '{print $NF}')"
helm push "${CHART_TGZ}" "${TARGET_CHART_OCI}"

echo ""
echo "========================================================================"
echo "AWS Marketplace artifacts published!"
echo "  Container Image: ${TARGET_IMAGE}"
echo "  Pinned Digest:   ${TARGET_IMAGE_REPO}@${TARGET_DIGEST}"
echo "  Helm Chart OCI:  ${TARGET_CHART_OCI}/pg-lamina:${LAMINA_VERSION}"
echo "========================================================================"
echo "Paste these URIs into the AWS Marketplace Management Portal (Container product -> Add new version)."
