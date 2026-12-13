#!/usr/bin/env bash
# Reusable Ubuntu 24.04 bootstrap script for AWS, GCP, Azure, and bare-metal VMs.
# Installs PostgreSQL (17/18/19), verifies & installs the official pg_lamina tarball,
# formats/mounts an optional dedicated data disk, auto-tunes memory/CPU settings,
# enables TLS + shared_preload_libraries='pg_lamina', and initializes the extension.
set -euo pipefail

PG_MAJOR="${PG_MAJOR:-17}"
LAMINA_VERSION="${LAMINA_VERSION:-v0.4.0}"
DB_NAME="${DB_NAME:-analytics}"
DB_USER="${DB_USER:-postgres}"
DB_PASSWORD="${DB_PASSWORD:?DB_PASSWORD must be set}"
DATA_DEVICE="${DATA_DEVICE:-}"
DATA_MOUNT="${DATA_MOUNT:-/var/lib/pg_lamina}"
LISTEN_ADDRESSES="${LISTEN_ADDRESSES:-*}"
ALLOWED_CIDR="${ALLOWED_CIDR:-0.0.0.0/0}"

export DEBIAN_FRONTEND=noninteractive

echo "[pg_lamina] Installing PostgreSQL ${PG_MAJOR} from PGDG on Ubuntu 24.04..."
apt-get update -y
apt-get install -y --no-install-recommends ca-certificates curl gnupg openssl lsb-release
install -d -m 0755 /usr/share/keyrings
curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc -o /usr/share/keyrings/postgresql.asc
echo "deb [signed-by=/usr/share/keyrings/postgresql.asc] https://apt.postgresql.org/pub/repos/apt noble-pgdg main" \
  > /etc/apt/sources.list.d/pgdg.list
apt-get update -y
apt-get install -y --no-install-recommends "postgresql-${PG_MAJOR}" "postgresql-client-${PG_MAJOR}"

echo "[pg_lamina] Downloading and verifying pg_lamina ${LAMINA_VERSION}..."
ARCH="$(dpkg --print-architecture)"
TARBALL="pg_lamina-${LAMINA_VERSION}-pg${PG_MAJOR}-ubuntu24.04-${ARCH}.tar.gz"
BASE_URL="https://github.com/justusepostgres/pg_lamina/releases/download/${LAMINA_VERSION}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

curl -fsSL "${BASE_URL}/${TARBALL}" -o "${TMP_DIR}/${TARBALL}"
curl -fsSL "${BASE_URL}/SHA256SUMS" -o "${TMP_DIR}/SHA256SUMS"
(cd "${TMP_DIR}" && sha256sum --ignore-missing --check SHA256SUMS)
tar -xzf "${TMP_DIR}/${TARBALL}" -C "${TMP_DIR}"
bash "${TMP_DIR}/pg_lamina-${LAMINA_VERSION}-pg${PG_MAJOR}-ubuntu24.04-${ARCH}/install.sh"

# Mount dedicated data disk if provided (e.g., AWS EBS/NVMe, GCP persistent disk, Azure managed disk)
if [[ -n "${DATA_DEVICE}" && -b "${DATA_DEVICE}" ]]; then
  echo "[pg_lamina] Preparing dedicated data volume ${DATA_DEVICE} -> ${DATA_MOUNT}..."
  if ! blkid "${DATA_DEVICE}" >/dev/null 2>&1; then
    mkfs.ext4 -F -m 0 -E lazy_itable_init=0,lazy_journal_init=0 "${DATA_DEVICE}"
  fi
  mkdir -p "${DATA_MOUNT}"
  UUID="$(blkid -s UUID -o value "${DATA_DEVICE}")"
  if ! grep -q "${UUID}" /etc/fstab; then
    echo "UUID=${UUID} ${DATA_MOUNT} ext4 defaults,noatime,nofail 0 2" >> /etc/fstab
  fi
  mount -a

  systemctl stop "postgresql@${PG_MAJOR}-main" || systemctl stop postgresql || true
  if [[ ! -f "${DATA_MOUNT}/PG_VERSION" ]]; then
    rsync -a "/var/lib/postgresql/${PG_MAJOR}/main/" "${DATA_MOUNT}/"
    chown -R postgres:postgres "${DATA_MOUNT}"
    chmod 0700 "${DATA_MOUNT}"
  fi
  sed -i "s|^data_directory = .*|data_directory = '${DATA_MOUNT}'|" "/etc/postgresql/${PG_MAJOR}/main/postgresql.conf"
fi

# Auto-tune PostgreSQL memory & workers based on host hardware
TOTAL_RAM_MB="$(awk '/MemTotal/ {printf "%d", $2/1024}' /proc/meminfo)"
CPU_CORES="$(nproc)"
# Keep shared_buffers modest (~20% RAM, capped at 16GB) so OS page cache + pg_lamina native engine have ample headroom
SHARED_BUFFERS_MB=$(( TOTAL_RAM_MB / 5 ))
if (( SHARED_BUFFERS_MB < 256 )); then SHARED_BUFFERS_MB=256; fi
if (( SHARED_BUFFERS_MB > 16384 )); then SHARED_BUFFERS_MB=16384; fi
EFFECTIVE_CACHE_MB=$(( (TOTAL_RAM_MB * 7) / 10 ))
MAX_WORKERS=$(( CPU_CORES > 16 ? CPU_CORES : 16 ))

CONF_DIR="/etc/postgresql/${PG_MAJOR}/main"
mkdir -p "${CONF_DIR}/conf.d"

cat > "${CONF_DIR}/conf.d/99-pg-lamina.conf" <<EOF
# Managed by pg_lamina 1-click cloud bootstrap
listen_addresses = '${LISTEN_ADDRESSES}'
shared_preload_libraries = 'pg_lamina'
shared_buffers = '${SHARED_BUFFERS_MB}MB'
effective_cache_size = '${EFFECTIVE_CACHE_MB}MB'
max_worker_processes = ${MAX_WORKERS}
max_connections = 200
wal_level = replica
max_wal_size = '4GB'
checkpoint_completion_target = 0.9
ssl = on
password_encryption = 'scram-sha-256'
EOF

# Require TLS + scram-sha-256 for remote connections
if ! grep -q "# pg_lamina remote access" "${CONF_DIR}/pg_hba.conf"; then
  cat >> "${CONF_DIR}/pg_hba.conf" <<EOF

# pg_lamina remote access
hostssl all all ${ALLOWED_CIDR} scram-sha-256
EOF
fi

systemctl enable postgresql
systemctl restart "postgresql@${PG_MAJOR}-main" || systemctl restart postgresql

echo "[pg_lamina] Configuring superuser password, database '${DB_NAME}', and extension..."
sudo -u postgres psql -v ON_ERROR_STOP=1 --set=pw="${DB_PASSWORD}" <<'SQL'
ALTER USER postgres WITH PASSWORD :'pw';
SQL

if [[ "${DB_USER}" != "postgres" ]]; then
  sudo -u postgres psql -v ON_ERROR_STOP=1 --set=usr="${DB_USER}" --set=pw="${DB_PASSWORD}" <<'SQL'
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'usr') THEN
    EXECUTE format('CREATE ROLE %I WITH LOGIN SUPERUSER PASSWORD %L', :'usr', :'pw');
  END IF;
END $$;
SQL
fi

sudo -u postgres psql -v ON_ERROR_STOP=1 -tc "SELECT 1 FROM pg_database WHERE datname = '${DB_NAME}'" \
  | grep -q 1 || sudo -u postgres createdb -O "${DB_USER}" "${DB_NAME}"

sudo -u postgres psql -v ON_ERROR_STOP=1 -d "${DB_NAME}" -c "CREATE EXTENSION IF NOT EXISTS pg_lamina;"

echo "[pg_lamina] Bootstrap complete! PostgreSQL ${PG_MAJOR} + pg_lamina ${LAMINA_VERSION} is ready on port 5432 (TLS required)."
