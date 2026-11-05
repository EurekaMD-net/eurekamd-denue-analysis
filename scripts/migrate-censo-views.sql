-- v0.2.10 — Censo 2020 wider variable surface + locality grain.
--
-- Apply once after Censo ITER is loaded:
--   docker exec -i -u postgres supabase-db psql -U postgres -d postgres < scripts/migrate-censo-views.sql
-- scripts/load-censo.ts re-runs this file inside its reload transaction
-- (audit #144), so keep it free of BEGIN/COMMIT and psql meta-commands.
--
-- Idempotent: CREATE OR REPLACE for every view. The only data written is
-- the 11-row municipio_bridge_2025 seed (upsert), see municipios_2025 below.
-- censo_iter raw has 287 cols; v0.2.x exposed 14 in censo_municipios. This
-- migration extends censo_municipios to ~50 cols (religion / language /
-- migration / assets / education detail / civil status / disability) and
-- adds censo_localidades (~193k rows, sub-municipal grain).
--
-- Coverage note: v0.2.10 ships 2 endpoints reading censo_localidades but
-- ZERO endpoints reading the new muni-level extended cols. Those cols are
-- staged for a future /analytics/municipio-detail handler — exposing them
-- without a handler is intentional (the schema migration is reversible
-- only via DROP+CREATE; better to land it once and consume incrementally).
--
-- INEGI suppression sentinel is 'N/D' (152 locality rows in 2020 ITER on
-- privacy-protected fields). Every numeric cast is wrapped:
--   NULLIF(NULLIF(col, ''), 'N/D')::int    -- counts
--   NULLIF(NULLIF(col, ''), 'N/D')::numeric -- ratios / averages
-- Without both NULLIFs the cast throws on the first sentinel row and the
-- view becomes unqueryable. Mirrors the v0.2.6 CONEVAL '*' precedent.

-- =============================================================================
-- censo_municipios — extended (additive only; existing consumers unaffected)
-- =============================================================================
-- Filter loc='0000' AND mun<>'000' selects the 2,469 muni-rolled rows
-- (excludes the 32 entidad-rolled rows where mun='000' AND loc='0000').
-- All 6 existing analytics consumers SELECT explicit fields from cm — none
-- use SELECT *, so adding columns is a pure superset change.

CREATE OR REPLACE VIEW censo_municipios AS
SELECT
  cve_mun,
  entidad,
  mun,
  nom_mun,

  -- ─── Population (already exposed pre-v0.2.10) ───────────────────────────
  NULLIF(NULLIF(pobtot,    ''), 'N/D')::int     AS pobtot,
  NULLIF(NULLIF(pobfem,    ''), 'N/D')::int     AS pobfem,
  NULLIF(NULLIF(pobmas,    ''), 'N/D')::int     AS pobmas,
  NULLIF(NULLIF(p_60ymas,  ''), 'N/D')::int     AS p_60ymas,
  NULLIF(NULLIF(p_15ymas,  ''), 'N/D')::int     AS p_15ymas,
  NULLIF(NULLIF(p_18ymas,  ''), 'N/D')::int     AS p_18ymas,
  NULLIF(NULLIF(pea,       ''), 'N/D')::int     AS pea,
  NULLIF(NULLIF(pocupada,  ''), 'N/D')::int     AS pocupada,
  NULLIF(NULLIF(graproes,  ''), 'N/D')::numeric AS graproes,
  NULLIF(NULLIF(tvivhab,   ''), 'N/D')::int     AS tvivhab,
  NULLIF(NULLIF(tvivpar,   ''), 'N/D')::int     AS tvivpar,
  NULLIF(NULLIF(vph_inter, ''), 'N/D')::int     AS vph_inter,
  NULLIF(NULLIF(vph_autom, ''), 'N/D')::int     AS vph_autom,

  -- ─── Religion (v0.2.10 NEW) ─────────────────────────────────────────────
  NULLIF(NULLIF(pcatolica,  ''), 'N/D')::int    AS pcatolica,    -- católica
  NULLIF(NULLIF(pro_crieva, ''), 'N/D')::int    AS pro_crieva,   -- protestante / evangélico
  NULLIF(NULLIF(potras_rel, ''), 'N/D')::int    AS potras_rel,   -- otras religiones
  NULLIF(NULLIF(psin_relig, ''), 'N/D')::int    AS psin_relig,   -- sin religión

  -- ─── Indigenous & Afro (v0.2.10 NEW) ────────────────────────────────────
  NULLIF(NULLIF(p3ym_hli,  ''), 'N/D')::int     AS p3ym_hli,     -- 3+ habla LI
  NULLIF(NULLIF(p3hlinhe,  ''), 'N/D')::int     AS p3hlinhe,     -- LI sin español
  NULLIF(NULLIF(p3hli_he,  ''), 'N/D')::int     AS p3hli_he,     -- LI con español
  NULLIF(NULLIF(phog_ind,  ''), 'N/D')::int     AS phog_ind,     -- en hogar indígena
  NULLIF(NULLIF(pob_afro,  ''), 'N/D')::int     AS pob_afro,     -- afromexicano

  -- ─── Migration (v0.2.10 NEW) ────────────────────────────────────────────
  NULLIF(NULLIF(pnacent,   ''), 'N/D')::int     AS pnacent,      -- nacida en entidad
  NULLIF(NULLIF(pnacoe,    ''), 'N/D')::int     AS pnacoe,       -- nacida en otra entidad
  NULLIF(NULLIF(pres2015,  ''), 'N/D')::int     AS pres2015,     -- residente misma ent en 2015
  NULLIF(NULLIF(presoe15,  ''), 'N/D')::int     AS presoe15,     -- residente otra ent en 2015

  -- ─── Education detail (v0.2.10 NEW; supplements graproes) ───────────────
  NULLIF(NULLIF(p15ym_an,  ''), 'N/D')::int     AS p15ym_an,     -- 15+ analfabeta
  NULLIF(NULLIF(p15ym_se,  ''), 'N/D')::int     AS p15ym_se,     -- 15+ sin escolaridad
  NULLIF(NULLIF(p15pri_in, ''), 'N/D')::int     AS p15pri_in,    -- 15+ primaria incompleta
  NULLIF(NULLIF(p15pri_co, ''), 'N/D')::int     AS p15pri_co,    -- 15+ primaria completa
  NULLIF(NULLIF(p15sec_in, ''), 'N/D')::int     AS p15sec_in,    -- 15+ secundaria incompleta
  NULLIF(NULLIF(p15sec_co, ''), 'N/D')::int     AS p15sec_co,    -- 15+ secundaria completa
  NULLIF(NULLIF(p18ym_pb,  ''), 'N/D')::int     AS p18ym_pb,     -- 18+ con educ. postbásica

  -- ─── Civil status (v0.2.10 NEW) ─────────────────────────────────────────
  NULLIF(NULLIF(p12ym_solt, ''), 'N/D')::int    AS p12ym_solt,
  NULLIF(NULLIF(p12ym_casa, ''), 'N/D')::int    AS p12ym_casa,
  NULLIF(NULLIF(p12ym_sepa, ''), 'N/D')::int    AS p12ym_sepa,

  -- ─── Disability summary (v0.2.10 NEW) ───────────────────────────────────
  NULLIF(NULLIF(pcon_disc, ''), 'N/D')::int     AS pcon_disc,    -- con discapacidad
  NULLIF(NULLIF(pcon_limi, ''), 'N/D')::int     AS pcon_limi,    -- con limitación
  NULLIF(NULLIF(psind_lim, ''), 'N/D')::int     AS psind_lim,    -- sin discap/limit

  -- ─── Health coverage (v0.2.10 NEW; complements v0.2.7 AGEB-grain) ───────
  NULLIF(NULLIF(psinder,    ''), 'N/D')::int    AS psinder,      -- sin derechohabiencia
  NULLIF(NULLIF(pder_ss,    ''), 'N/D')::int    AS pder_ss,      -- con servicios salud
  NULLIF(NULLIF(pder_imss,  ''), 'N/D')::int    AS pder_imss,    -- IMSS
  NULLIF(NULLIF(pder_iste,  ''), 'N/D')::int    AS pder_iste,    -- ISSSTE
  NULLIF(NULLIF(pder_segp,  ''), 'N/D')::int    AS pder_segp,    -- SegPop / INSABI
  NULLIF(NULLIF(pder_imssb, ''), 'N/D')::int    AS pder_imssb,   -- IMSS-Bienestar
  NULLIF(NULLIF(pafil_ipriv,''), 'N/D')::int    AS pafil_ipriv,  -- privada

  -- ─── Household assets (v0.2.10 NEW; vph_inter+autom already exposed) ────
  NULLIF(NULLIF(vph_refri,  ''), 'N/D')::int    AS vph_refri,
  NULLIF(NULLIF(vph_lavad,  ''), 'N/D')::int    AS vph_lavad,
  NULLIF(NULLIF(vph_hmicro, ''), 'N/D')::int    AS vph_hmicro,
  NULLIF(NULLIF(vph_moto,   ''), 'N/D')::int    AS vph_moto,
  NULLIF(NULLIF(vph_bici,   ''), 'N/D')::int    AS vph_bici,
  NULLIF(NULLIF(vph_radio,  ''), 'N/D')::int    AS vph_radio,
  NULLIF(NULLIF(vph_tv,     ''), 'N/D')::int    AS vph_tv,
  NULLIF(NULLIF(vph_pc,     ''), 'N/D')::int    AS vph_pc,
  NULLIF(NULLIF(vph_telef,  ''), 'N/D')::int    AS vph_telef,
  NULLIF(NULLIF(vph_cel,    ''), 'N/D')::int    AS vph_cel,
  NULLIF(NULLIF(vph_stvp,   ''), 'N/D')::int    AS vph_stvp,     -- TV de paga
  NULLIF(NULLIF(vph_spmvpi, ''), 'N/D')::int    AS vph_spmvpi,   -- streaming
  NULLIF(NULLIF(vph_cvj,    ''), 'N/D')::int    AS vph_cvj,      -- consola
  NULLIF(NULLIF(vph_snbien, ''), 'N/D')::int    AS vph_snbien,   -- sin bienes

  -- nom_ent appended at the end (CREATE OR REPLACE VIEW can only add cols
  -- at the END of the SELECT list — not insert in the middle). Surfaces
  -- the human-readable entidad name for /analytics/municipio-detail
  -- responses, mirroring censo_localidades which already exposes nom_ent.
  -- Audit W1 (2026-05-09).
  nom_ent,

  -- p_12ymas appended at the end (same rule): Censo PEA covers ages 12+,
  -- so it is the denominator of locust-muni's pct_pea (audit #67).
  NULLIF(NULLIF(p_12ymas, ''), 'N/D')::int     AS p_12ymas
FROM censo_iter
WHERE loc = '0000' AND mun <> '000';

-- =============================================================================
-- censo_localidades — locality-grain (v0.2.10 NEW)
-- =============================================================================
-- One row per (entidad, mun, loc) where loc is a real INEGI locality.
-- ~193k rows (vs 2,469 munis). Localities range from 1-pop ranchos to
-- 1.8M-pop cities. tamloc 1-14 size code (1=1-249, 14=1M+).
--
-- Key derivations (loc/mun/entidad in censo_iter are zero-padded text;
-- verified 2026-09-26: 0 unpadded rows, cve_mun = entidad||mun everywhere):
--   cve_loc = cve_mun || loc(4) — 9-char DGIS-style
--   cve_mun = censo_iter's generated cve_mun column — joins to
--             censo_municipios. Raw columns (not LPAD expressions) so the
--             idx_censo_iter_cve_mun_loc index serves lookups (audit #118:
--             the LPAD form seq-scanned all 195k rows, ~0.5 s per call).
--
-- Filter excludes the 2 rolled-up rows (loc='0000' AND mun<>'000' = muni
-- total; loc='0000' AND mun='000' = entidad total) and INEGI's 9998/9999
-- buckets ("Localidades de una/dos viviendas" — aggregates of many tiny
-- places, not localities; audit #68).
--
-- INEGI suppresses small localities for privacy: pobtot is always
-- emitted; derived fields (religion, language, assets) become 'N/D' when
-- the locality has fewer than ~50 households. Same NULLIF guards as muni.
--
-- Geocoded via censo_iter.{longitud,latitud,altitud} — these come as
-- numeric strings in the raw load. For localities with only 1-2 households
-- INEGI sometimes ships these as 'N/D' too. Cast guards apply.

-- CREATE OR REPLACE keeps grants (names and types are unchanged). Postgres
-- doesn't allow dropping or renaming columns on a replacement: add columns
-- only at the end of the SELECT; reach for DROP+CREATE only when removing or
-- renaming, grep consumers first, and re-GRANT SELECT to denue_sage.
CREATE OR REPLACE VIEW censo_localidades AS
SELECT
  -- ─── Identity ───────────────────────────────────────────────────────────
  cve_mun || loc                                                   AS cve_loc,
  cve_mun,
  entidad,
  mun,
  loc,
  nom_loc,
  nom_mun,
  nom_ent,
  NULLIF(NULLIF(tamloc, ''), 'N/D')::int                           AS tamloc,
  -- INEGI ITER ships latitud/longitud as DMS strings (19°21'32.414" N) which
  -- can't be cast to numeric without a parser; deferred to a follow-up
  -- sprint if downstream needs decimal coords. Establishment-level geo is
  -- already in establecimientos.geom (decimal degrees, SRID 4326).
  -- altitud is plain numeric for 189,409 / 193,094 localities; the 23
  -- legacy "00-N" coded rows return NULL via the regex guard.
  CASE WHEN altitud ~ '^-?[0-9]+(\.[0-9]+)?$'
       THEN altitud::numeric ELSE NULL END                         AS altitud_m,

  -- ─── Population ─────────────────────────────────────────────────────────
  NULLIF(NULLIF(pobtot,   ''), 'N/D')::int     AS pobtot,
  NULLIF(NULLIF(pobfem,   ''), 'N/D')::int     AS pobfem,
  NULLIF(NULLIF(pobmas,   ''), 'N/D')::int     AS pobmas,
  NULLIF(NULLIF(p_60ymas, ''), 'N/D')::int     AS p_60ymas,
  NULLIF(NULLIF(p_15ymas, ''), 'N/D')::int     AS p_15ymas,
  NULLIF(NULLIF(p_18ymas, ''), 'N/D')::int     AS p_18ymas,
  NULLIF(NULLIF(pea,      ''), 'N/D')::int     AS pea,
  NULLIF(NULLIF(pocupada, ''), 'N/D')::int     AS pocupada,
  NULLIF(NULLIF(graproes, ''), 'N/D')::numeric AS graproes,
  NULLIF(NULLIF(tvivhab,  ''), 'N/D')::int     AS tvivhab,
  NULLIF(NULLIF(tvivpar,  ''), 'N/D')::int     AS tvivpar,

  -- ─── Religion ───────────────────────────────────────────────────────────
  NULLIF(NULLIF(pcatolica,  ''), 'N/D')::int   AS pcatolica,
  NULLIF(NULLIF(pro_crieva, ''), 'N/D')::int   AS pro_crieva,
  NULLIF(NULLIF(potras_rel, ''), 'N/D')::int   AS potras_rel,
  NULLIF(NULLIF(psin_relig, ''), 'N/D')::int   AS psin_relig,

  -- ─── Indigenous & Afro ──────────────────────────────────────────────────
  NULLIF(NULLIF(p3ym_hli, ''), 'N/D')::int     AS p3ym_hli,
  NULLIF(NULLIF(p3hlinhe, ''), 'N/D')::int     AS p3hlinhe,
  NULLIF(NULLIF(p3hli_he, ''), 'N/D')::int     AS p3hli_he,
  NULLIF(NULLIF(phog_ind, ''), 'N/D')::int     AS phog_ind,
  NULLIF(NULLIF(pob_afro, ''), 'N/D')::int     AS pob_afro,

  -- ─── Migration ──────────────────────────────────────────────────────────
  NULLIF(NULLIF(pnacent,  ''), 'N/D')::int     AS pnacent,
  NULLIF(NULLIF(pnacoe,   ''), 'N/D')::int     AS pnacoe,
  NULLIF(NULLIF(pres2015, ''), 'N/D')::int     AS pres2015,
  NULLIF(NULLIF(presoe15, ''), 'N/D')::int     AS presoe15,

  -- ─── Education detail ───────────────────────────────────────────────────
  NULLIF(NULLIF(p15ym_an, ''), 'N/D')::int     AS p15ym_an,
  NULLIF(NULLIF(p15ym_se, ''), 'N/D')::int     AS p15ym_se,
  NULLIF(NULLIF(p18ym_pb, ''), 'N/D')::int     AS p18ym_pb,

  -- ─── Health coverage ────────────────────────────────────────────────────
  NULLIF(NULLIF(psinder,     ''), 'N/D')::int  AS psinder,
  NULLIF(NULLIF(pder_ss,     ''), 'N/D')::int  AS pder_ss,
  NULLIF(NULLIF(pder_imss,   ''), 'N/D')::int  AS pder_imss,
  NULLIF(NULLIF(pder_iste,   ''), 'N/D')::int  AS pder_iste,
  NULLIF(NULLIF(pder_segp,   ''), 'N/D')::int  AS pder_segp,
  NULLIF(NULLIF(pder_imssb,  ''), 'N/D')::int  AS pder_imssb,
  NULLIF(NULLIF(pafil_ipriv, ''), 'N/D')::int  AS pafil_ipriv,

  -- ─── Household assets ───────────────────────────────────────────────────
  NULLIF(NULLIF(vph_inter,  ''), 'N/D')::int   AS vph_inter,
  NULLIF(NULLIF(vph_autom,  ''), 'N/D')::int   AS vph_autom,
  NULLIF(NULLIF(vph_refri,  ''), 'N/D')::int   AS vph_refri,
  NULLIF(NULLIF(vph_lavad,  ''), 'N/D')::int   AS vph_lavad,
  NULLIF(NULLIF(vph_pc,     ''), 'N/D')::int   AS vph_pc,
  NULLIF(NULLIF(vph_cel,    ''), 'N/D')::int   AS vph_cel,
  NULLIF(NULLIF(vph_tv,     ''), 'N/D')::int   AS vph_tv,
  NULLIF(NULLIF(vph_snbien, ''), 'N/D')::int   AS vph_snbien
FROM censo_iter
WHERE loc <> '0000' AND mun <> '000' AND loc NOT IN ('9998', '9999');

-- =============================================================================
-- censo_entidades — state-grain (v0.2.10 follow-on, 2026-05-09)
-- =============================================================================
-- One row per entidad (32 rows). Censo ITER raw has 33 rolled rows where
-- mun='000' AND loc='0000' — 32 entidades plus a national-total row with
-- entidad='00' (nom_ent='Total nacional'). The national row is excluded
-- here; expose it via a separate /analytics/national-detail endpoint if
-- ever needed (out of scope this bundle).
--
-- Same demographic surface as censo_municipios. Drops muni-grain identity
-- (cve_mun, mun, nom_mun); adds cve_ent (=entidad) for clean joining.
-- nom_ent already lives at this grain — no append-at-end needed.
--
-- Suppression: entidad-grain rolls cover millions of households per row,
-- so 'N/D' essentially never fires. NULLIF guards still applied for
-- defensive parity with sibling views.

CREATE OR REPLACE VIEW censo_entidades AS
SELECT
  -- ─── Identity ───────────────────────────────────────────────────────────
  entidad AS cve_ent,
  entidad,
  nom_ent,

  -- ─── Population ─────────────────────────────────────────────────────────
  NULLIF(NULLIF(pobtot,    ''), 'N/D')::int     AS pobtot,
  NULLIF(NULLIF(pobfem,    ''), 'N/D')::int     AS pobfem,
  NULLIF(NULLIF(pobmas,    ''), 'N/D')::int     AS pobmas,
  NULLIF(NULLIF(p_60ymas,  ''), 'N/D')::int     AS p_60ymas,
  NULLIF(NULLIF(p_15ymas,  ''), 'N/D')::int     AS p_15ymas,
  NULLIF(NULLIF(p_18ymas,  ''), 'N/D')::int     AS p_18ymas,
  NULLIF(NULLIF(pea,       ''), 'N/D')::int     AS pea,
  NULLIF(NULLIF(pocupada,  ''), 'N/D')::int     AS pocupada,
  NULLIF(NULLIF(graproes,  ''), 'N/D')::numeric AS graproes,
  NULLIF(NULLIF(tvivhab,   ''), 'N/D')::int     AS tvivhab,
  NULLIF(NULLIF(tvivpar,   ''), 'N/D')::int     AS tvivpar,

  -- ─── Religion ───────────────────────────────────────────────────────────
  NULLIF(NULLIF(pcatolica,  ''), 'N/D')::int    AS pcatolica,
  NULLIF(NULLIF(pro_crieva, ''), 'N/D')::int    AS pro_crieva,
  NULLIF(NULLIF(potras_rel, ''), 'N/D')::int    AS potras_rel,
  NULLIF(NULLIF(psin_relig, ''), 'N/D')::int    AS psin_relig,

  -- ─── Indigenous & Afro ──────────────────────────────────────────────────
  NULLIF(NULLIF(p3ym_hli, ''), 'N/D')::int      AS p3ym_hli,
  NULLIF(NULLIF(p3hlinhe, ''), 'N/D')::int      AS p3hlinhe,
  NULLIF(NULLIF(p3hli_he, ''), 'N/D')::int      AS p3hli_he,
  NULLIF(NULLIF(phog_ind, ''), 'N/D')::int      AS phog_ind,
  NULLIF(NULLIF(pob_afro, ''), 'N/D')::int      AS pob_afro,

  -- ─── Migration ──────────────────────────────────────────────────────────
  NULLIF(NULLIF(pnacent,  ''), 'N/D')::int      AS pnacent,
  NULLIF(NULLIF(pnacoe,   ''), 'N/D')::int      AS pnacoe,
  NULLIF(NULLIF(pres2015, ''), 'N/D')::int      AS pres2015,
  NULLIF(NULLIF(presoe15, ''), 'N/D')::int      AS presoe15,

  -- ─── Education detail ───────────────────────────────────────────────────
  NULLIF(NULLIF(p15ym_an,  ''), 'N/D')::int     AS p15ym_an,
  NULLIF(NULLIF(p15ym_se,  ''), 'N/D')::int     AS p15ym_se,
  NULLIF(NULLIF(p15pri_in, ''), 'N/D')::int     AS p15pri_in,
  NULLIF(NULLIF(p15pri_co, ''), 'N/D')::int     AS p15pri_co,
  NULLIF(NULLIF(p15sec_in, ''), 'N/D')::int     AS p15sec_in,
  NULLIF(NULLIF(p15sec_co, ''), 'N/D')::int     AS p15sec_co,
  NULLIF(NULLIF(p18ym_pb,  ''), 'N/D')::int     AS p18ym_pb,

  -- ─── Civil status ───────────────────────────────────────────────────────
  NULLIF(NULLIF(p12ym_solt, ''), 'N/D')::int    AS p12ym_solt,
  NULLIF(NULLIF(p12ym_casa, ''), 'N/D')::int    AS p12ym_casa,
  NULLIF(NULLIF(p12ym_sepa, ''), 'N/D')::int    AS p12ym_sepa,

  -- ─── Disability summary ─────────────────────────────────────────────────
  NULLIF(NULLIF(pcon_disc, ''), 'N/D')::int     AS pcon_disc,
  NULLIF(NULLIF(pcon_limi, ''), 'N/D')::int     AS pcon_limi,
  NULLIF(NULLIF(psind_lim, ''), 'N/D')::int     AS psind_lim,

  -- ─── Health coverage ────────────────────────────────────────────────────
  NULLIF(NULLIF(psinder,     ''), 'N/D')::int   AS psinder,
  NULLIF(NULLIF(pder_ss,     ''), 'N/D')::int   AS pder_ss,
  NULLIF(NULLIF(pder_imss,   ''), 'N/D')::int   AS pder_imss,
  NULLIF(NULLIF(pder_iste,   ''), 'N/D')::int   AS pder_iste,
  NULLIF(NULLIF(pder_segp,   ''), 'N/D')::int   AS pder_segp,
  NULLIF(NULLIF(pder_imssb,  ''), 'N/D')::int   AS pder_imssb,
  NULLIF(NULLIF(pafil_ipriv, ''), 'N/D')::int   AS pafil_ipriv,

  -- ─── Household assets ───────────────────────────────────────────────────
  NULLIF(NULLIF(vph_inter,  ''), 'N/D')::int    AS vph_inter,
  NULLIF(NULLIF(vph_autom,  ''), 'N/D')::int    AS vph_autom,
  NULLIF(NULLIF(vph_refri,  ''), 'N/D')::int    AS vph_refri,
  NULLIF(NULLIF(vph_lavad,  ''), 'N/D')::int    AS vph_lavad,
  NULLIF(NULLIF(vph_hmicro, ''), 'N/D')::int    AS vph_hmicro,
  NULLIF(NULLIF(vph_moto,   ''), 'N/D')::int    AS vph_moto,
  NULLIF(NULLIF(vph_bici,   ''), 'N/D')::int    AS vph_bici,
  NULLIF(NULLIF(vph_radio,  ''), 'N/D')::int    AS vph_radio,
  NULLIF(NULLIF(vph_tv,     ''), 'N/D')::int    AS vph_tv,
  NULLIF(NULLIF(vph_pc,     ''), 'N/D')::int    AS vph_pc,
  NULLIF(NULLIF(vph_telef,  ''), 'N/D')::int    AS vph_telef,
  NULLIF(NULLIF(vph_cel,    ''), 'N/D')::int    AS vph_cel,
  NULLIF(NULLIF(vph_stvp,   ''), 'N/D')::int    AS vph_stvp,
  NULLIF(NULLIF(vph_spmvpi, ''), 'N/D')::int    AS vph_spmvpi,
  NULLIF(NULLIF(vph_cvj,    ''), 'N/D')::int    AS vph_cvj,
  NULLIF(NULLIF(vph_snbien, ''), 'N/D')::int    AS vph_snbien
FROM censo_iter
WHERE mun = '000' AND loc = '0000' AND entidad <> '00';

-- =============================================================================
-- municipios_2025 — canonical municipio universe on 2025 keys (2,478)
-- =============================================================================
-- DENUE 05/2026, CLUES, SESNSP and CE 2024 already key rows by the 2025
-- municipio catalog: the 2,469 Censo 2020 keys plus 9 municipios created
-- 2019–2024 (docs/EIC-2025-RECON-2026-09-28.md §2–§3). Handlers that drive
-- from censo_municipios drop those 9 (4,950 DENUE rows on 2026-09-28).
--
-- municipio_bridge_2025: one row per (2025 child, 2020 parent) pair. 02007
-- San Felipe and 25020 Juan José Ríos have two parents each, so 11 rows for
-- 9 children. Parent names are censo_municipios' spellings; child names are
-- the EIC 2025 NOM_MUN with the footnote '*' stripped.
--
-- municipios_2025: every censo_municipios row plus the 9 children.
-- is_new_2025 marks the 9; parent_cve_mun_2020 lists their 2020 parent
-- keys (empty for the 2,469). A child's census columns are NULL: the
-- parent's 2020 values describe the pre-split territory, and copying them
-- would double-count the population the parent still reports. They stay
-- NULL until EIC 2025 is loaded (recon §5 step 2). nom_ent comes from
-- censo_entidades by the key's entidad prefix.
--
-- Identity columns first, then the same census columns as censo_municipios; add
-- new columns only at the END (CREATE OR REPLACE VIEW can only append).
--
-- scripts/migrations/027-municipio-bridge-2025.sql carries a verbatim copy
-- of this section (psql piped over stdin cannot include this file);
-- scripts/migrations/027-municipio-bridge-2025.test.ts fails on any drift.
-- >>> municipios_2025 section
-- NOTE: the seed below is upsert-only; re-parenting a child later needs an explicit DELETE of the old pair.
CREATE TABLE IF NOT EXISTS municipio_bridge_2025 (
  cve_mun_2025        TEXT NOT NULL CHECK (cve_mun_2025 ~ '^[0-9]{5}$'),
  nom_mun_2025        TEXT NOT NULL,
  cve_mun_2020_parent TEXT NOT NULL CHECK (cve_mun_2020_parent ~ '^[0-9]{5}$'),
  nom_mun_2020_parent TEXT NOT NULL,
  decreto             DATE,
  PRIMARY KEY (cve_mun_2025, cve_mun_2020_parent),
  CHECK (cve_mun_2025 <> cve_mun_2020_parent),
  CHECK (left(cve_mun_2025, 2) = left(cve_mun_2020_parent, 2))
);

INSERT INTO municipio_bridge_2025
  (cve_mun_2025, nom_mun_2025, cve_mun_2020_parent, nom_mun_2020_parent, decreto)
VALUES
  ('02007', 'San Felipe',            '02001', 'Ensenada',             '2021-07-01'),
  ('02007', 'San Felipe',            '02002', 'Mexicali',             '2021-07-01'),
  ('04013', 'Dzitbalché',            '04001', 'Calkiní',              '2019-04-26'),
  ('12082', 'Las Vigas',             '12053', 'San Marcos',           '2021-09-28'),
  ('12083', 'Ñuu Savi',              '12012', 'Ayutla de los Libres', '2021-09-28'),
  ('12084', 'Santa Cruz del Rincón', '12041', 'Malinaltepec',         '2021-09-28'),
  ('12085', 'San Nicolás',           '12023', 'Cuajinicuilapa',       '2021-09-28'),
  ('24059', 'Villa de Pozos',        '24028', 'San Luis Potosí',      '2024-07-22'),
  ('25019', 'Eldorado',              '25006', 'Culiacán',             '2021-03-22'),
  ('25020', 'Juan José Ríos',        '25011', 'Guasave',              '2023-04-28'),
  ('25020', 'Juan José Ríos',        '25001', 'Ahome',                '2023-04-28')
ON CONFLICT (cve_mun_2025, cve_mun_2020_parent) DO UPDATE SET
  nom_mun_2025        = EXCLUDED.nom_mun_2025,
  nom_mun_2020_parent = EXCLUDED.nom_mun_2020_parent,
  decreto             = EXCLUDED.decreto;

CREATE OR REPLACE VIEW municipios_2025 AS
SELECT
  cve_mun, entidad, mun, nom_mun, nom_ent,
  false AS is_new_2025,
  '{}'::text[] AS parent_cve_mun_2020,
  pobtot, pobfem, pobmas, p_60ymas, p_15ymas, p_18ymas, p_12ymas,
  pea, pocupada, graproes, tvivhab, tvivpar, vph_inter, vph_autom,
  pcatolica, pro_crieva, potras_rel, psin_relig,
  p3ym_hli, p3hlinhe, p3hli_he, phog_ind, pob_afro,
  pnacent, pnacoe, pres2015, presoe15,
  p15ym_an, p15ym_se, p15pri_in, p15pri_co, p15sec_in, p15sec_co, p18ym_pb,
  p12ym_solt, p12ym_casa, p12ym_sepa,
  pcon_disc, pcon_limi, psind_lim,
  psinder, pder_ss, pder_imss, pder_iste, pder_segp, pder_imssb, pafil_ipriv,
  vph_refri, vph_lavad, vph_hmicro, vph_moto, vph_bici, vph_radio, vph_tv,
  vph_pc, vph_telef, vph_cel, vph_stvp, vph_spmvpi, vph_cvj, vph_snbien
FROM censo_municipios
UNION ALL
SELECT
  b.cve_mun_2025, left(b.cve_mun_2025, 2), right(b.cve_mun_2025, 3),
  b.nom_mun_2025, ce.nom_ent,
  true,
  array_agg(b.cve_mun_2020_parent ORDER BY b.cve_mun_2020_parent),
  -- Census columns: NULL, never the parent's (see header). Same order as
  -- the first branch; each NULL takes that branch's type.
  NULL, NULL, NULL, NULL, NULL, NULL, NULL,
  NULL, NULL, NULL, NULL, NULL, NULL, NULL,
  NULL, NULL, NULL, NULL,
  NULL, NULL, NULL, NULL, NULL,
  NULL, NULL, NULL, NULL,
  NULL, NULL, NULL, NULL, NULL, NULL, NULL,
  NULL, NULL, NULL,
  NULL, NULL, NULL,
  NULL, NULL, NULL, NULL, NULL, NULL, NULL,
  NULL, NULL, NULL, NULL, NULL, NULL, NULL,
  NULL, NULL, NULL, NULL, NULL, NULL, NULL
FROM municipio_bridge_2025 b
LEFT JOIN censo_entidades ce ON ce.cve_ent = left(b.cve_mun_2025, 2)
GROUP BY b.cve_mun_2025, b.nom_mun_2025, ce.nom_ent;
-- <<< municipios_2025 section

-- Smoke-tests (manual; run after applying):
--   SELECT cve_mun, pobtot, pcatolica, vph_inter FROM censo_municipios WHERE cve_mun='09015';
--   SELECT count(*) FROM censo_localidades;
--   SELECT cve_loc, nom_loc, pobtot, tamloc FROM censo_localidades
--     WHERE cve_mun='09015' ORDER BY pobtot DESC NULLS LAST LIMIT 10;
--   SELECT cve_loc, nom_loc, pobtot FROM censo_localidades
--     WHERE pcatolica IS NULL AND pobtot > 0 LIMIT 5;  -- N/D suppression hits
--   SELECT count(*), MIN(pobtot), MAX(pobtot) FROM censo_entidades;
--   SELECT cve_ent, nom_ent, pobtot, pcatolica, vph_inter FROM censo_entidades
--     WHERE cve_ent='09';  -- CDMX
--   SELECT count(*), count(DISTINCT cve_mun), count(*) FILTER (WHERE is_new_2025)
--     FROM municipios_2025;  -- 2478 | 2478 | 9
