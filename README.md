# Fluent Bit hacia Splunk (Terraform + Helm)

Proyecto de infraestructura como codigo que despliega **Fluent Bit** en un cluster Kubernetes (orientado a **Amazon EKS**) y envia logs seleccionados a **Splunk** mediante **HTTP Event Collector (HEC)**.

Terraform actua como orquestador del chart oficial `fluent/fluent-bit`: gestiona el namespace, el Secret del token HEC y el recurso `helm_release`. La configuracion del pipeline de Fluent Bit vive en un archivo YAML independiente bajo `helm/`, separado de los valores operativos del chart.

El alcance se limita a:

| Fuente | Alcance |
|--------|---------|
| Contenedores | Namespaces `vault`, `argocd` y `kube-system` |
| Nodo | `kubelet.service`, `containerd.service` y `node-problem-detector.service` (journald) |

El detalle conceptual de Fluent Bit y su relacion con el AWS CloudWatch Observability Operator se documenta en [FLUENTBIT.md](FLUENTBIT.md).

## Arquitectura

```
                            Terraform (wrapper)
                                  |
                  +---------------+---------------+
                  |               |               |
            Namespace         Secret HEC     helm_release
                                                  |
                                                  v
                                        Chart fluent/fluent-bit
                                              (DaemonSet)
                                                  |
                      +----------------------------+----------------------------+
                      |                            |                            |
            Path: *_vault_*.log          Path: *_argocd_*.log       Path: *_kube-system_*.log
            + journald (kubelet/containerd)
                                                  |
                                                  v
                                      Splunk HEC (:8088 / TLS)
```

## Estructura del proyecto

```
Fluentbit-Splunk-TF/
├── README.md                     # Esta guia (instalacion y operacion)
├── FLUENTBIT.md                  # Conceptos y comparativa con CloudWatch Operator
├── versions.tf                   # Version de Terraform y providers
├── variables.tf                  # Variables de entrada
├── main.tf                       # Providers, namespace, Secret y helm_release
├── outputs.tf                    # Salidas utiles tras el apply
├── terraform.tfvars.example      # Plantilla de variables
├── .gitignore
├── helm/
│   ├── values.yaml               # Valores operativos del chart (recursos, imagen, RBAC)
│   └── fluentbit-config.yaml     # Pipeline: inputs, filters, outputs, parsers
└── examples/
    └── splunk-hec-secret.example.yaml
```

Criterio de diseno: pocos archivos. Para actualizar la version del chart basta con cambiar `chart_version` en `terraform.tfvars`. Para ajustar el alcance de logs se edita unicamente `helm/fluentbit-config.yaml`.

## Prerrequisitos

- Terraform >= 1.5.0
- Acceso al cluster de Kubernetes
- Instancia Splunk con HEC habilitado, indice valido y token HEC asociado al indice

### Validación de conectividad con Splunk

1. Verificar con CURL:

```bash
curl -k "https://<splunk-host>:8088/services/collector/event" \
  -H "Authorization: Splunk <HEC-TOKEN>" \
  -d '{"event":"prueba hec","sourcetype":"manual:test"}'
```

Respuesta esperada: `{"text":"Success","code":0}`.

Los namespaces `vault`, `argocd` y `kube-system` deben existir (o crearse) en el cluster para que haya logs de contenedor que recolectar. Los inputs de journald operan a nivel de nodo con independencia de esos namespaces.

## Instalacion

### 1. Configurar variables

```bash
cd Fluentbit-Splunk-TF
cp terraform.tfvars.example terraform.tfvars
```

Edite `terraform.tfvars` y complete al menos:

| Variable | Descripcion |
|----------|-------------|
| `cluster_name` | Nombre logico del cluster en los eventos |
| `splunk_host` | FQDN o IP de Splunk |
| `splunk_hec_token` | Token HEC (sensible; no versionar) |
| `splunk_tls` / `splunk_tls_verify` | TLS hacia HEC (`On`/`Off`) |

Opcional: `kubeconfig_path`, `kubernetes_config_context`, `namespace`, `chart_version`.

Si prefiere crear el Secret fuera de Terraform, fije `create_hec_secret = false`, aplique el manifiesto de `secrets/` y asegurese de que el Secret exista en el namespace antes del apply.

### 2. Inicializar y aplicar

```bash
terraform init
terraform plan
terraform apply
```

Terraform creara (segun variables) el namespace, el Secret `splunk-hec` y el release Helm `fluent-bit`.

### 3. Verificar

```bash
kubectl get pods -n logging -l app.kubernetes.io/name=fluent-bit
kubectl get daemonset -n logging
kubectl logs -n logging -l app.kubernetes.io/name=fluent-bit --tail=50
```

Health check del agente:

```bash
kubectl port-forward -n logging daemonset/fluent-bit 2020:2020
curl http://localhost:2020/api/v2/health
```

### 4. Validar en Splunk

```spl
index=main earliest=-15m
| stats count by sourcetype, log_source, namespace_name
```

Los eventos de contenedor deben restringirse a namespaces `vault`, `argocd` y `kube-system`.

## Actualizacion

### Version del chart Helm

```hcl
chart_version = "0.57.9"
```

Luego:

```bash
terraform plan
terraform apply
```

### Destino Splunk o nombre de cluster

Modifique las variables en `terraform.tfvars` y vuelva a aplicar. No es necesario tocar los YAML de `helm/` para un cambio de host, indice o token.

### Alcance de logs (namespaces)

Editar `helm/fluentbit-config.yaml`:

1. Añada un log path en `Path` del input `tail` (convencion `<pod>_<namespace>_<container>-*.log`).
2. Actualice la expresion regular del filtro `grep` para incluir el mismo namespace.

Ejemplo para anadir `cert-manager`:

```ini
Path  ...existing...,/var/log/containers/*_cert-manager_*.log
```

```ini
Regex  $kubernetes['namespace_name'] ^(vault|argocd|kube-system|cert-manager)$
```

Aplique de nuevo con `terraform apply`. El recurso `helm_release` regenera el ConfigMap y reinicia el DaemonSet.

## Desinstalacion

```bash
terraform destroy
```

Esto elimina el release Helm, el Secret gestionado por Terraform (si `create_hec_secret = true`) y el namespace si fue creado por este proyecto.

Si el Secret se creo manualmente:

```bash
kubectl delete secret splunk-hec -n logging
```

## Solucion de problemas

| Sintoma | Causa probable | Accion |
|---------|----------------|--------|
| `401 Unauthorized` | Token HEC invalido o Secret incorrecto | Revisar `splunk_hec_token` / Secret |
| `Connection refused` | Firewall o puerto incorrecto | Probar conectividad desde un pod en el cluster |
| `certificate verify failed` | Certificado autofirmado | Mantener `splunk_tls_verify = "Off"` o instalar la CA |
| Sin eventos de vault/argocd | Namespace distinto al esperado | Ajustar `Path` y `grep` en `fluentbit-config.yaml` |
| Pods `CrashLoopBackOff` | Valores invalidos del chart | `terraform plan` y revisar sintaxis YAML |
| Solo algunos nodos sin agente | Taints | El chart usa `tolerations: [{operator: Exists}]` |

Renderizado local del chart (diagnostico, sin Terraform):

```bash
helm repo add fluent https://fluent.github.io/helm-charts
helm template fluent-bit fluent/fluent-bit \
  -n logging \
  -f helm/values.yaml \
  -f helm/fluentbit-config.yaml
```

## Referencias

- [Fluent Bit Helm Charts](https://github.com/fluent/helm-charts)
- [Fluent Bit Splunk output](https://docs.fluentbit.io/manual/pipeline/outputs/splunk)
- [Splunk HTTP Event Collector](https://docs.splunk.com/Documentation/Splunk/latest/Data/UsetheHTTPEventCollector)
- [Terraform Helm provider](https://registry.terraform.io/providers/hashicorp/helm/latest/docs)
- [FLUENTBIT.md](FLUENTBIT.md) — conceptos y comparativa con AWS CloudWatch Observability Operator
