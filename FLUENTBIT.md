# Fluent Bit: conceptos y comparativa con AWS CloudWatch Observability Operator

Este documento describe que es Fluent Bit, como se usa en este proyecto y en que se diferencia (y se parece) al operador de observabilidad de AWS orientado a CloudWatch.

## Que es Fluent Bit

Fluent Bit es un procesador y reenviador de logs ligero, mantenido en el ecosistema Fluentd / CNCF. Su funcion es:

1. **Recolectar** telemetria (archivos, journald, sockets, APIs).
2. **Procesar** (parseo, enriquecimiento con metadata de Kubernetes, filtros, transformaciones).
3. **Enviar** a uno o varios destinos (Splunk, Elasticsearch, Loki, S3, CloudWatch Logs, etc.).

Se despliega tipicamente como **DaemonSet** (un pod por nodo) para leer `/var/log/containers/*.log` y el journal del sistema. El consumo de CPU y memoria es deliberadamente bajo frente a agentes mas pesados.

El pipeline se expresa en secciones:

| Seccion | Rol |
|---------|-----|
| INPUT | Origenes de datos (tail, systemd, forward, ...) |
| FILTER | Enriquecimiento y filtrado (kubernetes, modify, grep, ...) |
| OUTPUT | Destinos (splunk, cloudwatch_logs, es, ...) |
| PARSER | Formatos (cri, docker, json, regex) |

En este repositorio ese pipeline vive en `helm/fluentbit-config.yaml` y el chart oficial `fluent/fluent-bit` lo materializa como ConfigMap montado en el DaemonSet.

## Por que no enviar todos los logs del cluster

Recolectar `/var/log/containers/*.log` sin restriccion implica:

- Volumen elevado hacia Splunk (coste de licencia, almacenamiento e indexacion).
- Ruido operativo de aplicaciones de negocio que ya pueden tener su propio pipeline.
- Mayor superficie de datos sensibles fuera del cluster.

Este proyecto limita la recoleccion a cargas de plataforma (`vault`, `argocd`) y a componentes core en `kube-system`, mas senales de nodo via journald. El filtrado combina:

1. **Path** en el input `tail`, usando la convencion de nombre CRI `<pod>_<namespace>_<container>-<id>.log`, de modo que Fluent Bit ni siquiera abre el resto de ficheros.
2. **Filtro grep** posterior al plugin `kubernetes`, como control adicional sobre `namespace_name`.

## AWS CloudWatch Observability Operator y Fluent Bit

AWS ofrece el **Amazon CloudWatch Observability Operator** (antes parte del ecosistema CloudWatch Agent / Container Insights / Fluent Bit embebido) para instrumentar clusters EKS y enviar metricas, logs y trazas hacia **Amazon CloudWatch**.

Puntos clave:

| Aspecto | Este proyecto (Fluent Bit → Splunk) | CloudWatch Observability Operator |
|---------|-------------------------------------|-----------------------------------|
| Motor de logs | Fluent Bit (chart upstream) | Fluent Bit (distribucion / configuracion gestionada por AWS) |
| Destino principal | Splunk HEC | CloudWatch Logs (y ecosistema AWS) |
| Orquestacion | Terraform + Helm chart `fluent/fluent-bit` | Operador Kubernetes de AWS + CRDs / add-ons EKS |
| Configuracion | YAML de values + pipeline explicito | Manifiestos / valores del operador; opinionated hacia AWS |
| Alcance tipico | Selectivo (plataforma + core) | Amplio (Container Insights, application logs, etc.) |
| Vendor lock-in del destino | Bajo respecto a AWS (Splunk on-prem o cloud) | Alto hacia CloudWatch |

En la practica, el operador de AWS **no reemplaza** a Fluent Bit como tecnologia: lo **empaqueta y configura** para el caso de uso CloudWatch. Imagenes como [AWS for Fluent Bit](https://github.com/aws/aws-for-fluent-bit) son variantes optimizadas o preconfiguradas del mismo motor, con plugins y defaults orientados a servicios AWS (CloudWatch Logs, Kinesis, etc.).

Por tanto:

- Si el destino corporativo de logs es **Splunk**, desplegar Fluent Bit “directo” (como aqui) evita pasar por CloudWatch como intermediario y mantiene el control del pipeline.
- Si el destino es **CloudWatch** y se desea la experiencia integrada de EKS (add-on, CRDs, Container Insights), el operador de AWS es la via soportada por el proveedor.
- Ambos enfoques pueden coexistir en el mismo cluster (por ejemplo, Fluent Bit → Splunk para plataforma y el agente AWS para metricas de infraestructura), siempre que se evite duplicar la misma fuente de logs sin necesidad.

## Relacion con el proyecto Fluentbit-Splunk

El directorio hermano `Fluentbit-Splunk` demuestra el mismo destino (Splunk HEC) usando solo Helm y un unico `values.yaml`, con recoleccion amplia de contenedores.

`Fluentbit-Splunk-TF` evoluciona ese modelo:

- Terraform envuelve Helm (`helm_release`), versiona el chart y gestiona Secret/namespace.
- El pipeline se separa en `helm/fluentbit-config.yaml`.
- El alcance de contenedores se reduce a vault, Argo CD y `kube-system`.

La semantica de salida hacia Splunk (indices, sourcetypes, campos `cluster_name` / `log_source`) se mantiene alineada para facilitar la migracion o la comparacion entre ambos enfoques.

## Criterios de eleccion resumidos

Use **este proyecto** cuando:

- El SIEM o plataforma de logs es Splunk.
- Se requiere IaC con Terraform como unica puerta de despliegue.
- Solo interesan logs de plataforma (Vault, Argo CD) y del plano de datos core del cluster.

Considere el **CloudWatch Observability Operator** cuando:

- El destino normativo es CloudWatch (o servicios AWS derivados).
- Se necesita la integracion oficial EKS (add-on, soporte AWS, Container Insights).
- El equipo prefiere la configuracion opinionada de AWS frente a un pipeline Fluent Bit propio.

## Referencias

- [Fluent Bit documentation](https://docs.fluentbit.io/)
- [AWS for Fluent Bit](https://github.com/aws/aws-for-fluent-bit)
- [Amazon CloudWatch Observability add-on / operator (EKS)](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Container-Insights-setup-EKS-addon.html)
- [Fluent Bit Splunk output plugin](https://docs.fluentbit.io/manual/pipeline/outputs/splunk)
