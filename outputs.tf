output "namespace" {
  description = "Namespace donde esta desplegado Fluent Bit"
  value       = var.namespace
}

output "release_name" {
  description = "Nombre del release Helm"
  value       = helm_release.fluent_bit.name
}

output "chart_version" {
  description = "Version del chart fluent-bit instalada"
  value       = helm_release.fluent_bit.version
}

output "cluster_name" {
  description = "Nombre logico del cluster enviado a Splunk"
  value       = var.cluster_name
}

output "splunk_endpoint" {
  description = "Endpoint HEC configurado"
  value       = "${var.splunk_host}:${var.splunk_port}"
}

output "hec_secret_name" {
  description = "Nombre del Secret con el token HEC"
  value       = var.hec_secret_name
}
