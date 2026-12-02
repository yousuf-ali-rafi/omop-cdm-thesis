/**********************************************************************************************
  FILE 03 — POPULATE CDM_SOURCE                                       omop_3
  --------------------------------------------------------------------------------------------
  See omop_1_healthcare/03_cdm_source_omop_1.sql for the full explanation. Idempotent and
  self-computing (looks up the CDM v5.4 concept_id and loaded vocabulary_version dynamically).

  Run AFTER: 01_ddl_omop_3.sql and 02_load_vocabulary_omop_3.sql.
**********************************************************************************************/
USE omop_3;
GO

INSERT INTO CDM_SOURCE (
    cdm_source_name, cdm_source_abbreviation, cdm_holder,
    source_description, source_documentation_reference, cdm_etl_reference,
    source_release_date, cdm_release_date,
    cdm_version, cdm_version_concept_id, vocabulary_version
)
SELECT
    'Lithuanian Gov Health Data (omop_3)', 'OMOP3-2026', 'Md Yousuf Ali Rafi - Thesis',
    'Lithuanian kidney-biopsy registry, hospital ratings, and discount-card usage logs converted to OMOP CDM 5.4',
    NULL, 'Custom T-SQL ETL (2_etl_sql/omop_3_gov_health)',
    '2026-09-17', CAST(GETDATE() AS date),
    '5.4',
    (SELECT TOP 1 concept_id FROM CONCEPT WHERE vocabulary_id = 'CDM' AND concept_name LIKE '%5.4%'),
    (SELECT TOP 1 vocabulary_version FROM VOCABULARY WHERE vocabulary_id = 'None')
WHERE NOT EXISTS (SELECT 1 FROM CDM_SOURCE);
GO

SELECT * FROM CDM_SOURCE;
GO
