# Harvester Datasets Reference

Consolidated from `packages/harvester/docs/datasets/*.md`.


---

## AQR_Data_Library

# AQR Data Library

## 1. Dataset Role

External dataset/reference source. Use only registered structured datasets for
formal analysis.

## 2. Source And Access

AQR public data library and documentation.

## 3. Frequency Policy

Dataset-specific. Record native frequency, release timing, transformation, and
license constraints.

## 4. Allowed Uses

- factor context
- external comparison
- literature support when cited properly

## 5. Forbidden Uses

- unregistered proxy core input
- PDF/table extraction without manifest

## 6. Manifest Requirements

- data manifest
- source documentation
- allowed-use tags

## 7. Related Code

- `src/data/gateway/`

## 8. Claim Discipline

Use the [Claim Registry](../claims/claim_registry.md) before paper-facing use.


---

## FRED

# FRED

## 1. Dataset Role

Official/public data access route for many proxy and benchmark series.

## 2. Source And Access

Federal Reserve Economic Data API or downloaded releases.

## 3. Frequency Policy

Each series needs native frequency, target frequency, release lag, and
aggregation policy.

## 4. Allowed Uses

- proxy core when series is structurally registered
- benchmark/control when series is broad stress or volatility
- paper output only after manifest and no-lookahead check

## 5. Forbidden Uses

- implicit release timing assumptions
- mixing benchmark series into proxy core without explicit registry change

## 6. Manifest Requirements

- series-level manifest
- no-lookahead check
- allowed-use tag

## 7. Related Code

- `src/data/adapters/public_adapters.py`
- `src/data/gateway/data_hub.py`

## 8. Claim Discipline

Use the [Claim Registry](../claims/claim_registry.md) before paper-facing use.


---

## NFCI

# NFCI

## 1. Dataset Role

Benchmark/control. NFCI is not part of `Sigma_t` proxy core by default.

## 2. Source And Access

Federal Reserve Bank of Chicago / FRED where available. Register a manifest
before use in reports or paper outputs.

## 3. Frequency Policy

Use release-lag-aware weekly alignment. Do not forward-fill into earlier dates
than public availability.

## 4. Allowed Uses

- benchmark comparison
- residualization control
- falsification gate

## 5. Forbidden Uses

- default `Sigma_t` core construction
- proof of structural morphology by itself

## 6. Manifest Requirements

- data manifest under `data/manifests/`
- no-lookahead check under `tests/no_lookahead/` or equivalent test path

## 7. Related Code

- `src/benchmarks/benchmark_registry.py`
- `src/diagnostics/residualization.py`

## 8. Claim Discipline

Use the [Claim Registry](../claims/claim_registry.md) before paper-facing use.


---

## OFR_FSI

# OFR FSI

## 1. Dataset Role

Benchmark/control. OFR FSI is a broad stress comparator, not default proxy core.

## 2. Source And Access

Office of Financial Research public data. Register a manifest before report or
paper use.

## 3. Frequency Policy

Use native-release timing and record any aggregation or alignment.

## 4. Allowed Uses

- broad stress comparison
- residualization control
- rejection gate

## 5. Forbidden Uses

- unregistered `Sigma_t` construction
- direct evidence of `M/D/K/X` morphology

## 6. Manifest Requirements

- data manifest
- no-lookahead check
- benchmark-role tag

## 7. Related Code

- `src/benchmarks/benchmark_registry.py`

## 8. Claim Discipline

Use the [Claim Registry](../claims/claim_registry.md) before paper-facing use.


---

## SEC_EDGAR

# SEC EDGAR

## 1. Dataset Role

Official filing source. Can support verifiability, bank balance-sheet, issuer,
and case diagnostics when structured.

## 2. Source And Access

SEC EDGAR API, filings, and extracted structured fields.

## 3. Frequency Policy

Use filing date and public availability. Do not use period-end accounting data
as if it were known before filing.

## 4. Allowed Uses

- structured filing fields after manifest
- case diagnostics
- observability checks

## 5. Forbidden Uses

- PDF/table extraction as formal data without structured registration
- lookahead from later filings into earlier decision dates

## 6. Manifest Requirements

- filing manifest
- extraction schema
- no-lookahead check

## 7. Related Code

- `src/data/adapters/public_adapters.py`
- `src/observability/`

## 8. Claim Discipline

Use the [Claim Registry](../claims/claim_registry.md) before paper-facing use.


---

## STLFSI

# STLFSI

## 1. Dataset Role

Benchmark/control. STLFSI variants can compare broad stress compression against
structural morphology.

## 2. Source And Access

Federal Reserve Bank of St. Louis / FRED where available.

## 3. Frequency Policy

Record native frequency, release lag, and target alignment.

## 4. Allowed Uses

- benchmark comparison
- residualization
- falsification gate

## 5. Forbidden Uses

- default `Sigma_t` core construction

## 6. Manifest Requirements

- benchmark data manifest
- no-lookahead check

## 7. Related Code

- `src/benchmarks/benchmark_registry.py`

## 8. Claim Discipline

Use the [Claim Registry](../claims/claim_registry.md) before paper-facing use.


---

## data_quality_rules

# Data Quality Rules

## 1. Dataset Role

Governance page for data admission into reports, diagnostics, and paper outputs.

## 2. Required Checks

- source identity
- local raw path
- processed path when applicable
- frequency policy
- missingness policy
- release lag or no-lookahead policy
- allowed-use tags

## 3. Allowed Uses

Data that passes these checks may enter the role specified by its manifest.

## 4. Forbidden Uses

- corpus documents as formal data without a structured dataset manifest
- benchmark indicators as proxy core without explicit reclassification
- paper claims from unmanifested notebook outputs

## 5. Manifest Requirements

Use schemas under `docs/schemas/`.

## 6. Related Code

- `src/data/quality/manifest.py`
- `src/data/quality/selector.py`
- `src/data/gateway/evidence_router.py`

## 7. Claim Discipline

Use the [Claim Registry](../claims/claim_registry.md) before paper-facing use.


---

## research_corpus

# Research Corpus

## 1. Dataset Role

Research corpus materials are narrative, institutional, and literature context.
They are not formal market data by default.

## 2. Source And Access

Materials are archived under `data/raw/research_corpus/` and described by
manifests under `data/manifests/research_corpus/`.

## 3. Frequency Policy

No market-data frequency is assumed. Publication date and access date are
metadata, not a tradable time series.

## 4. Allowed Uses

- macro regime language
- institution context
- methodology reference
- fund behavior sample
- case context
- writing style reference

## 5. Forbidden Uses

- `M/D/K/X` proxy core construction
- `Sigma_t` construction
- formal market-data evidence
- benchmark panel construction

## 6. Manifest Requirements

- provider
- title
- publication date when available
- URL
- local path
- file hash
- document type
- topics
- asset class
- strategy family
- usage tags
- `allowed_for_proxy_core=false` by default

## 7. Related Code

- `src/research_corpus/`
- `docs/contracts/research_corpus_contract.md`
- `docs/schemas/research_corpus_manifest.schema.json`

## 8. Claim Discipline

Use the [Claim Registry](../claims/claim_registry.md) before paper-facing use.
