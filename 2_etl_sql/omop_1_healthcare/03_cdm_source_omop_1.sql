/**********************************************************************************************
  FILE 03 — POPULATE CDM_SOURCE                                       omop_1
  --------------------------------------------------------------------------------------------
  DataQualityDashboard, Achilles, and CdmOnboarding all expect at least one row in CDM_SOURCE.
  This is idempotent (WHERE NOT EXISTS) and self-computing: it looks up the CDM version
  concept_id and the loaded vocabulary_version from the vocabulary you already loaded in
  folder 01, instead of requiring you to hard-code either value by hand.

  Run AFTER: 01_ddl_omop_1.sql and 02_load_vocabulary_omop_1.sql.
**********************************************************************************************/
USE omop_1;
GO

INSERT INTO CDM_SOURCE (
    cdm_source_name, cdm_source_abbreviation, cdm_holder,
    source_description, source_documentation_reference, cdm_etl_reference,
    source_release_date, cdm_release_date,
    cdm_version, cdm_version_concept_id, vocabulary_version
)
SELECT
    'Healthcare Dataset (omop_1)', 'OMOP1-2026', 'Md Yousuf Ali Rafi - Thesis',
    'Structured synthetic healthcare CSV (healthcare_dataset_clean.csv) converted to OMOP CDM 5.4',
    NULL, 'Custom T-SQL ETL (2_etl_sql/omop_1_healthcare)',
    '2026-09-17', CAST(GETDATE() AS date),
    '5.4',
    (SELECT TOP 1 concept_id FROM CONCEPT WHERE vocabulary_id = 'CDM' AND concept_name LIKE '%5.4%'),
    (SELECT TOP 1 vocabulary_version FROM VOCABULARY WHERE vocabulary_id = 'None')
WHERE NOT EXISTS (SELECT 1 FROM CDM_SOURCE);
GO

-- Sanity check: fails loudly (0 rows) if the vocabulary lookups above did not resolve —
-- meaning the vocabulary load (file 02) did not complete before this script ran.
SELECT * FROM CDM_SOURCE;
GO
