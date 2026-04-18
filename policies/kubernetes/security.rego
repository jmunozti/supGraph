# Baseline Pod Security guardrails evaluated by conftest in CI.
# Maps to SOC2 CC6.1 (logical access) + CC7.1 (vulnerability management).

package main

# ── helpers ────────────────────────────────────────────────
is_pod_spec := input.spec if input.kind in {"Pod"}
is_pod_spec := input.spec.template.spec if input.kind in {"Job", "Deployment", "StatefulSet", "DaemonSet"}

containers := is_pod_spec.containers

# ── deny rules ─────────────────────────────────────────────

deny contains msg if {
  some c in containers
  not c.securityContext.runAsNonRoot
  msg := sprintf("%s/%s: container %q must set securityContext.runAsNonRoot=true",
    [input.kind, input.metadata.name, c.name])
}

deny contains msg if {
  some c in containers
  not c.securityContext.readOnlyRootFilesystem
  msg := sprintf("%s/%s: container %q must set readOnlyRootFilesystem=true",
    [input.kind, input.metadata.name, c.name])
}

deny contains msg if {
  some c in containers
  c.securityContext.allowPrivilegeEscalation != false
  msg := sprintf("%s/%s: container %q must set allowPrivilegeEscalation=false",
    [input.kind, input.metadata.name, c.name])
}

deny contains msg if {
  some c in containers
  c.securityContext.privileged == true
  msg := sprintf("%s/%s: container %q must not be privileged",
    [input.kind, input.metadata.name, c.name])
}

deny contains msg if {
  some c in containers
  not c.securityContext.capabilities.drop
  msg := sprintf("%s/%s: container %q must drop all capabilities",
    [input.kind, input.metadata.name, c.name])
}

deny contains msg if {
  some c in containers
  not c.resources.limits.cpu
  msg := sprintf("%s/%s: container %q must set resources.limits.cpu",
    [input.kind, input.metadata.name, c.name])
}

deny contains msg if {
  some c in containers
  not c.resources.limits.memory
  msg := sprintf("%s/%s: container %q must set resources.limits.memory",
    [input.kind, input.metadata.name, c.name])
}

deny contains msg if {
  some c in containers
  endswith(c.image, ":latest")
  msg := sprintf("%s/%s: container %q must not use ':latest' image tag",
    [input.kind, input.metadata.name, c.name])
}
