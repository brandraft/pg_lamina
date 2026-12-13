# AWS Marketplace Submission Checklist (`pg_lamina` — Free Container / EKS Listing)

This guide covers publishing `pg_lamina` as a **\$0 (Free / Open Source)** Container + CloudNativePG Helm Chart product on AWS Marketplace. Customers pay only AWS for their own EKS compute and EBS/S3 storage.

---

## 1. One-Time Seller Setup

1. Sign in to the **AWS Marketplace Management Portal** (`https://aws.amazon.com/marketplace/management/`) using your AWS account.
2. Complete **Seller Registration** (business/organization profile + IAM permissions). Because the listing is strictly **Free (\$0)**, payout banking/tax disbursement setup is not required.
3. Under **Products → Container → Create container product**, request your AWS Marketplace ECR repositories:
   - Container image repo: `<seller-prefix>/pg-lamina`
   - Helm chart repo: `<seller-prefix>/pg-lamina-chart`

---

## 2. Scan & Push Release Artifacts

Run [`publish-marketplace.sh`](publish-marketplace.sh) against each new release tag:

```sh
AWS_MARKETPLACE_ECR_REGISTRY=709825985650.dkr.ecr.us-east-1.amazonaws.com \
AWS_MARKETPLACE_REPO_PREFIX=<your-seller-prefix>/pg-lamina \
LAMINA_VERSION=0.4.0 \
PG_MAJOR=17 \
bash deploy/aws/marketplace/publish-marketplace.sh
```

What this verifies before pushing:
- Multi-arch (`linux/amd64` + `linux/arm64` Graviton) manifest integrity.
- **Trivy CVE scan** (`CRITICAL`/`HIGH` fixable vulnerabilities fail the script so AWS Marketplace's automated scanner won't reject the submission).
- `helm lint` on the packaged CloudNativePG chart with the Marketplace ECR image URI baked in.

---

## 3. Ready-to-Paste Listing Metadata

- **Product Title:** `pg_lamina — Native Columnar Analytics for PostgreSQL (CloudNativePG)`
- **Pricing Model:** `Free` (\$0.00/hour software fee; MIT License)
- **Short Description:**
  > Pure-Rust granular columnar storage and vectorized SIMD analytical query engine running natively inside PostgreSQL 17–19 on Amazon EKS via CloudNativePG.
- **Highlights:**
  1. **OLAP-class speed inside PostgreSQL:** ClickBench Global Top 10 Hot (10.51s) and #1 fastest PostgreSQL analytics extension, with zero external database or ETL pipeline.
  2. **Automated HA & PITR via CloudNativePG:** Multi-AZ primary/standby streaming replication, automated failover, rolling upgrades, and S3 WAL archiving/recovery.
  3. **Multi-Arch Ready (x86_64 & AWS Graviton):** Prebuilt Linux `amd64` and `arm64` images with `shared_preload_libraries = 'pg_lamina'` enabled for the persistent native SIMD engine.
- **Categories:** `Databases` → `Data Warehousing`, `Relational Databases`
- **Support Information:**
  - Support URL: `https://github.com/justusepostgres/pg_lamina/issues`
  - Documentation URL: `https://justusepostgres.github.io/pg_lamina/`
  - Support Email: *(add your maintainer/support email)*

---

## 4. Customer Deployment Instructions (Paste into "Usage Instructions")

```sh
# 1. Install CloudNativePG operator in your Amazon EKS cluster (one-time)
helm repo add cnpg https://cloudnative-pg.github.io/charts
helm upgrade --install cnpg cnpg/cloudnative-pg \
  --namespace cnpg-system --create-namespace

# 2. Authenticate Helm to AWS Marketplace ECR
aws ecr get-login-password --region us-east-1 \
  | helm registry login --username AWS --password-stdin 709825985650.dkr.ecr.us-east-1.amazonaws.com

# 3. Deploy a 2-node HA pg_lamina cluster on gp3 EBS volumes
helm upgrade --install pg-lamina \
  oci://709825985650.dkr.ecr.us-east-1.amazonaws.com/<your-seller-prefix>/pg-lamina-chart/pg-lamina \
  --version 0.4.0 \
  --namespace analytics --create-namespace \
  --set storage.storageClass=gp3

# 4. Verify cluster readiness and extension
kubectl -n analytics get cluster pg-lamina -w
kubectl -n analytics port-forward svc/pg-lamina-rw 5432:5432
psql "postgresql://postgres@127.0.0.1:5432/analytics" \
  -c "SELECT extversion FROM pg_extension WHERE extname = 'pg_lamina';"
```

---

## 5. Pre-Submission Quality Gate

- [ ] Trivy scan passes with 0 fixable `CRITICAL`/`HIGH` CVEs.
- [ ] Tested `helm upgrade --install` on a real Amazon EKS cluster (both `amd64` and Graviton `arm64` node groups if advertising both).
- [ ] Verified failover (`kubectl cnpg promote`) and `lamina.query(...)` after WAL replay.
- [ ] Updated `SUPPORT` contact email and verified MIT license URL (`https://github.com/justusepostgres/pg_lamina/blob/main/LICENSE`).
- [ ] Set a reminder to re-push updated base images whenever Debian/PostgreSQL security patches land so AWS Marketplace vulnerability checks stay green.
