variable "resource_group_name" {
  type        = string
  default     = "pg-lamina-rg"
  description = "Azure Resource Group name."
}

variable "location" {
  type        = string
  default     = "eastus"
  description = "Azure region."
}

variable "name_prefix" {
  type        = string
  default     = "pg-lamina"
  description = "Prefix for Azure resources."
}

variable "vm_size" {
  type        = string
  default     = "Standard_D8as_v5"
  description = "Azure VM size (e.g. Standard_D8as_v5, Standard_D16as_v5, Standard_F16s_v2)."
}

variable "data_disk_sku" {
  type        = string
  default     = "Premium_LRS"
  description = "Managed disk SKU for PostgreSQL/Lamina data."
}

variable "data_disk_size_gb" {
  type        = number
  default     = 256
  description = "Managed data disk size in GiB."
}

variable "admin_username" {
  type        = string
  default     = "azureuser"
  description = "Linux VM admin username."
}

variable "ssh_public_key" {
  type        = string
  description = "SSH public key for emergency VM access."
}

variable "assign_public_ip" {
  type        = bool
  default     = true
  description = "Attach a Standard static public IP to the VM."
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

variable "create_backup_storage" {
  type        = bool
  default     = true
  description = "Create a private Azure Blob Storage account and container for backups."
}
