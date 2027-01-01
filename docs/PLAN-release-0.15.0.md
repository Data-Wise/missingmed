# Plan: release 0.15.0

Spec: [SPEC-release-0.15.0-2027-01-01.md](specs/SPEC-release-0.15.0-2027-01-01.md).

- [x] Spec questioned and reviewed by Codex and Gemini
- [ ] A merged into `dev` (`feature/mbco-robust-se-warning`)
- [ ] B merged into `dev` (`feature/int-med-interval`)
- [ ] C merged into `dev` (`feature/factor-mediator`)
- [ ] `release/0.15.0`: version, NEWS, README, `.STATUS`, `CLAUDE.md`, roadmap
- [ ] Release checks: `make ci`; the suite with medfit 0.19.0, 0.29.0 and 0.31.0; review of the exact commit
- [ ] Merged into `main`, checks passed there, tag `v0.15.0`, GitHub release with the source archive
- [ ] `main` merged back into `dev`, version 0.15.0.9000
