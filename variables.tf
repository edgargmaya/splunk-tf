# -----------------------------------------------------------------------------
# Conexion al cluster Kubernetes
# -----------------------------------------------------------------------------

variable "kubeconfig_path" {
  description = "Ruta al kubeconfig. Vacio usa KUBECONFIG o ~/.kube/config"
  type        = string
  default     = ""
}

variable "kubernetes_config_context" {
  description = "Contexto de Kubernetes. Vacio usa el contexto actual"
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# Release Helm
# -----------------------------------------------------------------------------

variable "release_name" {
  description = "Nombre del release Helm de Fluent Bit"
  type        = string
  default     = "fluent-bit"
}

variable "namespace" {
  description = "Namespace donde se instalara Fluent Bit"
  type        = string
  default     = "logging"
}

variable "chart_version" {
  description = "Version del Helm chart oficial fluent/fluent-bit (Artifact Hub)"
  type        = string
  default     = "0.57.9"
}

variable "create_namespace" {
  description = "Crear el namespace si no existe"
  type        = bool
  default     = true
}

# -----------------------------------------------------------------------------
# Identificacion y destino Splunk
# -----------------------------------------------------------------------------

variable "cluster_name" {
  description = "Nombre logico del cluster; se anade a cada evento en Splunk"
  type        = string
}

variable "splunk_host" {
  description = "FQDN o IP de Splunk alcanzable desde los nodos del cluster"
  type        = string
}

variable "splunk_port" {
  description = "Puerto HEC de Splunk"
  type        = number
  default     = 8088
}

variable "splunk_tls" {
  description = "Habilitar TLS hacia Splunk HEC (On|Off)"
  type        = string
  default     = "On"

  validation {
    condition     = contains(["On", "Off"], var.splunk_tls)
    error_message = "splunk_tls debe ser On u Off."
  }
}

variable "splunk_tls_verify" {
  description = "Verificar certificado TLS de Splunk (On|Off). Off para certificados autofirmados"
  type        = string
  default     = "Off"

  validation {
    condition     = contains(["On", "Off"], var.splunk_tls_verify)
    error_message = "splunk_tls_verify debe ser On u Off."
  }
}

variable "splunk_event_index" {
  description = "Indice Splunk para logs de contenedores"
  type        = string
  default     = "eks_logs"
}

variable "splunk_host_event_index" {
  description = "Indice Splunk para logs de nodo (kubelet/systemd)"
  type        = string
  default     = "eks_logs"
}

# -----------------------------------------------------------------------------
# Secret HEC
# -----------------------------------------------------------------------------

variable "create_hec_secret" {
  description = "Si true, Terraform crea el Secret splunk-hec con el token. Si false, el Secret debe existir de antemano"
  type        = bool
  default     = true
}

variable "splunk_hec_token" {
  description = "Token HEC de Splunk. Obligatorio cuando create_hec_secret = true"
  type        = string
  default     = ""
  sensitive   = true
}

variable "hec_secret_name" {
  description = "Nombre del Secret de Kubernetes que contiene la clave hec-token"
  type        = string
  default     = "splunk-hec"
}
