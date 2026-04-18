{{/*
Expand the name of the chart.
*/}}
{{- define "neo4j-migrator.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "neo4j-migrator.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name (include "neo4j-migrator.name" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "neo4j-migrator.labels" -}}
app.kubernetes.io/name: {{ include "neo4j-migrator.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/component: migrator
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | quote }}
{{- end -}}

{{- define "neo4j-migrator.configMapName" -}}
{{- if .Values.migrations.existingConfigMap -}}
{{- .Values.migrations.existingConfigMap -}}
{{- else if .Values.migrations.configMap.name -}}
{{- .Values.migrations.configMap.name -}}
{{- else -}}
{{- printf "%s-migrations" (include "neo4j-migrator.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "neo4j-migrator.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- include "neo4j-migrator.fullname" . -}}
{{- else -}}
{{- default "default" .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}
