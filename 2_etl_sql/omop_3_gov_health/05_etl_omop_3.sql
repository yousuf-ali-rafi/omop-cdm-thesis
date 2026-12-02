/*============================================================================
  omop_3  -  ETL: staged gov-health data -> OMOP CDM 5.4
  ----------------------------------------------------------------------------
  Reads stg_biopsy, stg_cardusage and stg_hospitals from 04_stage_omop_3.sql.

  Rules
    - Empty strings become NULL before every date conversion
      (TRY_CONVERT(date, N'', 10) returns 1900-01-01).
    - Two-digit years: style 10 maps yy 00-49 to 2000-2049. A birth date after
      the person's first biopsy (or after today) is moved back 100 years.
    - Kidney biopsy = 4217034 (SNOMED 7246002, Procedure domain). The seed map
      checks standard status and domain of every concept id.
    - DEATH only for rows with a recorded death date; the ICD-10 cause code is
      mapped through 'Maps to' (cause_concept_id).
    - Card users get an OBSERVATION_PERIOD (first..last card-usage event).
    - CONDITION_ERA uses the 30-day persistence window.
    - text -> *_source_value, standard concept -> *_concept_id, unmapped -> 0.
  Re-runnable: deletes what it reloads, child tables first.
============================================================================*/
USE omop_3;
GO
SET NOCOUNT ON;

DELETE FROM CONDITION_ERA; DELETE FROM DRUG_ERA; DELETE FROM OBSERVATION; DELETE FROM MEASUREMENT;
DELETE FROM PROCEDURE_OCCURRENCE; DELETE FROM CONDITION_OCCURRENCE;
DELETE FROM DRUG_EXPOSURE; DELETE FROM VISIT_OCCURRENCE;
DELETE FROM OBSERVATION_PERIOD; DELETE FROM DEATH; DELETE FROM PERSON;
DELETE FROM PROVIDER; DELETE FROM CARE_SITE; DELETE FROM LOCATION;
GO

/*---------------------------------------------------------------------------
  Seed map with expected domain. An id that is not standard, or not in
  the expected domain, is degraded to 0 and reported.
---------------------------------------------------------------------------*/
IF OBJECT_ID('dbo.gov_concept') IS NOT NULL DROP TABLE dbo.gov_concept;
CREATE TABLE dbo.gov_concept (tag VARCHAR(30) PRIMARY KEY, concept_id INT,
                              expected_domain VARCHAR(20), note NVARCHAR(120));
GO
INSERT INTO dbo.gov_concept VALUES
 ('DIABETES',       201820, 'Condition', N'Diabetes mellitus (SNOMED 73211009)'),
 ('HYPERTENSION',   316866, 'Condition', N'Hypertensive disorder (SNOMED 38341003)'),
 ('KIDNEY_DISEASE', 4030518,'Condition', N'Renal impairment (SNOMED 236423003)'),
 ('KIDNEY_BIOPSY',  4217034,'Procedure', N'Kidney biopsy (SNOMED 7246002)');

UPDATE g SET g.concept_id = 0
FROM dbo.gov_concept g
LEFT JOIN CONCEPT c ON c.concept_id = g.concept_id AND c.standard_concept = 'S'
                   AND c.domain_id = g.expected_domain
WHERE g.concept_id <> 0 AND c.concept_id IS NULL;

SELECT g.tag, g.concept_id, c.concept_name, c.domain_id, c.standard_concept
FROM dbo.gov_concept g LEFT JOIN CONCEPT c ON c.concept_id = g.concept_id;
GO

/*---------------------------------------------------------------------------
  One cleaned, typed row per biopsy record. All later steps read
  from this table, so every date rule is written once.
---------------------------------------------------------------------------*/
IF OBJECT_ID('dbo.stg_biopsy_clean') IS NOT NULL DROP TABLE dbo.stg_biopsy_clean;
SELECT b.rec_no, b.person_id, b.person_key, b.lytis,
       b.biopsijos_kategorija, b.cukr_diabet, b.arter_hipert,
       NULLIF(LTRIM(RTRIM(b.mirties_priez)), N'') AS cause_code,
       d.biop, d.diag, d.death, d.birth_raw
INTO dbo.stg_biopsy_clean
FROM dbo.stg_biopsy b
CROSS APPLY (SELECT
   NULLIF(LTRIM(RTRIM(b.biopsijos_data)),       N'') AS biop_s,
   NULLIF(LTRIM(RTRIM(b.pirma_inkst_lig_diag)), N'') AS diag_s,
   NULLIF(LTRIM(RTRIM(b.mirties_data)),         N'') AS death_s,
   NULLIF(LTRIM(RTRIM(b.gimimo_data)),          N'') AS birth_s) s
CROSS APPLY (SELECT
   COALESCE(TRY_CONVERT(date,s.biop_s,10),  TRY_CONVERT(date,s.biop_s,101),  TRY_CONVERT(date,s.biop_s,103))  AS biop,
   COALESCE(TRY_CONVERT(date,s.diag_s,10),  TRY_CONVERT(date,s.diag_s,101),  TRY_CONVERT(date,s.diag_s,103))  AS diag,
   COALESCE(TRY_CONVERT(date,s.death_s,10), TRY_CONVERT(date,s.death_s,101), TRY_CONVERT(date,s.death_s,103)) AS death,
   COALESCE(TRY_CONVERT(date,s.birth_s,10), TRY_CONVERT(date,s.birth_s,101), TRY_CONVERT(date,s.birth_s,103)) AS birth_raw) d;

-- the same person's first biopsy is the reference date for the century pivot
IF OBJECT_ID('dbo.stg_biopsy_person') IS NOT NULL DROP TABLE dbo.stg_biopsy_person;
SELECT person_id,
       MIN(person_key) AS person_key, MIN(lytis) AS lytis,
       MIN(birth_raw)  AS birth_raw,
       MIN(biop)       AS first_biopsy,
       CASE WHEN MIN(birth_raw) > COALESCE(MIN(biop), CAST(GETDATE() AS date))
            THEN DATEADD(year, -100, MIN(birth_raw)) ELSE MIN(birth_raw) END AS birth_date,
       CASE WHEN MIN(birth_raw) > COALESCE(MIN(biop), CAST(GETDATE() AS date))
            THEN 1 ELSE 0 END AS pivot_corrected
INTO dbo.stg_biopsy_person
FROM dbo.stg_biopsy_clean
GROUP BY person_id;

SELECT COUNT(*) AS biopsy_persons, SUM(pivot_corrected) AS births_moved_back_100y
FROM dbo.stg_biopsy_person;
GO

/* ===================== A) InkstoBiopsija -> clinical tables ============== */
INSERT INTO PERSON
    (person_id, gender_concept_id, year_of_birth, month_of_birth, day_of_birth, birth_datetime,
     race_concept_id, ethnicity_concept_id, person_source_value, gender_source_value)
SELECT p.person_id,
       CASE LOWER(p.lytis) WHEN 'vyras' THEN 8507 WHEN 'moteris' THEN 8532 ELSE 0 END,
       COALESCE(YEAR(p.birth_date), 1900),
       MONTH(p.birth_date), NULL,                 -- source has month precision only (day is always 01)
       CAST(p.birth_date AS datetime),
       0, 0, p.person_key, p.lytis
FROM dbo.stg_biopsy_person p;
GO

INSERT INTO VISIT_OCCURRENCE
    (visit_occurrence_id, person_id, visit_concept_id, visit_start_date, visit_end_date,
     visit_type_concept_id, visit_source_value)
SELECT c.rec_no, c.person_id, 9202, c.biop, c.biop, 32879,      -- 32879 = Registry
       LEFT(c.biopsijos_kategorija,50)
FROM dbo.stg_biopsy_clean c
WHERE c.biop IS NOT NULL;
GO

INSERT INTO PROCEDURE_OCCURRENCE
    (procedure_occurrence_id, person_id, procedure_concept_id, procedure_date,
     procedure_type_concept_id, visit_occurrence_id, procedure_source_value)
SELECT c.rec_no, c.person_id,
       (SELECT concept_id FROM dbo.gov_concept WHERE tag='KIDNEY_BIOPSY'),
       c.biop, 32879, c.rec_no, LEFT(c.biopsijos_kategorija,50)
FROM dbo.stg_biopsy_clean c
WHERE c.biop IS NOT NULL;
GO

INSERT INTO CONDITION_OCCURRENCE
    (condition_occurrence_id, person_id, condition_concept_id, condition_start_date,
     condition_type_concept_id, visit_occurrence_id, condition_source_value)
SELECT ROW_NUMBER() OVER (ORDER BY x.person_id, x.tag, x.rec_no), x.person_id, x.concept_id,
       x.start_date, 32879, x.visit_id, x.src
FROM (
    SELECT c.person_id, c.rec_no, 'DIABETES' tag, g.concept_id, c.biop start_date,
           CASE WHEN c.biop IS NOT NULL THEN c.rec_no END visit_id, 'cukr_diabet=TRUE' src
    FROM dbo.stg_biopsy_clean c JOIN dbo.gov_concept g ON g.tag='DIABETES'
    WHERE UPPER(c.cukr_diabet)='TRUE'
    UNION ALL
    SELECT c.person_id, c.rec_no, 'HYPERTENSION', g.concept_id, c.biop,
           CASE WHEN c.biop IS NOT NULL THEN c.rec_no END, 'arter_hipert=TRUE'
    FROM dbo.stg_biopsy_clean c JOIN dbo.gov_concept g ON g.tag='HYPERTENSION'
    WHERE UPPER(c.arter_hipert)='TRUE'
    UNION ALL
    -- kidney disease only where a first-diagnosis date exists (empty -> no record)
    SELECT c.person_id, c.rec_no, 'KIDNEY_DISEASE', g.concept_id, c.diag, NULL, 'pirma_inkst_lig_diag'
    FROM dbo.stg_biopsy_clean c JOIN dbo.gov_concept g ON g.tag='KIDNEY_DISEASE'
    WHERE c.diag IS NOT NULL
) x
WHERE x.start_date IS NOT NULL;
GO

-- one DEATH per person with a recorded date; ICD-10 cause -> standard concept.
-- The few distinct cause codes are mapped once into a small table first (set-based, fast).
IF OBJECT_ID('dbo.gov_cause_map') IS NOT NULL DROP TABLE dbo.gov_cause_map;
SELECT x.cause_code, x.source_concept_id, x.target_concept_id
INTO dbo.gov_cause_map
FROM (
    SELECT cc.cause_code, sc.concept_id AS source_concept_id, cr.concept_id_2 AS target_concept_id,
           ROW_NUMBER() OVER (PARTITION BY cc.cause_code
                              ORDER BY CASE sc.vocabulary_id WHEN 'ICD10' THEN 0 ELSE 1 END, cr.concept_id_2) rn
    FROM (SELECT DISTINCT cause_code FROM dbo.stg_biopsy_clean WHERE cause_code IS NOT NULL) cc
    JOIN CONCEPT sc ON sc.concept_code = cc.cause_code AND sc.vocabulary_id IN ('ICD10','ICD10CM')
    JOIN CONCEPT_RELATIONSHIP cr ON cr.concept_id_1 = sc.concept_id
         AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL
    JOIN CONCEPT tc ON tc.concept_id = cr.concept_id_2 AND tc.standard_concept = 'S'
         AND tc.domain_id = 'Condition'
) x WHERE x.rn = 1;
GO

INSERT INTO DEATH (person_id, death_date, death_datetime, death_type_concept_id,
                   cause_concept_id, cause_source_value, cause_source_concept_id)
SELECT d.person_id, d.death, CAST(d.death AS datetime), 32879,
       COALESCE(m.target_concept_id, 0), d.cause_code, COALESCE(m.source_concept_id, 0)
FROM (SELECT person_id, MIN(death) death, MIN(cause_code) cause_code
      FROM dbo.stg_biopsy_clean WHERE death IS NOT NULL GROUP BY person_id) d
LEFT JOIN dbo.gov_cause_map m ON m.cause_code = d.cause_code;
GO

/* ===================== B) hospitals -> LOCATION + CARE_SITE ============== */
INSERT INTO LOCATION (location_id, city, state, location_source_value)
SELECT h.location_id, h.facility_city, LEFT(h.facility_state,2), LEFT(h.facility_name,50)
FROM dbo.stg_hospitals h;

INSERT INTO CARE_SITE
    (care_site_id, care_site_name, place_of_service_concept_id, location_id,
     care_site_source_value, place_of_service_source_value)
SELECT h.care_site_id, h.facility_name, 8717, h.location_id,
       LEFT(h.facility_name,50), h.facility_type
FROM dbo.stg_hospitals h;
GO

/* ===================== C) Panaudojimas -> PERSON + OBSERVATION ========== */
INSERT INTO PERSON
    (person_id, gender_concept_id, year_of_birth, race_concept_id, ethnicity_concept_id,
     person_source_value, gender_source_value)
SELECT t.person_id,
       CASE LOWER(MIN(t.lytis)) WHEN 'vyras' THEN 8507 WHEN 'moteris' THEN 8532 ELSE 0 END,
       COALESCE(MIN(t.birth_year), 1980),
       0, 0, MIN(t.asmens_kodas), MIN(t.lytis)
FROM (
    SELECT c.person_id,
           c.naudotojo_lytis            AS lytis,
           c.naudotojo_asmens_kodas     AS asmens_kodas,
           YEAR(TRY_CONVERT(datetime, NULLIF(c.panaudojimo_laikas, N''), 126))
             - CASE WHEN amz.b LIKE '[0-9]%-%[0-9]'
                    THEN (TRY_CAST(LEFT(amz.b, CHARINDEX('-',amz.b)-1) AS INT)
                        + TRY_CAST(SUBSTRING(amz.b, CHARINDEX('-',amz.b)+1, 10) AS INT)) / 2
                    ELSE 40 END         AS birth_year
    FROM dbo.stg_cardusage c
    CROSS APPLY (SELECT CASE WHEN c.vda_amziaus_grupe = '19-Oct' THEN '10-19'
                             ELSE c.vda_amziaus_grupe END) amz(b)
) t
GROUP BY t.person_id;
GO

INSERT INTO OBSERVATION
    (observation_id, person_id, observation_concept_id, observation_date,
     observation_type_concept_id, value_as_string, observation_source_value)
SELECT c.event_no, c.person_id, 0,
       TRY_CONVERT(date, NULLIF(c.panaudojimo_laikas, N''), 126), 32879,
       LEFT(c.imones_pavadinimas,60), 'card_usage'
FROM dbo.stg_cardusage c
WHERE TRY_CONVERT(date, NULLIF(c.panaudojimo_laikas, N''), 126) IS NOT NULL;
GO

/* ===================== D) OBSERVATION_PERIOD for everyone ======= */
INSERT INTO OBSERVATION_PERIOD
    (observation_period_id, person_id, observation_period_start_date,
     observation_period_end_date, period_type_concept_id)
SELECT ROW_NUMBER() OVER (ORDER BY e.person_id), e.person_id, MIN(e.d), MAX(e.d), 32879
FROM (
    SELECT person_id, biop  AS d FROM dbo.stg_biopsy_clean WHERE biop  IS NOT NULL
    UNION ALL SELECT person_id, diag  FROM dbo.stg_biopsy_clean WHERE diag  IS NOT NULL
    UNION ALL SELECT person_id, death FROM dbo.stg_biopsy_clean WHERE death IS NOT NULL
    UNION ALL SELECT person_id, observation_date FROM OBSERVATION
) e
GROUP BY e.person_id;
GO

/* ===================== E) CONDITION_ERA (30-day persistence) ========= */
;WITH ce AS (
    SELECT person_id, condition_concept_id,
           condition_start_date AS s,
           COALESCE(condition_end_date, condition_start_date) AS e
    FROM CONDITION_OCCURRENCE WHERE condition_concept_id <> 0
), o AS (
    SELECT *, MAX(DATEADD(day, 30, e)) OVER (PARTITION BY person_id, condition_concept_id
              ORDER BY s, e ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS prev_end
    FROM ce
), g AS (
    SELECT *, SUM(CASE WHEN prev_end IS NULL OR s > prev_end THEN 1 ELSE 0 END)
              OVER (PARTITION BY person_id, condition_concept_id ORDER BY s, e ROWS UNBOUNDED PRECEDING) AS grp
    FROM o
)
INSERT INTO CONDITION_ERA (condition_era_id, person_id, condition_concept_id,
                           condition_era_start_date, condition_era_end_date, condition_occurrence_count)
SELECT ROW_NUMBER() OVER (ORDER BY person_id, condition_concept_id, MIN(s)),
       person_id, condition_concept_id, MIN(s), MAX(e), COUNT(*)
FROM g GROUP BY person_id, condition_concept_id, grp;
GO

UPDATE CDM_SOURCE SET cdm_etl_reference = '05_etl_omop_3.sql',
                      cdm_release_date = CAST(GETDATE() AS date);
GO
PRINT 'omop_3: ETL complete.';
GO
