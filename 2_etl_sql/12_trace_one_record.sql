/*============================================================================
  Trace one record from the source file to the OMOP CDM (read-only).
  Run each part in SSMS with Results to Grid. Every result has a "step" column.

  Part A  omop_1: free text  -> curated map       -> CDM tables
  Part B  omop_2: code        -> vocabulary 'Maps to' and domain -> CDM table of that domain
  Part C  all three databases: one concept, the vocabulary hierarchy, one query
  Run after the ETL and before 11_split_staging_tables.sql (the staging tables are needed).
============================================================================*/

/*=============================== PART A: omop_1 =============================*/
USE omop_1;
-- the cleaned staging table is dbo.stg_healthcare_clean (built by 05_etl_omop_1.sql);
-- databases built before the scripts were renamed have it as dbo.stg_healthcare_v2
IF OBJECT_ID('tempdb..##trace_clean') IS NOT NULL DROP TABLE ##trace_clean;
DECLARE @sql NVARCHAR(200) = N'SELECT * INTO ##trace_clean FROM ' +
  CASE WHEN OBJECT_ID('dbo.stg_healthcare_clean') IS NOT NULL THEN N'dbo.stg_healthcare_clean' ELSE N'dbo.stg_healthcare_v2' END;
EXEC (@sql);
DECLARE @row INT = (SELECT TOP 1 row_id FROM ##trace_clean
                    WHERE medical_condition = N'Diabetes' AND medication = N'Lipitor' ORDER BY row_id);
DECLARE @pid INT = (SELECT person_id FROM ##trace_clean WHERE row_id = @row);

-- A1 the row as it is in the CSV file (all text)
SELECT 'A1 source row (CSV)' AS step, s.*
FROM dbo.stg_healthcare s
JOIN ##trace_clean c ON c.name = s.name AND c.date_of_admission = s.date_of_admission
 AND c.medical_condition = s.medical_condition AND c.medication = s.medication
WHERE c.row_id = @row;

-- A2 after cleaning: duplicates removed, dates typed, person key and birth year derived
SELECT 'A2 cleaned staging row' AS step, row_id, person_id, name, gender, age, adm_date, dis_date,
       implied_yob, admission_type, medical_condition, medication
FROM ##trace_clean WHERE row_id = @row;

-- A3 the curated map: free text -> standard concept, checked against the vocabulary
SELECT 'A3 source-to-concept map' AS step, m.source_domain, m.source_value, m.target_concept_id,
       c.concept_name, c.vocabulary_id, c.domain_id, c.concept_class_id, c.standard_concept
FROM dbo.src_to_concept m JOIN dbo.concept c ON c.concept_id = m.target_concept_id
WHERE m.source_value IN (N'Diabetes', N'Lipitor');

-- A4 the CDM rows created from this one source row
SELECT 'A4 PERSON' AS step, p.person_id, p.gender_concept_id, g.concept_name AS gender,
       p.year_of_birth, p.gender_source_value
FROM dbo.person p JOIN dbo.concept g ON g.concept_id = p.gender_concept_id WHERE p.person_id = @pid;

SELECT 'A4 VISIT_OCCURRENCE' AS step, v.visit_occurrence_id, v.visit_concept_id, c.concept_name,
       v.visit_start_date, v.visit_end_date, v.visit_source_value
FROM dbo.visit_occurrence v JOIN dbo.concept c ON c.concept_id = v.visit_concept_id WHERE v.visit_occurrence_id = @row;

SELECT 'A4 CONDITION_OCCURRENCE' AS step, co.condition_occurrence_id, co.condition_source_value,
       co.condition_concept_id, c.concept_name, c.vocabulary_id, co.condition_start_date
FROM dbo.condition_occurrence co JOIN dbo.concept c ON c.concept_id = co.condition_concept_id
WHERE co.condition_occurrence_id = @row;

SELECT 'A4 DRUG_EXPOSURE' AS step, d.drug_exposure_id, d.drug_source_value,
       d.drug_concept_id, c.concept_name, c.vocabulary_id, d.drug_exposure_start_date
FROM dbo.drug_exposure d JOIN dbo.concept c ON c.concept_id = d.drug_concept_id
WHERE d.drug_exposure_id = @row;

-- A5 derived tables: the same person in OBSERVATION_PERIOD and DRUG_ERA
SELECT 'A5 OBSERVATION_PERIOD' AS step, * FROM dbo.observation_period WHERE person_id = @pid;
SELECT 'A5 DRUG_ERA' AS step, de.*, c.concept_name AS ingredient
FROM dbo.drug_era de JOIN dbo.concept c ON c.concept_id = de.drug_concept_id WHERE de.person_id = @pid;
DROP TABLE ##trace_clean;
GO

/*=============================== PART B: omop_2 =============================*/
USE omop_2;
-- one patient with type 2 diabetes (SNOMED 44054006); falls back to the first patient
DECLARE @guid NVARCHAR(64) = COALESCE(
  (SELECT TOP 1 PATIENT FROM dbo.s_conditions WHERE CODE = N'44054006' ORDER BY PATIENT),
  (SELECT TOP 1 Id FROM dbo.s_patients ORDER BY Id));
DECLARE @pid INT = (SELECT person_id FROM dbo.map_person WHERE guid = @guid);

-- B1 raw Synthea condition rows of this patient (codes, not text)
SELECT 'B1 source rows (conditions.csv)' AS step, START_, STOP_, SYSTEM_, CODE, DESCRIPTION
FROM dbo.s_conditions WHERE PATIENT = @guid ORDER BY START_;

-- B2 vocabulary: source concept -> 'Maps to' -> standard concept, and its DOMAIN
SELECT DISTINCT 'B2 vocabulary lookup' AS step, s.CODE, sc.concept_name AS source_concept, sc.standard_concept AS src_std,
       x.target_concept_id, tc.concept_name AS standard_concept, tc.domain_id AS goes_to_domain
FROM dbo.s_conditions s
JOIN dbo.code_to_standard x ON x.vocabulary_id = 'SNOMED' AND x.concept_code = s.CODE
JOIN dbo.concept sc ON sc.concept_id = x.source_concept_id
LEFT JOIN dbo.concept tc ON tc.concept_id = x.target_concept_id
WHERE s.PATIENT = @guid;

-- B3 where each code landed: the CDM table is chosen by the domain of the standard concept
SELECT 'B3 CONDITION_OCCURRENCE' AS step, condition_source_value AS source_code, condition_concept_id AS concept_id, c.concept_name, condition_start_date AS event_date
FROM dbo.condition_occurrence co JOIN dbo.concept c ON c.concept_id = co.condition_concept_id WHERE co.person_id = @pid
UNION ALL
SELECT 'B3 OBSERVATION', observation_source_value, observation_concept_id, c.concept_name, observation_date
FROM dbo.observation o JOIN dbo.concept c ON c.concept_id = o.observation_concept_id
WHERE o.person_id = @pid AND o.observation_source_value IN (SELECT CODE FROM dbo.s_conditions WHERE PATIENT = @guid)
UNION ALL
SELECT 'B3 PROCEDURE_OCCURRENCE', procedure_source_value, procedure_concept_id, c.concept_name, procedure_date
FROM dbo.procedure_occurrence pr JOIN dbo.concept c ON c.concept_id = pr.procedure_concept_id
WHERE pr.person_id = @pid AND pr.procedure_source_value IN (SELECT CODE FROM dbo.s_conditions WHERE PATIENT = @guid)
ORDER BY event_date;
GO

/*=========================== PART C: all databases ==========================*/
-- C1 the vocabulary hierarchy: Hypertensive disorder (316866) and some of its descendants
SELECT TOP 15 'C1 CONCEPT_ANCESTOR' AS step, ca.descendant_concept_id, c.concept_name, ca.min_levels_of_separation
FROM omop_1.dbo.concept_ancestor ca JOIN omop_1.dbo.concept c ON c.concept_id = ca.descendant_concept_id
WHERE ca.ancestor_concept_id = 316866 ORDER BY ca.min_levels_of_separation, c.concept_name;

-- C2 one query, three sources: persons with any form of hypertension
SELECT 'C2 hypertension in all sources' AS step, 'omop_1' AS db, COUNT(DISTINCT co.person_id) AS persons
FROM omop_1.dbo.condition_occurrence co JOIN omop_1.dbo.concept_ancestor ca ON ca.descendant_concept_id = co.condition_concept_id
WHERE ca.ancestor_concept_id = 316866
UNION ALL
SELECT 'C2 hypertension in all sources', 'omop_2', COUNT(DISTINCT co.person_id)
FROM omop_2.dbo.condition_occurrence co JOIN omop_2.dbo.concept_ancestor ca ON ca.descendant_concept_id = co.condition_concept_id
WHERE ca.ancestor_concept_id = 316866
UNION ALL
SELECT 'C2 hypertension in all sources', 'omop_3', COUNT(DISTINCT co.person_id)
FROM omop_3.dbo.condition_occurrence co JOIN omop_3.dbo.concept_ancestor ca ON ca.descendant_concept_id = co.condition_concept_id
WHERE ca.ancestor_concept_id = 316866;
