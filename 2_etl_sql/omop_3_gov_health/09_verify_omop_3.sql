/*============================================================================
  omop_3  -  VERIFY + canonical OMOP output
============================================================================*/
USE omop_3;
GO

/*--- 1. row counts per table ----------------------------------------------*/
SELECT 'PERSON' t, COUNT(*) n FROM PERSON
UNION ALL SELECT 'CONDITION_OCCURRENCE', COUNT(*) FROM CONDITION_OCCURRENCE
UNION ALL SELECT 'PROCEDURE_OCCURRENCE', COUNT(*) FROM PROCEDURE_OCCURRENCE
UNION ALL SELECT 'VISIT_OCCURRENCE', COUNT(*) FROM VISIT_OCCURRENCE
UNION ALL SELECT 'DEATH', COUNT(*) FROM DEATH
UNION ALL SELECT 'CARE_SITE', COUNT(*) FROM CARE_SITE
UNION ALL SELECT 'OBSERVATION', COUNT(*) FROM OBSERVATION;
GO

/*--- 2. any concept_id that is NOT a real standard concept? (expect 0 rows) */
SELECT DISTINCT co.condition_concept_id AS bad_concept_id
FROM CONDITION_OCCURRENCE co
LEFT JOIN CONCEPT c ON c.concept_id = co.condition_concept_id
WHERE co.condition_concept_id <> 0 AND (c.concept_id IS NULL OR c.standard_concept <> 'S');
GO

/*--- 3. gender shown the OMOP way: stored code 8507/8532, name via JOIN -----*/
SELECT p.gender_concept_id AS gender_code, cg.concept_name AS gender_name,
       p.gender_source_value AS source_text, COUNT(*) AS n
FROM PERSON p LEFT JOIN CONCEPT cg ON cg.concept_id = p.gender_concept_id
GROUP BY p.gender_concept_id, cg.concept_name, p.gender_source_value
ORDER BY n DESC;
GO

/*--- 4. biopsy patients with their conditions (code + standard name) -------*/
SELECT TOP 50 p.person_id, p.gender_source_value,
       co.condition_concept_id AS code, cc.concept_name AS condition_name,
       co.condition_source_value AS source_text, co.condition_start_date
FROM PERSON p
JOIN CONDITION_OCCURRENCE co ON co.person_id = p.person_id
LEFT JOIN CONCEPT cc ON cc.concept_id = co.condition_concept_id
ORDER BY p.person_id;
GO
