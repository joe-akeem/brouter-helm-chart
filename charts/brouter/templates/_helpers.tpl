{{- define "brouter.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "brouter.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "brouter.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "brouter.labels" -}}
helm.sh/chart: {{ include "brouter.chart" . }}
{{ include "brouter.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "brouter.selectorLabels" -}}
app.kubernetes.io/name: {{ include "brouter.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "brouter.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "brouter.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/* Image reference: a digest takes precedence over the tag. */}}
{{- define "brouter.image" -}}
{{- if .Values.image.digest -}}
{{ .Values.image.repository }}@{{ .Values.image.digest }}
{{- else -}}
{{ .Values.image.repository }}:{{ .Values.image.tag | default .Chart.AppVersion }}
{{- end -}}
{{- end }}

{{- define "brouter.segmentsImage" -}}
{{- with .Values.segments.image -}}
{{- if .digest -}}
{{ .repository }}@{{ .digest }}
{{- else -}}
{{ .repository }}:{{ required "segments.image.tag or segments.image.digest is required" .tag }}
{{- end -}}
{{- end -}}
{{- end }}

{{/* "true" if the segments live on a persistent volume. */}}
{{- define "brouter.segmentsPersistent" -}}
{{- with .Values.segments.volume -}}
{{- if or .existingClaim .nfs.server .create.enabled -}}true{{- end -}}
{{- end -}}
{{- end }}

{{/* Volume source of the segments (without the name). */}}
{{- define "brouter.segmentsVolumeSource" -}}
{{- with .Values.segments.volume -}}
{{- $sources := 0 -}}
{{- if .existingClaim }}{{ $sources = add1 $sources }}{{ end -}}
{{- if .nfs.server }}{{ $sources = add1 $sources }}{{ end -}}
{{- if .create.enabled }}{{ $sources = add1 $sources }}{{ end -}}
{{- if gt $sources 1 -}}
{{- fail "segments.volume: configure only one of existingClaim, nfs.server and create.enabled" -}}
{{- end -}}
{{- if .existingClaim -}}
persistentVolumeClaim:
  claimName: {{ .existingClaim }}
{{- else if .nfs.server -}}
nfs:
  server: {{ .nfs.server }}
  path: {{ required "segments.volume.nfs.path is required when segments.volume.nfs.server is set" .nfs.path }}
{{- else if .create.enabled -}}
persistentVolumeClaim:
  claimName: {{ include "brouter.fullname" $ }}-segments
{{- else -}}
emptyDir:
  sizeLimit: {{ .emptyDirSizeLimit }}
{{- end -}}
{{- end -}}
{{- end }}

{{/* Profile files mounted into /profiles2: a list of file names. */}}
{{- define "brouter.profileFiles" -}}
{{- $files := list -}}
{{- if .Values.profiles.existingConfigMap -}}
{{- $files = .Values.profiles.existingConfigMapKeys -}}
{{- if not $files -}}
{{- fail "profiles.existingConfigMapKeys must list the files to mount from profiles.existingConfigMap" -}}
{{- end -}}
{{- else -}}
{{- $files = keys .Values.profiles.extra | sortAlpha -}}
{{- end -}}
{{- range $files -}}
{{- if not (regexMatch "^([A-Za-z0-9][A-Za-z0-9._-]*\\.brf|lookups\\.dat)$" .) -}}
{{- fail (printf "profile file name %q: use <name>.brf or lookups.dat" .) -}}
{{- end -}}
{{- end -}}
{{- toJson $files -}}
{{- end }}

{{- define "brouter.profilesConfigMapName" -}}
{{- .Values.profiles.existingConfigMap | default (printf "%s-profiles" (include "brouter.fullname" .)) -}}
{{- end }}

{{/* Path of the probe route request. */}}
{{- define "brouter.probePath" -}}
/brouter?lonlats={{ .Values.probeRoute.lonlats | replace "|" "%7C" }}&profile={{ .Values.probeRoute.profile }}&format=geojson
{{- end }}

{{/* Container running the segment download script (used by the init container and the CronJob). */}}
{{- define "brouter.segmentsContainer" -}}
{{- $ := .root -}}
- name: {{ .name }}
  image: {{ include "brouter.segmentsImage" $ | quote }}
  imagePullPolicy: {{ $.Values.segments.image.pullPolicy }}
  command: ["sh", "/scripts/sync-segments.sh", {{ .mode | quote }}]
  env:
    - name: SEGMENTS_DIR
      value: /segments4
    - name: SEGMENTS_BASE_URL
      value: {{ $.Values.segments.baseUrl | trimSuffix "/" | quote }}
    - name: SEGMENTS_TILES
      value: {{ join " " (required "segments.tiles must not be empty" $.Values.segments.tiles) | quote }}
    - name: SEGMENTS_MIN_BYTES
      value: {{ $.Values.segments.minBytes | int64 | quote }}
    - name: HOME
      value: /tmp
  {{- with $.Values.securityContext }}
  securityContext:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- with .resources }}
  resources:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  volumeMounts:
    - name: segments
      mountPath: /segments4
    - name: scripts
      mountPath: /scripts
      readOnly: true
    - name: tmp
      mountPath: /tmp
{{- end }}
