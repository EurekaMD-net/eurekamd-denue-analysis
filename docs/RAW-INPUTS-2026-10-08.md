# Raw inputs pruned 2026-10-08

Disk-pressure cleanup. Every file below had already been loaded (verified against
`dataset_versions` and live row counts, 2026-10-08) and is re-downloadable from a
recorded URL. The live API does not read any of them. 9.3 GB freed.

## Removed

| Path | Fed | DB evidence | Re-download |
|---|---|---|---|
| `data/raw/*.json` (32 states, 4.1 GB) | `establecimientos` | 6,138,075 rows = `data/state/pipeline-state.json` extracted = loaded; ledger row 1 (DENUE 05/2026) | `scripts/extract.ts` (INEGI DENUE API, ~10 h). The 11/2026 refresh regenerates them |
| `raw/mg2025/794551163061_s.zip` (2.8 GB) | `*_polygons_2025` | 2,478 mun + 82,283 AGEB; ledger row 26 carries the same sha256 as `raw/mg2025/SHA256SUMS` | URL + parallel-range recipe in `raw/mg2025/README.md` |
| `raw/ageb_manzana/*.zip` (32, 1.2 GB) | `censo_ageb_raw` | 1.68 M rows, 32 entidades; ledger row 15 | `inegi.org.mx/contenidos/programas/ccpv/2020/datosabiertos/ageb_manzana/ageb_mza_urbana_NN_cpv2020_csv.zip` |
| `raw/conjunto_de_datos_ce_*_2024_csv.zip` (33) | `ce2024_raw` | 1,916,601 rows, 32 entidades (`e03`); ledger row 14 | `…/programas/ce/2024/datosabiertos/conjunto_de_datos_ce_<XXX>_2024_csv.zip` |
| `data/enoe/*.zip` (4) + extracted dirs | `enoe_sdem_raw` | 1,688,390 rows, 4 trimestres; ledger row 10 | `…/programas/enoe/15ymas/datosabiertos/2025/conjunto_de_datos_enoe_2025_{1,2,3,4}t_csv.zip` |
| `data/edr/edr2024.zip` + extracted | `inegi_edr_defunciones_raw` | 819,672 rows; ledger row 9 | `…/programas/edr/datosabiertos/defunciones/2024/conjunto_de_datos_edr2024_csv.zip` |
| `data/enigh/enigh2024.zip` + extracted | `enigh_concentradohogar_raw` | 91,414 households; ledger row 16 | `…/programas/enigh/nc/2024/datosabiertos/conjunto_de_datos_enigh2024_ns_csv.zip` |
| `raw/mg2025/mun/` (59 MB) | — | extracted copy of `00mun` from the zip | re-extract |

## Kept, and why

- `raw/osm/mexico-latest.osm.pbf` (626 MB) + `data/osm-cache/` — **runtime input**: `src/osm/osmium.ts` extracts per-municipio roads on demand for the street-geometry endpoint. Do not delete.
- `raw/sesnsp/` (364 MB) — source is a SharePoint link that only resolves in a browser (`docs/DATA-FRESHNESS-2026-09-27.md` §1).
- `data/state/` (322 MB) — load ledgers plus `denue-stale-2026-09.rows.csv.gz`, the only undo for the 2026-09-28 stale-CLEE cleanup (no pg_dump from before that date survives). Keep until the 11/2026 refresh.
- `raw/cofepris/`, `raw/clues/`, small CSV/zip inputs — superseded upstream editions return 404.
- `raw/mg2025/README.md` + `SHA256SUMS` — the re-download recipe.

## Offsite note

The desktop rsync mirror excludes `data-intelligence/*/raw/`, so nothing under `raw/`
ever had an offsite copy. `data/` was NOT excluded: `data/raw`, `data/enoe`, `data/edr`,
`data/enigh` shipped nightly until this cleanup and the mirror drops them on its next
pull. Operator follow-up: add those four paths to the PC exclude list so they do not
ship again after the 11/2026 refresh.
