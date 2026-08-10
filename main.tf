# -----------------------------------------------------------------------------
# Providers
# -----------------------------------------------------------------------------

provider "helm" {
  kubernetes {
    config_path    = var.kubeconfig_path != "" ? var.kubeconfig_path : null
    config_context = var.kubernetes_config_context != "" ? var.kubernetes_config_context : null
  }
}

provider "kubernetes" {
  config_path    = var.kubeconfig_path != "" ? var.kubeconfig_path : null
  config_context = var.kubernetes_config_context != "" ? var.kubernetes_config_context : null
}

# -----------------------------------------------------------------------------
# Namespace y Secret HEC
# -----------------------------------------------------------------------------

resource "kubernetes_namespace" "logging" {
  count = var.create_namespace ? 1 : 0

  metadata {
    name = var.namespace
    labels = {
      "app.kubernetes.io/name"       = "fluent-bit"
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }
}

resource "kubernetes_secret" "splunk_hec" {
  count = var.create_hec_secret ? 1 : 0

  metadata {
    name      = var.hec_secret_name
    namespace = var.namespace
    labels = {
      "app.kubernetes.io/name"      = "fluent-bit"
      "app.kubernetes.io/component" = "splunk-hec"
    }
  }

  type = "Opaque"

  data = {
    "hec-token" = var.splunk_hec_token
  }

  depends_on = [kubernetes_namespace.logging]

  lifecycle {
    precondition {
      condition     = var.splunk_hec_token != ""
      error_message = "splunk_hec_token es obligatorio cuando create_hec_secret = true."
    }
  }
}

# -----------------------------------------------------------------------------
# Fluent Bit via Helm (Terraform como wrapper)
# -----------------------------------------------------------------------------

locals {
  helm_values = [
    file("${path.module}/helm/values.yaml"),
    file("${path.module}/helm/fluentbit-config.yaml"),
    yamlencode({
      clusterName = var.cluster_name
      splunk = {
        host           = var.splunk_host
        port           = var.splunk_port
        tls            = var.splunk_tls
        tlsVerify      = var.splunk_tls_verify
        eventIndex     = var.splunk_event_index
        hostEventIndex = var.splunk_host_event_index
      }
      env = [
        {
          name = "SPLUNK_HEC_TOKEN"
          valueFrom = {
            secretKeyRef = {
              name = var.hec_secret_name
              key  = "hec-token"
            }
          }
        }
      ]
    })
  ]
}

resource "helm_release" "fluent_bit" {
  name       = var.release_name
  namespace  = var.namespace
  repository = "https://fluent.github.io/helm-charts"
  chart      = "fluent-bit"
  version    = var.chart_version

  create_namespace = false
  wait             = true
  timeout          = 300
  atomic           = true
  cleanup_on_fail  = true

  values = local.helm_values

  depends_on = [
    kubernetes_namespace.logging,
    kubernetes_secret.splunk_hec,
  ]
}
