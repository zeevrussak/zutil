# zutil

Useful code snippets and small tools — mostly Windows / PowerShell automation
for the annoying corners of modern computing.

| Tool | What it does |
|------|--------------|
| [adobe-reader-arm64](adobe-reader-arm64/) | Install Adobe Reader on Windows ARM64 (the architecture Adobe actually serves there) and strip its background bloat |

## Conventions

- Scripts are plain PowerShell — no modules, no dependencies beyond Windows built-ins.
- Anything that changes the system logs what it did, and every change is reversible
  (revert notes live in each tool's README).
