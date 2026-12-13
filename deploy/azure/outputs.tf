output "vm_name" {
  value       = azurerm_linux_virtual_machine.pg_lamina.name
  description = "Azure Linux VM name."
}

output "private_ip" {
  value       = azurerm_network_interface.this.private_ip_address
  description = "Private VNet IP address."
}

output "public_ip" {
  value       = try(azurerm_public_ip.this[0].ip_address, null)
  description = "Public IP address (if assign_public_ip is true)."
}

output "connection_command" {
  value       = "PGSSLMODE=require psql \"postgresql://postgres@${coalesce(try(azurerm_public_ip.this[0].ip_address, null), azurerm_network_interface.this.private_ip_address)}:5432/${var.db_name}\""
  description = "Example psql TLS connection command."
}

output "backup_storage_account" {
  value       = try(azurerm_storage_account.backups[0].name, null)
  description = "Private Azure Blob Storage account for backups."
}
