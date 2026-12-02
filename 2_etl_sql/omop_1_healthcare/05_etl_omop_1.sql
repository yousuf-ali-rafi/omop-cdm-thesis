/*============================================================================
  omop_1  -  ETL: staged healthcare_dataset_clean.csv -> OMOP CDM 5.4
  ----------------------------------------------------------------------------
  Reads dbo.stg_healthcare and dbo.src_to_concept from 04_stage_omop_1.sql.

  Rules
    - 534 rows of the Kaggle file are exact duplicates and are removed
      (55,500 -> 54,966 admissions).
    - The file has no patient id. A person is one (name, sex, blood type)
      group, split wherever the implied birth year (admission year - age)
      jumps by more than 1.
    - year_of_birth = YEAR(date_of_admission) - age.
    - Emergency and Urgent admissions have a median stay of 16 nights, so they
      are loaded as 262 "Emergency Room and Inpatient Visit".
    - DRUG_ERA (RxNorm ingredients) and CONDITION_ERA use the OHDSI 30-day
      persistence window.
    - text -> *_source_value, standard concept -> *_concept_id, unmapped -> 0.
  Re-runnable: deletes what it reloads, child tables first.
============================================================================*/
USE omop_1;
GO
SET NOCOUNT ON;

DELETE FROM CONDITION_ERA;
DELETE FROM DRUG_ERA;
DELETE FROM DRUG_EXPOSURE;
DELETE FROM CONDITION_OCCURRENCE;
DELETE FROM VISIT_OCCURRENCE;
DELETE FROM OBSERVATION_PERIOD;
DELETE FROM DEATH;
DELETE FROM PERSON;
GO

/*---------------------------------------------------------------------------
  de-duplicated, typed admissions with a person key
---------------------------------------------------------------------------*/
IF OBJECT_ID('dbo.stg_healthcare_clean') IS NOT NULL DROP TABLE dbo.stg_healthcare_clean;
;WITH d AS (            -- exact duplicates removed
    SELECT DISTINCT name, age, gender, blood_type, medical_condition, date_of_admission, doctor,
           hospital, insurance_provider, billing_amount, room_number, admission_type,
           discharge_date, medication, test_results
    FROM dbo.stg_healthcare
), t AS (
    SELECT d.*, LOWER(d.name) AS name_key,
           TRY_CONVERT(date, d.date_of_admission) AS adm_date,
           TRY_CONVERT(date, d.discharge_date)    AS dis_date,
           YEAR(TRY_CONVERT(date, d.date_of_admission)) - TRY_CAST(d.age AS INT) AS implied_yob
    FROM d
), w AS (               -- gaps-and-islands on implied birth year
    SELECT t.*, CASE WHEN implied_yob - LAG(implied_yob) OVER (PARTITION BY name_key, gender, blood_type
                                                               ORDER BY implied_yob) > 1
                     THEN 1 ELSE 0 END AS new_person
    FROM t
), i AS (
    SELECT w.*, SUM(new_person) OVER (PARTITION BY name_key, gender, blood_type ORDER BY implied_yob
                                      ROWS UNBOUNDED PRECEDING) AS island
    FROM w
)
SELECT DENSE_RANK() OVER (ORDER BY name_key, gender, blood_type, island)         AS person_id,
       ROW_NUMBER() OVER (ORDER BY name_key, adm_date, hospital, medical_condition, medication) AS row_id,
       i.*
INTO dbo.stg_healthcare_clean
FROM i;

SELECT COUNT(*) AS admissions_after_dedup, COUNT(DISTINCT person_id) AS persons
FROM dbo.stg_healthcare_clean;
GO

INSERT INTO PERSON
    (person_id, gender_concept_id, year_of_birth, race_concept_id,
     ethnicity_concept_id, person_source_value, gender_source_value)
SELECT s.person_id,
       CASE MIN(s.gender) WHEN 'Male' THEN 8507 WHEN 'Female' THEN 8532 ELSE 0 END,
       MIN(s.implied_yob),
       0, 0,
       MIN(s.name), MIN(s.gender)
FROM dbo.stg_healthcare_clean s
GROUP BY s.person_id;
GO

INSERT INTO OBSERVATION_PERIOD
    (observation_period_id, person_id, observation_period_start_date,
     observation_period_end_date, period_type_concept_id)
SELECT s.person_id, s.person_id, MIN(s.adm_date), MAX(COALESCE(s.dis_date, s.adm_date)), 32817
FROM dbo.stg_healthcare_clean s
GROUP BY s.person_id;
GO

INSERT INTO VISIT_OCCURRENCE
    (visit_occurrence_id, person_id, visit_concept_id, visit_start_date,
     visit_end_date, visit_type_concept_id, visit_source_value)
SELECT s.row_id, s.person_id,
       CASE s.admission_type
            WHEN 'Emergency' THEN 262        -- Emergency Room and Inpatient Visit
            WHEN 'Urgent'    THEN 262
            WHEN 'Elective'  THEN 9201       -- Inpatient Visit
            ELSE 9201 END,
       s.adm_date, COALESCE(s.dis_date, s.adm_date), 32817, s.admission_type
FROM dbo.stg_healthcare_clean s;
GO

INSERT INTO CONDITION_OCCURRENCE
    (condition_occurrence_id, person_id, condition_concept_id, condition_start_date,
     condition_end_date, condition_type_concept_id, visit_occurrence_id, condition_source_value)
SELECT s.row_id, s.person_id, COALESCE(m.target_concept_id, 0),
       s.adm_date, s.dis_date, 32817, s.row_id, s.medical_condition
FROM dbo.stg_healthcare_clean s
LEFT JOIN dbo.src_to_concept m ON m.source_domain = 'Condition' AND m.source_value = s.medical_condition;
GO

INSERT INTO DRUG_EXPOSURE
    (drug_exposure_id, person_id, drug_concept_id, drug_exposure_start_date,
     drug_exposure_end_date, drug_type_concept_id, visit_occurrence_id, drug_source_value)
SELECT s.row_id, s.person_id, COALESCE(m.target_concept_id, 0),
       s.adm_date, COALESCE(s.dis_date, s.adm_date), 32817, s.row_id, s.medication
FROM dbo.stg_healthcare_clean s
LEFT JOIN dbo.src_to_concept m ON m.source_domain = 'Drug' AND m.source_value = s.medication;
GO

/*---------------------------------------------------------------------------
  eras with the standard 30-day persistence window
---------------------------------------------------------------------------*/
;WITH de AS (
    SELECT d.person_id, c.concept_id AS ingredient_concept_id,
           d.drug_exposure_start_date AS s, COALESCE(d.drug_exposure_end_date, d.drug_exposure_start_date) AS e
    FROM DRUG_EXPOSURE d
    JOIN CONCEPT_ANCESTOR ca ON ca.descendant_concept_id = d.drug_concept_id
    JOIN CONCEPT c ON c.concept_id = ca.ancestor_concept_id AND c.concept_class_id = 'Ingredient'
                  AND c.vocabulary_id IN ('RxNorm','RxNorm Extension') AND c.standard_concept = 'S'
    WHERE d.drug_concept_id <> 0
), o AS (
    SELECT *, MAX(DATEADD(day, 30, e)) OVER (PARTITION BY person_id, ingredient_concept_id
              ORDER BY s, e ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS prev_end
    FROM de
), g AS (
    SELECT *, SUM(CASE WHEN prev_end IS NULL OR s > prev_end THEN 1 ELSE 0 END)
              OVER (PARTITION BY person_id, ingredient_concept_id ORDER BY s, e ROWS UNBOUNDED PRECEDING) AS grp
    FROM o
), era AS (
    SELECT person_id, ingredient_concept_id, MIN(s) AS s, MAX(e) AS e, COUNT(*) AS n,
           SUM(DATEDIFF(day, s, e)) AS exposed_days
    FROM g GROUP BY person_id, ingredient_concept_id, grp
)
INSERT INTO DRUG_ERA (drug_era_id, person_id, drug_concept_id, drug_era_start_date,
                      drug_era_end_date, drug_exposure_count, gap_days)
SELECT ROW_NUMBER() OVER (ORDER BY person_id, ingredient_concept_id, s),
       person_id, ingredient_concept_id, s, e, n,
       CASE WHEN DATEDIFF(day, s, e) - exposed_days > 0 THEN DATEDIFF(day, s, e) - exposed_days ELSE 0 END
FROM era;
GO

;WITH ce AS (
    SELECT person_id, condition_concept_id, condition_start_date AS s,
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

UPDATE CDM_SOURCE SET cdm_etl_reference = '05_etl_omop_1.sql',
                      cdm_release_date = CAST(GETDATE() AS date);
GO
PRINT 'omop_1: ETL complete.';
GO
