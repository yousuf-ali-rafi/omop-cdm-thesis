/**********************************************************************************************
  FILE 03 — POPULATE CDM_SOURCE                                       omop_2
  --------------------------------------------------------------------------------------------
  See omop_1_healthcare/03_cdm_source_omop_1.sql for the full explanation. Idempotent and
  self-computing (looks up the CDM v5.4 concept_id and loaded vocabulary_version dynamically).

  Run AFTER: 01_ddl_omop_2.sql and 02_load_vocabulary_omop_2.sql.
**********************************************************************************************/
USE omop_2;
GO

INSERT INTO CDM_SOURCE (
    cdm_source_name, cdm_source_abbreviation, cdm_holder,
    source_description, source_documentation_reference, cdm_etl_reference,
    source_release_date, cdm_release_date,
    cdm_version, cdm_version_concept_id, vocabulary_version
)
SELECT
    'Synthea Synthetic Patients (omop_2)', 'OMOP2-2026', 'Md Yousuf Ali Rafi - Thesis',
    'Synthea synthetic patient generator CSV export converted to OMOP CDM 5.4',
    NULL, 'Custom T-SQL ETL (2_etl_sql/omop_2_synthea)',
    '2026-09-17', CAST(GETDATE() AS date),
    '5.4',
    (SELECT TOP 1 concept_id FROM CONCEPT WHERE vocabulary_id = 'CDM' AND concept_name LIKE '%5.4%'),
    (SELECT TOP 1 vocabulary_version FROM VOCABULARY WHERE vocabulary_id = 'None')
WHERE NOT EXISTS (SELECT 1 FROM CDM_SOURCE);
GO

SELECT * FROM CDM_SOURCE;
GO
