/*============================================================================
  Queries for the thesis screenshots (read-only). Open in SSMS, select ONE
  section, press F5, take a screenshot of the result grid; it is saved in docs/figures/ssms/ under the
  file name in the section header. Results to Grid (Ctrl+D).
============================================================================*/

/*--- S1  rows_per_table.png : rows per CDM table, corrected build ---*/
SELECT t.cdm_table,
  CASE t.cdm_table WHEN 'PERSON' THEN (SELECT COUNT(*) FROM omop_1.dbo.person) WHEN 'OBSERVATION_PERIOD' THEN (SELECT COUNT(*) FROM omop_1.dbo.observation_period)
   WHEN 'VISIT_OCCURRENCE' THEN (SELECT COUNT(*) FROM omop_1.dbo.visit_occurrence) WHEN 'CONDITION_OCCURRENCE' THEN (SELECT COUNT(*) FROM omop_1.dbo.condition_occurrence)
   WHEN 'DRUG_EXPOSURE' THEN (SELECT COUNT(*) FROM omop_1.dbo.drug_exposure) WHEN 'PROCEDURE_OCCURRENCE' THEN (SELECT COUNT(*) FROM omop_1.dbo.procedure_occurrence)
   WHEN 'MEASUREMENT' THEN (SELECT COUNT(*) FROM omop_1.dbo.measurement) WHEN 'OBSERVATION' THEN (SELECT COUNT(*) FROM omop_1.dbo.observation)
   WHEN 'DEATH' THEN (SELECT COUNT(*) FROM omop_1.dbo.death) WHEN 'CONDITION_ERA' THEN (SELECT COUNT(*) FROM omop_1.dbo.condition_era)
   WHEN 'DRUG_ERA' THEN (SELECT COUNT(*) FROM omop_1.dbo.drug_era) END AS omop_1,
  CASE t.cdm_table WHEN 'PERSON' THEN (SELECT COUNT(*) FROM omop_2.dbo.person) WHEN 'OBSERVATION_PERIOD' THEN (SELECT COUNT(*) FROM omop_2.dbo.observation_period)
   WHEN 'VISIT_OCCURRENCE' THEN (SELECT COUNT(*) FROM omop_2.dbo.visit_occurrence) WHEN 'CONDITION_OCCURRENCE' THEN (SELECT COUNT(*) FROM omop_2.dbo.condition_occurrence)
   WHEN 'DRUG_EXPOSURE' THEN (SELECT COUNT(*) FROM omop_2.dbo.drug_exposure) WHEN 'PROCEDURE_OCCURRENCE' THEN (SELECT COUNT(*) FROM omop_2.dbo.procedure_occurrence)
   WHEN 'MEASUREMENT' THEN (SELECT COUNT(*) FROM omop_2.dbo.measurement) WHEN 'OBSERVATION' THEN (SELECT COUNT(*) FROM omop_2.dbo.observation)
   WHEN 'DEATH' THEN (SELECT COUNT(*) FROM omop_2.dbo.death) WHEN 'CONDITION_ERA' THEN (SELECT COUNT(*) FROM omop_2.dbo.condition_era)
   WHEN 'DRUG_ERA' THEN (SELECT COUNT(*) FROM omop_2.dbo.drug_era) END AS omop_2,
  CASE t.cdm_table WHEN 'PERSON' THEN (SELECT COUNT(*) FROM omop_3.dbo.person) WHEN 'OBSERVATION_PERIOD' THEN (SELECT COUNT(*) FROM omop_3.dbo.observation_period)
   WHEN 'VISIT_OCCURRENCE' THEN (SELECT COUNT(*) FROM omop_3.dbo.visit_occurrence) WHEN 'CONDITION_OCCURRENCE' THEN (SELECT COUNT(*) FROM omop_3.dbo.condition_occurrence)
   WHEN 'DRUG_EXPOSURE' THEN (SELECT COUNT(*) FROM omop_3.dbo.drug_exposure) WHEN 'PROCEDURE_OCCURRENCE' THEN (SELECT COUNT(*) FROM omop_3.dbo.procedure_occurrence)
   WHEN 'MEASUREMENT' THEN (SELECT COUNT(*) FROM omop_3.dbo.measurement) WHEN 'OBSERVATION' THEN (SELECT COUNT(*) FROM omop_3.dbo.observation)
   WHEN 'DEATH' THEN (SELECT COUNT(*) FROM omop_3.dbo.death) WHEN 'CONDITION_ERA' THEN (SELECT COUNT(*) FROM omop_3.dbo.condition_era)
   WHEN 'DRUG_ERA' THEN (SELECT COUNT(*) FROM omop_3.dbo.drug_era) END AS omop_3
FROM (VALUES (1,'PERSON'),(2,'OBSERVATION_PERIOD'),(3,'VISIT_OCCURRENCE'),(4,'CONDITION_OCCURRENCE'),(5,'DRUG_EXPOSURE'),
             (6,'PROCEDURE_OCCURRENCE'),(7,'MEASUREMENT'),(8,'OBSERVATION'),(9,'DEATH'),(10,'CONDITION_ERA'),(11,'DRUG_ERA')) t(n, cdm_table)
ORDER BY t.n;

/*--- S2  omop1_overlap.png : N1, overlapping multi-day visits in omop_1 ---*/
SELECT COUNT(DISTINCT a.visit_occurrence_id) AS visits_in_overlap, COUNT(DISTINCT a.person_id) AS persons
FROM omop_1.dbo.visit_occurrence a
JOIN omop_1.dbo.visit_occurrence b ON a.person_id = b.person_id AND a.visit_occurrence_id <> b.visit_occurrence_id
 AND a.visit_start_date < b.visit_end_date AND b.visit_start_date < a.visit_end_date
WHERE a.visit_end_date > a.visit_start_date AND b.visit_end_date > b.visit_start_date;

SELECT TOP 10 a.person_id, a.visit_occurrence_id AS visit_a, a.visit_start_date AS a_start, a.visit_end_date AS a_end,
       b.visit_occurrence_id AS visit_b, b.visit_start_date AS b_start, b.visit_end_date AS b_end, c.concept_name AS visit_type
FROM omop_1.dbo.visit_occurrence a
JOIN omop_1.dbo.visit_occurrence b ON a.person_id = b.person_id AND a.visit_occurrence_id < b.visit_occurrence_id
 AND a.visit_start_date < b.visit_end_date AND b.visit_start_date < a.visit_end_date
JOIN omop_1.dbo.concept c ON c.concept_id = a.visit_concept_id
WHERE a.visit_end_date > a.visit_start_date AND b.visit_end_date > b.visit_start_date
ORDER BY a.person_id, a.visit_occurrence_id;

/*--- S3  omop2_er_length.png : N6, emergency room visits longer than 2 days in omop_2 ---*/
SELECT v.person_id, v.visit_occurrence_id, v.visit_start_date, v.visit_end_date,
       DATEDIFF(day, v.visit_start_date, v.visit_end_date) AS days, c.concept_name AS visit_type, v.visit_source_value
FROM omop_2.dbo.visit_occurrence v JOIN omop_2.dbo.concept c ON c.concept_id = v.visit_concept_id
WHERE v.visit_concept_id = 9203 AND DATEDIFF(day, v.visit_start_date, v.visit_end_date) > 2
ORDER BY days DESC;

/*--- S4  omop2_missed_mapping.png : N4, Observation rows whose code maps to a Measurement concept ---*/
SELECT TOP 10 o.observation_id, o.observation_source_value, sc.concept_name AS source_concept,
       t.concept_id AS maps_to_id, t.concept_name AS maps_to, t.domain_id AS maps_to_domain, o.observation_concept_id AS stored_concept
FROM omop_2.dbo.observation o
JOIN omop_2.dbo.concept sc ON (sc.concept_id = o.observation_source_concept_id AND o.observation_source_concept_id > 0)
                           OR (sc.concept_code = o.observation_source_value AND sc.vocabulary_id IN ('LOINC','SNOMED'))
JOIN omop_2.dbo.concept_relationship cr ON cr.concept_id_1 = sc.concept_id AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL
JOIN omop_2.dbo.concept t ON t.concept_id = cr.concept_id_2
WHERE o.observation_concept_id = 0;

/*--- S5  concept0_causes.png : N7 / N8, rows with concept 0 by source value ---*/
SELECT 'omop_2' AS db, 'MEASUREMENT' AS cdm_table, measurement_source_value AS source_value, COUNT(*) AS n_rows
FROM omop_2.dbo.measurement WHERE measurement_concept_id = 0 GROUP BY measurement_source_value
UNION ALL SELECT 'omop_2', 'OBSERVATION', observation_source_value, COUNT(*) FROM omop_2.dbo.observation WHERE observation_concept_id = 0 GROUP BY observation_source_value
UNION ALL SELECT 'omop_2', 'CONDITION_OCCURRENCE', condition_source_value, COUNT(*) FROM omop_2.dbo.condition_occurrence WHERE condition_concept_id = 0 GROUP BY condition_source_value
UNION ALL SELECT 'omop_2', 'PROCEDURE_OCCURRENCE', procedure_source_value, COUNT(*) FROM omop_2.dbo.procedure_occurrence WHERE procedure_concept_id = 0 GROUP BY procedure_source_value
UNION ALL SELECT 'omop_3', 'OBSERVATION', observation_source_value, COUNT(*) FROM omop_3.dbo.observation WHERE observation_concept_id = 0 GROUP BY observation_source_value
ORDER BY db, cdm_table, n_rows DESC;

/*--- S6  e4_wrong_meaning.png : E4, same rows in eunomia_clean and eunomia_e4 ---*/
SELECT TOP 15 f.condition_occurrence_id, f.condition_source_value,
       cc.concept_name AS concept_in_clean, fc.concept_name AS concept_in_e4
FROM eunomia_e4.dbo.injected_rows i
JOIN eunomia_e4.dbo.condition_occurrence f ON f.condition_occurrence_id = i.row_id
JOIN eunomia_clean.dbo.condition_occurrence c ON c.condition_occurrence_id = f.condition_occurrence_id
JOIN omop_1.dbo.concept cc ON cc.concept_id = c.condition_concept_id
JOIN omop_1.dbo.concept fc ON fc.concept_id = f.condition_concept_id
WHERE i.error_id = 'E4'
ORDER BY f.condition_occurrence_id;

/*--- S7  e10_er_visits.png : E10, emergency visits of 10 days in eunomia_e10 ---*/
SELECT TOP 10 v.visit_occurrence_id, v.person_id, v.visit_start_date, v.visit_end_date,
       DATEDIFF(day, v.visit_start_date, v.visit_end_date) AS days, c.concept_name AS visit_type
FROM eunomia_e10.dbo.injected_rows i
JOIN eunomia_e10.dbo.visit_occurrence v ON v.visit_occurrence_id = i.row_id
JOIN omop_1.dbo.concept c ON c.concept_id = v.visit_concept_id
WHERE i.error_id = 'E10'
ORDER BY v.visit_occurrence_id;

/*--- S8  ground_truth.png : rows changed per faulty database (ground truth) ---*/
SELECT 'eunomia_e1' AS db, error_id, COUNT(*) AS rows_changed FROM eunomia_e1.dbo.injected_rows GROUP BY error_id
UNION ALL SELECT 'eunomia_e4', error_id, COUNT(*) FROM eunomia_e4.dbo.injected_rows GROUP BY error_id
UNION ALL SELECT 'eunomia_e6', error_id, COUNT(*) FROM eunomia_e6.dbo.injected_rows GROUP BY error_id
UNION ALL SELECT 'eunomia_e10', error_id, COUNT(*) FROM eunomia_e10.dbo.injected_rows GROUP BY error_id
UNION ALL SELECT 'eunomia_e4_low', error_id, COUNT(*) FROM eunomia_e4_low.dbo.injected_rows GROUP BY error_id;
