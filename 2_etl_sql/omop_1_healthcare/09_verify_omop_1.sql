/*============================================================================
  VERIFY + CANONICAL OUTPUT  -  run against omop_1 or omop_2 (change USE).
  Proves the ETL is "OMOP-correct": every *_concept_id is a real STANDARD
  concept, and shows the output the right way - the CODE plus its name from
  CONCEPT (the text comes from a JOIN, it is NOT stored in the fact table).
============================================================================*/
USE omop_1;
GO

/*--- 1. CONCEPT-MAPPING HEALTH CHECK --------------------------------------
  How many rows fell through to concept_id = 0 (unmapped)?  Lower is better.
  0% is ideal; anything mapped to a real code should NOT appear here.        */
SELECT 'PERSON.gender'  AS column_checked,
       SUM(CASE WHEN gender_concept_id = 0 THEN 1 ELSE 0 END) AS unmapped,
       COUNT(*) AS total FROM PERSON
UNION ALL SELECT 'CONDITION', SUM(CASE WHEN condition_concept_id=0 THEN 1 ELSE 0 END), COUNT(*) FROM CONDITION_OCCURRENCE
UNION ALL SELECT 'DRUG',      SUM(CASE WHEN drug_concept_id=0 THEN 1 ELSE 0 END),      COUNT(*) FROM DRUG_EXPOSURE;
GO

/*--- 2. PROVE EVERY USED concept_id IS A REAL STANDARD CONCEPT -------------
  Any rows returned here = a concept_id that is NOT a valid standard concept
  in your vocabulary (a real ETL bug). Expect ZERO rows.                     */
SELECT DISTINCT f.gender_concept_id AS bad_concept_id, 'gender' AS where_used
FROM PERSON f
LEFT JOIN CONCEPT c ON c.concept_id = f.gender_concept_id
WHERE f.gender_concept_id <> 0
  AND (c.concept_id IS NULL OR c.standard_concept <> 'S');
GO

/*--- 3. CANONICAL "OMOP OUTPUT" -------------------------------------------
  THE point of your question: the table stores the CODE (gender_concept_id);
  the human label ('MALE'/'FEMALE') is produced by joining CONCEPT at query
  time. This is the correct OMOP way to "show male/female".                  */
SELECT
    p.person_id,
    p.gender_concept_id          AS gender_code,      -- the OMOP code number  (8507 / 8532)
    cg.concept_name              AS gender_name,      -- label via JOIN, NOT stored
    p.gender_source_value        AS gender_raw_text,  -- original source text
    p.year_of_birth
FROM PERSON p
LEFT JOIN CONCEPT cg ON cg.concept_id = p.gender_concept_id
ORDER BY p.person_id;
GO

/*--- 4. CONDITIONS shown the OMOP way (code + standard name) ---------------*/
SELECT TOP 50
    co.person_id,
    co.condition_concept_id      AS condition_code,
    cc.concept_name              AS condition_standard_name,
    co.condition_source_value    AS source_text,
    co.condition_start_date
FROM CONDITION_OCCURRENCE co
LEFT JOIN CONCEPT cc ON cc.concept_id = co.condition_concept_id
ORDER BY co.person_id, co.condition_start_date;
GO

/*--- 5. Gender distribution as proper OMOP codes ---------------------------*/
SELECT p.gender_concept_id AS gender_code, c.concept_name AS gender_name, COUNT(*) AS n
FROM PERSON p LEFT JOIN CONCEPT c ON c.concept_id = p.gender_concept_id
GROUP BY p.gender_concept_id, c.concept_name
ORDER BY n DESC;
GO
