# Architecture Index

## Implementation Guide

This index is not the full contract. Do not implement from this file alone; follow the artifact paths below.

### Global artifacts
- `unit_graph.yaml`
  - who reads: all implementation workers
  - use for: unit boundaries, entry points, signatures, dependencies
  - consume: find the assigned unit and read its `source_anchors`, `depends_on`, and `shared_refs`
- `wire_contracts.yaml`
  - who reads: workers touching assets or external interfaces
  - use for: frozen file/API contracts and semantic differences
  - consume: filter rows where `unit` equals the assigned unit or `global`
- `shared_modules.yaml`
  - who reads: all implementation workers
  - use for: shared module migration guidance
  - consume: filter `used_by_units` for the assigned unit; currently no shared-module rows exist
- `cross_unit_state.yaml`
  - who reads: all implementation workers
  - use for: implicit state flows
  - consume: filter `writer.unit` or `reader.unit`; currently no flows exist
- `project-structure.md`, `tech-stack.md`
  - who reads: planning and implementation workers
  - use for: source layout and existing runtime/dependency facts

### Unit: app-shell
- external trigger: application launch
- must read:
  - `units/app-shell/behavior.yaml`
  - `units/app-shell/bindings.yaml`
  - `units/app-shell/unit_decomposition.yaml`
- relevant global rows:
  - `wire_contracts.yaml` has no app-shell row
  - `shared_modules.yaml` no row for app-shell
  - `cross_unit_state.yaml` no app-shell flow
- before DONE report: list artifacts read, `must_preserve` items verified, unresolved behavior, and build/test evidence

### Unit: splash-screen
- external trigger: initial `MaterialApp.home` page
- must read:
  - `units/splash-screen/behavior.yaml`
  - `units/splash-screen/bindings.yaml`
  - `units/splash-screen/unit_decomposition.yaml`
- relevant global rows:
  - `wire_contracts.yaml`: filter `unit: splash-screen`
  - `shared_modules.yaml`: no row for splash-screen
  - `cross_unit_state.yaml`: no splash-screen flow
- before DONE report: list artifacts read, every splash `must_preserve` item, asset fallback verification, and build/test evidence
