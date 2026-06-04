{{/*
Full ESO ServiceAccount annotation for IRSA
*/}}
{{- define "eso-operator.irsaAnnotation" -}}
{{- $arn := .Values.eso.irsaRoleArn -}}
{{- if $arn }}
eks.amazonaws.com/role-arn: {{ $arn | quote }}
{{- end }}
{{- end -}}

{{/*
ESO namespace
*/}}
{{- define "eso-operator.namespace" -}}
{{ .Values.eso.namespace | default "external-secrets" }}
{{- end -}}
