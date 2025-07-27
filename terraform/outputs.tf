output "instance_public_ip" {
  description = "Public IP address of the instance"
  value       = oci_core_instance.freshrss_instance.public_ip
}

output "instance_id" {
  description = "OCID of the created instance"
  value       = oci_core_instance.freshrss_instance.id
}

output "volume_attachment_iqn" {
  description = "IQN for the attached block volume"
  value       = oci_core_volume_attachment.freshrss_data_attachment.iqn
}

output "volume_attachment_ipv4" {
  description = "IPv4 address for the attached block volume"
  value       = oci_core_volume_attachment.freshrss_data_attachment.ipv4
}

output "compartment_id" {
  description = "Compartment OCID for scripts"
  value       = var.compartment_id
}