terraform {
  required_version = ">= 1.6.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

resource "random_id" "suffix" {
  byte_length = 4
}

resource "google_compute_disk" "data" {
  name = "${var.instance_name}-data"
  type = var.data_disk_type
  zone = var.zone
  size = var.data_disk_size_gb

  lifecycle {
    prevent_destroy = false
  }
}

resource "google_compute_firewall" "postgres" {
  name    = "${var.instance_name}-allow-pg"
  network = var.network

  allow {
    protocol = "tcp"
    ports    = ["5432"]
  }

  source_ranges = [var.allowed_postgres_cidr]
  target_tags   = ["pg-lamina"]
}

resource "google_storage_bucket" "backups" {
  count                       = var.create_backup_bucket ? 1 : 0
  name                        = "${var.instance_name}-backups-${random_id.suffix.hex}"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }
}

resource "google_compute_instance" "pg_lamina" {
  name         = var.instance_name
  machine_type = var.machine_type
  zone         = var.zone
  tags         = ["pg-lamina"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
      size  = 30
      type  = "pd-balanced"
    }
  }

  attached_disk {
    source      = google_compute_disk.data.id
    device_name = "pg-lamina-data"
  }

  network_interface {
    network = var.network
    dynamic "access_config" {
      for_each = var.assign_public_ip ? [1] : []
      content {}
    }
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    startup-script = <<-EOT
      #!/usr/bin/env bash
      set -euo pipefail
      exec > >(tee /var/log/pg-lamina-bootstrap.log) 2>&1

      export PG_MAJOR="${var.pg_major}"
      export LAMINA_VERSION="${var.lamina_version}"
      export DB_NAME="${var.db_name}"
      export DB_USER="postgres"
      export DB_PASSWORD='${replace(var.db_password, "'", "'\\''")}'
      export DATA_DEVICE="/dev/disk/by-id/google-pg-lamina-data"
      export ALLOWED_CIDR="${var.allowed_postgres_cidr}"

      cat <<'BOOTSTRAP' > /tmp/install-pg-lamina.sh
      ${file("${path.module}/../cloud-init/install-pg-lamina.sh")}
      BOOTSTRAP
      bash /tmp/install-pg-lamina.sh
      rm -f /tmp/install-pg-lamina.sh
    EOT
  }
}
