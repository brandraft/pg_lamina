variable "project_id" {
  type        = string
  description = "GCP Project ID."
}

variable "region" {
  type        = string
  default     = "us-central1"
  description = "GCP region."
}

variable "zone" {
  type        = string
  default     = "us-central1-a"
  description = "GCP compute zone."
}

variable "instance_name" {
  type        = string
  default     = "pg-lamina"
  description = "Name prefix for the Compute Engine instance, disk, and firewall rule."
}

variable "machine_type" {
  type        = string
  default     = "c3d-standard-8"
  description = "Compute Engine machine type (e.g. c3d-standard-8, c3d-standard-16, n2d-standard-8)."
}

variable "data_disk_type" {
  type        = string
  default     = "pd-ssd"
  description = "Persistent disk type for PostgreSQL/Lamina data (pd-ssd, pd-balanced, hyperdisk-balanced)."
}

variable "data_disk_size_gb" {
  type        = number
  default     = 200
  description = "Data disk size in GiB."
}

variable "network" {
  type        = string
  default     = "default"
  description = "VPC network name."
}

variable "assign_public_ip" {
  type        = bool
  default     = true
  description = "Assign an ephemeral external IP to the instance."
}

variable "allowed_postgres_cidr" {
  type        = string
  description = "CIDR block allowed to connect to PostgreSQL port 5432 (TLS required)."
}

variable "pg_major" {
  type        = string
  default     = "17"
  description = "PostgreSQL major version (17, 18, or 19)."
}

variable "lamina_version" {
  type        = string
  default     = "v0.4.0"
  description = "pg_lamina GitHub release tag."
}

variable "db_name" {
  type        = string
  default     = "analytics"
  description = "Initial database where pg_lamina is enabled."
}

variable "db_password" {
  type        = string
  sensitive   = true
  description = "PostgreSQL superuser password (minimum 12 characters)."
}

variable "create_backup_bucket" {
  type        = bool
  default     = true
  description = "Create a private GCS bucket for WAL and base backups."
}
