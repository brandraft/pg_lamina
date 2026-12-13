output "instance_name" {
  value       = google_compute_instance.pg_lamina.name
  description = "Compute Engine instance name."
}

output "internal_ip" {
  value       = google_compute_instance.pg_lamina.network_interface[0].network_ip
  description = "Internal VPC IP address."
}

output "external_ip" {
  value       = try(google_compute_instance.pg_lamina.network_interface[0].access_config[0].nat_ip, null)
  description = "External IP address (if assign_public_ip is true)."
}

output "connection_command" {
  value       = "PGSSLMODE=require psql \"postgresql://postgres@${coalesce(try(google_compute_instance.pg_lamina.network_interface[0].access_config[0].nat_ip, null), google_compute_instance.pg_lamina.network_interface[0].network_ip)}:5432/${var.db_name}\""
  description = "Example psql TLS connection command."
}

output "backup_bucket" {
  value       = try(google_storage_bucket.backups[0].name, null)
  description = "Private GCS backup bucket name."
}
