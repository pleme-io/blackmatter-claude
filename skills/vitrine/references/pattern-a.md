# vitrine — Pattern A commands (binary and manual)

Moved from SKILL.md (2026-12-22) to keep the body under the cap.

**Pattern A, preferred (binary):** invoke the `vitrine` CLI:

```bash
vitrine isolate <chart-name> \
  --branch <feature-branch> \
  --cluster-terragrunt <path/to/argocd_cluster/>
```

This sets the annotation, runs `terragrunt apply`, and prints the
ArgoCD reconciliation watch command. Equivalent post-merge cleanup:

```bash
vitrine release <chart-name> \
  --cluster-terragrunt <path/to/argocd_cluster/>
```

Check that `vitrine` is installed (`vitrine --version`); if not,
suggest `programs.vitrine.enable = true;` in home-manager (the flake
auto-emits the module trio) or fall back to the manual path below.

**Pattern A, manual fallback (when `vitrine` isn't installed):**

Apply uses a temporary annotation on the cluster's `argocd_cluster`
terragrunt that overrides the default `master` git ref:

```hcl
metadata = {
  labels = {
    <chart-name> = "master"
  }
  annotations = {
    <chart-name> = "<feature-branch>"
  }
}
```

Then `terragrunt apply` on the argocd_cluster directory. ArgoCD's
ApplicationSet picks up the annotation, generates an Application pulling
from the feature branch. Watch reconciliation:

```bash
k-<target> get application -n argocd <app-name> \
  -o jsonpath='{.status.sync.status}:{.status.health.status}'
```

Expect `Synced:Healthy` within 1–2 min.
