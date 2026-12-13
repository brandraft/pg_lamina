terraform {
  required_version = ">= 1.6.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "azurerm" {
  features {}
}

resource "random_id" "suffix" {
  byte_length = 4
}

resource "azurerm_resource_group" "this" {
  name     = var.resource_group_name
  location = var.location
}

resource "azurerm_virtual_network" "this" {
  name                = "${var.name_prefix}-vnet"
  address_space       = ["10.42.0.0/16"]
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
}

resource "azurerm_subnet" "this" {
  name                 = "${var.name_prefix}-subnet"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.42.1.0/24"]
}

resource "azurerm_network_security_group" "this" {
  name                = "${var.name_prefix}-nsg"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name

  security_rule {
    name                       = "AllowPostgresTLS"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "5432"
    source_address_prefix      = var.allowed_postgres_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_public_ip" "this" {
  count               = var.assign_public_ip ? 1 : 0
  name                = "${var.name_prefix}-pip"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_network_interface" "this" {
  name                = "${var.name_prefix}-nic"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name

  ip_configuration {
    name                          = "primary"
    subnet_id                     = azurerm_subnet.this.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = try(azurerm_public_ip.this[0].id, null)
  }
}

resource "azurerm_network_interface_security_group_association" "this" {
  network_interface_id      = azurerm_network_interface.this.id
  network_security_group_id = azurerm_network_security_group.this.id
}

resource "azurerm_managed_disk" "data" {
  name                 = "${var.name_prefix}-data"
  location             = azurerm_resource_group.this.location
  resource_group_name  = azurerm_resource_group.this.name
  storage_account_type = var.data_disk_sku
  create_option        = "Empty"
  disk_size_gb         = var.data_disk_size_gb
}

resource "azurerm_linux_virtual_machine" "pg_lamina" {
  name                = "${var.name_prefix}-vm"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  size                = var.vm_size
  admin_username      = var.admin_username
  network_interface_ids = [
    azurerm_network_interface.this.id,
  ]

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.ssh_public_key
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
    disk_size_gb         = 30
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  custom_data = base64encode(<<-EOT
    #!/usr/bin/env bash
    set -euo pipefail
    exec > >(tee /var/log/pg-lamina-bootstrap.log) 2>&1

    # Wait briefly for Azure LUN 0 managed data disk attachment
    DATA_DEV=""
    for _ in $(seq 1 30); do
      if [[ -b /dev/disk/azure/scsi1/lun0 ]]; then
        DATA_DEV="/dev/disk/azure/scsi1/lun0"
        break
      fi
      sleep 2
    done

    export PG_MAJOR="${var.pg_major}"
    export LAMINA_VERSION="${var.lamina_version}"
    export DB_NAME="${var.db_name}"
    export DB_USER="postgres"
    export DB_PASSWORD='${replace(var.db_password, "'", "'\\''")}'
    export DATA_DEVICE="$DATA_DEV"
    export ALLOWED_CIDR="${var.allowed_postgres_cidr}"

    cat <<'BOOTSTRAP' > /tmp/install-pg-lamina.sh
    ${file("${path.module}/../cloud-init/install-pg-lamina.sh")}
    BOOTSTRAP
    bash /tmp/install-pg-lamina.sh
    rm -f /tmp/install-pg-lamina.sh
  EOT
  )
}

resource "azurerm_virtual_machine_data_disk_attachment" "data" {
  managed_disk_id    = azurerm_managed_disk.data.id
  virtual_machine_id = azurerm_linux_virtual_machine.pg_lamina.id
  lun                = 0
  caching            = "ReadOnly"
}

resource "azurerm_storage_account" "backups" {
  count                           = var.create_backup_storage ? 1 : 0
  name                            = "pglamina${random_id.suffix.hex}"
  resource_group_name             = azurerm_resource_group.this.name
  location                        = azurerm_resource_group.this.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  allow_nested_items_to_be_public = false
  min_tls_version                 = "TLS1_2"
}

resource "azurerm_storage_container" "backups" {
  count                 = var.create_backup_storage ? 1 : 0
  name                  = "pg-lamina-backups"
  storage_account_id    = azurerm_storage_account.backups[0].id
  container_access_type = "private"
}
