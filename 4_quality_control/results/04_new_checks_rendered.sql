SELECT 'N1_visitOverlap' AS check_name, 'VISIT_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(DISTINCT a.visit_occurrence_id) FROM @cdm.visit_occurrence a
     JOIN @cdm.visit_occurrence b ON a.person_id = b.person_id AND a.visit_occurrence_id <> b.visit_occurrence_id
      AND a.visit_start_date < b.visit_end_date AND b.visit_start_date < a.visit_end_date
    WHERE a.visit_end_date > a.visit_start_date AND b.visit_end_date > b.visit_start_date) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.visit_occurrence) AS num_denominator_rows;

SELECT 'N2_eventOutsideObservationPeriod' AS check_name, 'CONDITION_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(*) FROM @cdm.condition_occurrence t WHERE NOT EXISTS (SELECT 1 FROM @cdm.observation_period op
     WHERE op.person_id = t.person_id
       AND t.condition_start_date BETWEEN op.observation_period_start_date AND op.observation_period_end_date)) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.condition_occurrence) AS num_denominator_rows;

SELECT 'N2_eventOutsideObservationPeriod' AS check_name, 'DRUG_EXPOSURE' AS cdm_table,
  (SELECT COUNT(*) FROM @cdm.drug_exposure t WHERE NOT EXISTS (SELECT 1 FROM @cdm.observation_period op
     WHERE op.person_id = t.person_id
       AND t.drug_exposure_start_date BETWEEN op.observation_period_start_date AND op.observation_period_end_date)) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.drug_exposure) AS num_denominator_rows;

SELECT 'N2_eventOutsideObservationPeriod' AS check_name, 'PROCEDURE_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(*) FROM @cdm.procedure_occurrence t WHERE NOT EXISTS (SELECT 1 FROM @cdm.observation_period op
     WHERE op.person_id = t.person_id
       AND t.procedure_date BETWEEN op.observation_period_start_date AND op.observation_period_end_date)) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.procedure_occurrence) AS num_denominator_rows;

SELECT 'N2_eventOutsideObservationPeriod' AS check_name, 'MEASUREMENT' AS cdm_table,
  (SELECT COUNT(*) FROM @cdm.measurement t WHERE NOT EXISTS (SELECT 1 FROM @cdm.observation_period op
     WHERE op.person_id = t.person_id
       AND t.measurement_date BETWEEN op.observation_period_start_date AND op.observation_period_end_date)) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.measurement) AS num_denominator_rows;

SELECT 'N2_eventOutsideObservationPeriod' AS check_name, 'OBSERVATION' AS cdm_table,
  (SELECT COUNT(*) FROM @cdm.observation t WHERE NOT EXISTS (SELECT 1 FROM @cdm.observation_period op
     WHERE op.person_id = t.person_id
       AND t.observation_date BETWEEN op.observation_period_start_date AND op.observation_period_end_date)) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.observation) AS num_denominator_rows;

SELECT 'N2_eventOutsideObservationPeriod' AS check_name, 'VISIT_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(*) FROM @cdm.visit_occurrence t WHERE NOT EXISTS (SELECT 1 FROM @cdm.observation_period op
     WHERE op.person_id = t.person_id
       AND t.visit_start_date BETWEEN op.observation_period_start_date AND op.observation_period_end_date)) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.visit_occurrence) AS num_denominator_rows;

SELECT 'N2_eventOutsideObservationPeriod' AS check_name, 'DEVICE_EXPOSURE' AS cdm_table,
  (SELECT COUNT(*) FROM @cdm.device_exposure t WHERE NOT EXISTS (SELECT 1 FROM @cdm.observation_period op
     WHERE op.person_id = t.person_id
       AND t.device_exposure_start_date BETWEEN op.observation_period_start_date AND op.observation_period_end_date)) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.device_exposure) AS num_denominator_rows;

SELECT 'N6_erVisitLength' AS check_name, 'VISIT_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(*) FROM @cdm.visit_occurrence WHERE visit_concept_id = 9203
     AND DATEDIFF(day, visit_start_date, visit_end_date) > 2) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.visit_occurrence WHERE visit_concept_id = 9203) AS num_denominator_rows;

WITH src AS (
  SELECT t.condition_occurrence_id AS id, t.condition_concept_id AS cid, t.condition_source_concept_id AS scid FROM @cdm.condition_occurrence t WHERE t.condition_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N3_mapsToConsistency' AS check_name, 'CONDITION_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(*) FROM (SELECT id FROM mapped WHERE cid <> 0 GROUP BY id
     HAVING SUM(CASE WHEN target = cid THEN 1 ELSE 0 END) = 0) x) AS num_violated_rows,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid <> 0) AS num_denominator_rows;

WITH src AS (
  SELECT t.condition_occurrence_id AS id, t.condition_concept_id AS cid, t.condition_source_concept_id AS scid FROM @cdm.condition_occurrence t WHERE t.condition_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N4_missedMapping' AS check_name, 'CONDITION_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid = 0) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.condition_occurrence WHERE condition_concept_id = 0) AS num_denominator_rows;

WITH rws AS (SELECT t.condition_occurrence_id AS id, t.condition_concept_id AS cid, t.condition_source_concept_id AS scid, t.condition_source_value AS sv FROM @cdm.condition_occurrence t WHERE t.condition_concept_id = 0),
cand AS (SELECT r.id, r.scid AS c FROM rws r WHERE r.scid > 0),
valid AS (SELECT DISTINCT cand.id, cand.c FROM cand JOIN @vocab.concept x ON x.concept_id = cand.c),
mt AS (SELECT DISTINCT v.id, cr.concept_id_2 AS target FROM valid v
  JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = v.c AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL),
o AS (SELECT r.id, CASE WHEN vi.id IS NULL AND r.cid <> 0 THEN 'Not assessable' WHEN vi.id IS NULL THEN 'Source' WHEN ma.id IS NULL THEN 'Vocabulary'
                        WHEN mh.id IS NULL THEN 'Mapping' ELSE 'Consistent' END AS origin
  FROM rws r
  LEFT JOIN (SELECT DISTINCT id FROM valid) vi ON vi.id = r.id
  LEFT JOIN (SELECT DISTINCT id FROM mt) ma ON ma.id = r.id
  LEFT JOIN (SELECT DISTINCT mt.id FROM mt JOIN rws r2 ON r2.id = mt.id AND r2.cid = mt.target) mh ON mh.id = r.id),
g AS (SELECT COALESCE(SUM(CASE WHEN origin = 'Source' THEN 1 ELSE 0 END), 0) AS n_src,
             COALESCE(SUM(CASE WHEN origin = 'Vocabulary' THEN 1 ELSE 0 END), 0) AS n_voc, COUNT(*) AS n FROM o)
SELECT v.check_name, 'CONDITION_OCCURRENCE' AS cdm_table, v.num_violated_rows, g.n AS num_denominator_rows
FROM g CROSS APPLY (VALUES ('N7_unresolvedSource', g.n_src), ('N8_noStandardMapping', g.n_voc)) v(check_name, num_violated_rows);

WITH src AS (
  SELECT t.condition_occurrence_id AS id, t.condition_concept_id AS cid, t.condition_source_concept_id AS scid FROM @cdm.condition_occurrence t WHERE t.condition_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
, pairs AS (SELECT s.scid, s.cid, COUNT(DISTINCT s.id) AS n_rows FROM src s WHERE s.cid <> 0 GROUP BY s.scid, s.cid)
SELECT p.scid, p.cid, p.n_rows, sc.concept_name AS source_name, c.concept_name AS stored_name,
  (SELECT TOP 1 c2.concept_name FROM @vocab.concept_relationship cr2 JOIN @vocab.concept c2 ON c2.concept_id = cr2.concept_id_2
    WHERE cr2.concept_id_1 = p.scid AND cr2.relationship_id = 'Maps to' AND cr2.invalid_reason IS NULL) AS target_name,
  CASE WHEN EXISTS (SELECT 1 FROM @vocab.concept_relationship cr
        WHERE cr.concept_id_1 = p.scid AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL
          AND (cr.concept_id_2 = p.cid
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = cr.concept_id_2 AND ca.descendant_concept_id = p.cid)
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = p.cid AND ca.descendant_concept_id = cr.concept_id_2)))
       THEN 1 ELSE 0 END AS related
FROM pairs p JOIN @vocab.concept sc ON sc.concept_id = p.scid JOIN @vocab.concept c ON c.concept_id = p.cid;

SELECT t.condition_source_value AS source_name, t.condition_concept_id AS cid, COUNT(*) AS n_rows, c.concept_name AS stored_name
FROM @cdm.condition_occurrence t JOIN @vocab.concept c ON c.concept_id = t.condition_concept_id
WHERE t.condition_concept_id <> 0 AND (t.condition_source_concept_id IS NULL OR t.condition_source_concept_id = 0) AND t.condition_source_value IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM @vocab.concept sc WHERE sc.concept_code = t.condition_source_value AND sc.vocabulary_id IN ('SNOMED','ICD10CM','ICD9CM','ICD10','Read'))
GROUP BY t.condition_source_value, t.condition_concept_id, c.concept_name;

WITH src AS (
  SELECT t.drug_exposure_id AS id, t.drug_concept_id AS cid, t.drug_source_concept_id AS scid FROM @cdm.drug_exposure t WHERE t.drug_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N3_mapsToConsistency' AS check_name, 'DRUG_EXPOSURE' AS cdm_table,
  (SELECT COUNT(*) FROM (SELECT id FROM mapped WHERE cid <> 0 GROUP BY id
     HAVING SUM(CASE WHEN target = cid THEN 1 ELSE 0 END) = 0) x) AS num_violated_rows,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid <> 0) AS num_denominator_rows;

WITH src AS (
  SELECT t.drug_exposure_id AS id, t.drug_concept_id AS cid, t.drug_source_concept_id AS scid FROM @cdm.drug_exposure t WHERE t.drug_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N4_missedMapping' AS check_name, 'DRUG_EXPOSURE' AS cdm_table,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid = 0) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.drug_exposure WHERE drug_concept_id = 0) AS num_denominator_rows;

WITH rws AS (SELECT t.drug_exposure_id AS id, t.drug_concept_id AS cid, t.drug_source_concept_id AS scid, t.drug_source_value AS sv FROM @cdm.drug_exposure t WHERE t.drug_concept_id = 0),
cand AS (SELECT r.id, r.scid AS c FROM rws r WHERE r.scid > 0),
valid AS (SELECT DISTINCT cand.id, cand.c FROM cand JOIN @vocab.concept x ON x.concept_id = cand.c),
mt AS (SELECT DISTINCT v.id, cr.concept_id_2 AS target FROM valid v
  JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = v.c AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL),
o AS (SELECT r.id, CASE WHEN vi.id IS NULL AND r.cid <> 0 THEN 'Not assessable' WHEN vi.id IS NULL THEN 'Source' WHEN ma.id IS NULL THEN 'Vocabulary'
                        WHEN mh.id IS NULL THEN 'Mapping' ELSE 'Consistent' END AS origin
  FROM rws r
  LEFT JOIN (SELECT DISTINCT id FROM valid) vi ON vi.id = r.id
  LEFT JOIN (SELECT DISTINCT id FROM mt) ma ON ma.id = r.id
  LEFT JOIN (SELECT DISTINCT mt.id FROM mt JOIN rws r2 ON r2.id = mt.id AND r2.cid = mt.target) mh ON mh.id = r.id),
g AS (SELECT COALESCE(SUM(CASE WHEN origin = 'Source' THEN 1 ELSE 0 END), 0) AS n_src,
             COALESCE(SUM(CASE WHEN origin = 'Vocabulary' THEN 1 ELSE 0 END), 0) AS n_voc, COUNT(*) AS n FROM o)
SELECT v.check_name, 'DRUG_EXPOSURE' AS cdm_table, v.num_violated_rows, g.n AS num_denominator_rows
FROM g CROSS APPLY (VALUES ('N7_unresolvedSource', g.n_src), ('N8_noStandardMapping', g.n_voc)) v(check_name, num_violated_rows);

WITH src AS (
  SELECT t.drug_exposure_id AS id, t.drug_concept_id AS cid, t.drug_source_concept_id AS scid FROM @cdm.drug_exposure t WHERE t.drug_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
, pairs AS (SELECT s.scid, s.cid, COUNT(DISTINCT s.id) AS n_rows FROM src s WHERE s.cid <> 0 GROUP BY s.scid, s.cid)
SELECT p.scid, p.cid, p.n_rows, sc.concept_name AS source_name, c.concept_name AS stored_name,
  (SELECT TOP 1 c2.concept_name FROM @vocab.concept_relationship cr2 JOIN @vocab.concept c2 ON c2.concept_id = cr2.concept_id_2
    WHERE cr2.concept_id_1 = p.scid AND cr2.relationship_id = 'Maps to' AND cr2.invalid_reason IS NULL) AS target_name,
  CASE WHEN EXISTS (SELECT 1 FROM @vocab.concept_relationship cr
        WHERE cr.concept_id_1 = p.scid AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL
          AND (cr.concept_id_2 = p.cid
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = cr.concept_id_2 AND ca.descendant_concept_id = p.cid)
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = p.cid AND ca.descendant_concept_id = cr.concept_id_2)))
       THEN 1 ELSE 0 END AS related
FROM pairs p JOIN @vocab.concept sc ON sc.concept_id = p.scid JOIN @vocab.concept c ON c.concept_id = p.cid;

SELECT t.drug_source_value AS source_name, t.drug_concept_id AS cid, COUNT(*) AS n_rows, c.concept_name AS stored_name
FROM @cdm.drug_exposure t JOIN @vocab.concept c ON c.concept_id = t.drug_concept_id
WHERE t.drug_concept_id <> 0 AND (t.drug_source_concept_id IS NULL OR t.drug_source_concept_id = 0) AND t.drug_source_value IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM @vocab.concept sc WHERE sc.concept_code = t.drug_source_value AND sc.vocabulary_id IN ('RxNorm','RxNorm Extension','NDC','CVX'))
GROUP BY t.drug_source_value, t.drug_concept_id, c.concept_name;

WITH src AS (
  SELECT t.procedure_occurrence_id AS id, t.procedure_concept_id AS cid, t.procedure_source_concept_id AS scid FROM @cdm.procedure_occurrence t WHERE t.procedure_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N3_mapsToConsistency' AS check_name, 'PROCEDURE_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(*) FROM (SELECT id FROM mapped WHERE cid <> 0 GROUP BY id
     HAVING SUM(CASE WHEN target = cid THEN 1 ELSE 0 END) = 0) x) AS num_violated_rows,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid <> 0) AS num_denominator_rows;

WITH src AS (
  SELECT t.procedure_occurrence_id AS id, t.procedure_concept_id AS cid, t.procedure_source_concept_id AS scid FROM @cdm.procedure_occurrence t WHERE t.procedure_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N4_missedMapping' AS check_name, 'PROCEDURE_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid = 0) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.procedure_occurrence WHERE procedure_concept_id = 0) AS num_denominator_rows;

WITH rws AS (SELECT t.procedure_occurrence_id AS id, t.procedure_concept_id AS cid, t.procedure_source_concept_id AS scid, t.procedure_source_value AS sv FROM @cdm.procedure_occurrence t WHERE t.procedure_concept_id = 0),
cand AS (SELECT r.id, r.scid AS c FROM rws r WHERE r.scid > 0),
valid AS (SELECT DISTINCT cand.id, cand.c FROM cand JOIN @vocab.concept x ON x.concept_id = cand.c),
mt AS (SELECT DISTINCT v.id, cr.concept_id_2 AS target FROM valid v
  JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = v.c AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL),
o AS (SELECT r.id, CASE WHEN vi.id IS NULL AND r.cid <> 0 THEN 'Not assessable' WHEN vi.id IS NULL THEN 'Source' WHEN ma.id IS NULL THEN 'Vocabulary'
                        WHEN mh.id IS NULL THEN 'Mapping' ELSE 'Consistent' END AS origin
  FROM rws r
  LEFT JOIN (SELECT DISTINCT id FROM valid) vi ON vi.id = r.id
  LEFT JOIN (SELECT DISTINCT id FROM mt) ma ON ma.id = r.id
  LEFT JOIN (SELECT DISTINCT mt.id FROM mt JOIN rws r2 ON r2.id = mt.id AND r2.cid = mt.target) mh ON mh.id = r.id),
g AS (SELECT COALESCE(SUM(CASE WHEN origin = 'Source' THEN 1 ELSE 0 END), 0) AS n_src,
             COALESCE(SUM(CASE WHEN origin = 'Vocabulary' THEN 1 ELSE 0 END), 0) AS n_voc, COUNT(*) AS n FROM o)
SELECT v.check_name, 'PROCEDURE_OCCURRENCE' AS cdm_table, v.num_violated_rows, g.n AS num_denominator_rows
FROM g CROSS APPLY (VALUES ('N7_unresolvedSource', g.n_src), ('N8_noStandardMapping', g.n_voc)) v(check_name, num_violated_rows);

WITH src AS (
  SELECT t.procedure_occurrence_id AS id, t.procedure_concept_id AS cid, t.procedure_source_concept_id AS scid FROM @cdm.procedure_occurrence t WHERE t.procedure_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
, pairs AS (SELECT s.scid, s.cid, COUNT(DISTINCT s.id) AS n_rows FROM src s WHERE s.cid <> 0 GROUP BY s.scid, s.cid)
SELECT p.scid, p.cid, p.n_rows, sc.concept_name AS source_name, c.concept_name AS stored_name,
  (SELECT TOP 1 c2.concept_name FROM @vocab.concept_relationship cr2 JOIN @vocab.concept c2 ON c2.concept_id = cr2.concept_id_2
    WHERE cr2.concept_id_1 = p.scid AND cr2.relationship_id = 'Maps to' AND cr2.invalid_reason IS NULL) AS target_name,
  CASE WHEN EXISTS (SELECT 1 FROM @vocab.concept_relationship cr
        WHERE cr.concept_id_1 = p.scid AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL
          AND (cr.concept_id_2 = p.cid
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = cr.concept_id_2 AND ca.descendant_concept_id = p.cid)
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = p.cid AND ca.descendant_concept_id = cr.concept_id_2)))
       THEN 1 ELSE 0 END AS related
FROM pairs p JOIN @vocab.concept sc ON sc.concept_id = p.scid JOIN @vocab.concept c ON c.concept_id = p.cid;

SELECT t.procedure_source_value AS source_name, t.procedure_concept_id AS cid, COUNT(*) AS n_rows, c.concept_name AS stored_name
FROM @cdm.procedure_occurrence t JOIN @vocab.concept c ON c.concept_id = t.procedure_concept_id
WHERE t.procedure_concept_id <> 0 AND (t.procedure_source_concept_id IS NULL OR t.procedure_source_concept_id = 0) AND t.procedure_source_value IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM @vocab.concept sc WHERE sc.concept_code = t.procedure_source_value AND sc.vocabulary_id IN ('SNOMED','CPT4','HCPCS','ICD10PCS','ICD9Proc'))
GROUP BY t.procedure_source_value, t.procedure_concept_id, c.concept_name;

WITH src AS (
  SELECT t.measurement_id AS id, t.measurement_concept_id AS cid, t.measurement_source_concept_id AS scid FROM @cdm.measurement t WHERE t.measurement_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N3_mapsToConsistency' AS check_name, 'MEASUREMENT' AS cdm_table,
  (SELECT COUNT(*) FROM (SELECT id FROM mapped WHERE cid <> 0 GROUP BY id
     HAVING SUM(CASE WHEN target = cid THEN 1 ELSE 0 END) = 0) x) AS num_violated_rows,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid <> 0) AS num_denominator_rows;

WITH src AS (
  SELECT t.measurement_id AS id, t.measurement_concept_id AS cid, t.measurement_source_concept_id AS scid FROM @cdm.measurement t WHERE t.measurement_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N4_missedMapping' AS check_name, 'MEASUREMENT' AS cdm_table,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid = 0) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.measurement WHERE measurement_concept_id = 0) AS num_denominator_rows;

WITH rws AS (SELECT t.measurement_id AS id, t.measurement_concept_id AS cid, t.measurement_source_concept_id AS scid, t.measurement_source_value AS sv FROM @cdm.measurement t WHERE t.measurement_concept_id = 0),
cand AS (SELECT r.id, r.scid AS c FROM rws r WHERE r.scid > 0),
valid AS (SELECT DISTINCT cand.id, cand.c FROM cand JOIN @vocab.concept x ON x.concept_id = cand.c),
mt AS (SELECT DISTINCT v.id, cr.concept_id_2 AS target FROM valid v
  JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = v.c AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL),
o AS (SELECT r.id, CASE WHEN vi.id IS NULL AND r.cid <> 0 THEN 'Not assessable' WHEN vi.id IS NULL THEN 'Source' WHEN ma.id IS NULL THEN 'Vocabulary'
                        WHEN mh.id IS NULL THEN 'Mapping' ELSE 'Consistent' END AS origin
  FROM rws r
  LEFT JOIN (SELECT DISTINCT id FROM valid) vi ON vi.id = r.id
  LEFT JOIN (SELECT DISTINCT id FROM mt) ma ON ma.id = r.id
  LEFT JOIN (SELECT DISTINCT mt.id FROM mt JOIN rws r2 ON r2.id = mt.id AND r2.cid = mt.target) mh ON mh.id = r.id),
g AS (SELECT COALESCE(SUM(CASE WHEN origin = 'Source' THEN 1 ELSE 0 END), 0) AS n_src,
             COALESCE(SUM(CASE WHEN origin = 'Vocabulary' THEN 1 ELSE 0 END), 0) AS n_voc, COUNT(*) AS n FROM o)
SELECT v.check_name, 'MEASUREMENT' AS cdm_table, v.num_violated_rows, g.n AS num_denominator_rows
FROM g CROSS APPLY (VALUES ('N7_unresolvedSource', g.n_src), ('N8_noStandardMapping', g.n_voc)) v(check_name, num_violated_rows);

WITH src AS (
  SELECT t.measurement_id AS id, t.measurement_concept_id AS cid, t.measurement_source_concept_id AS scid FROM @cdm.measurement t WHERE t.measurement_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
, pairs AS (SELECT s.scid, s.cid, COUNT(DISTINCT s.id) AS n_rows FROM src s WHERE s.cid <> 0 GROUP BY s.scid, s.cid)
SELECT p.scid, p.cid, p.n_rows, sc.concept_name AS source_name, c.concept_name AS stored_name,
  (SELECT TOP 1 c2.concept_name FROM @vocab.concept_relationship cr2 JOIN @vocab.concept c2 ON c2.concept_id = cr2.concept_id_2
    WHERE cr2.concept_id_1 = p.scid AND cr2.relationship_id = 'Maps to' AND cr2.invalid_reason IS NULL) AS target_name,
  CASE WHEN EXISTS (SELECT 1 FROM @vocab.concept_relationship cr
        WHERE cr.concept_id_1 = p.scid AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL
          AND (cr.concept_id_2 = p.cid
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = cr.concept_id_2 AND ca.descendant_concept_id = p.cid)
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = p.cid AND ca.descendant_concept_id = cr.concept_id_2)))
       THEN 1 ELSE 0 END AS related
FROM pairs p JOIN @vocab.concept sc ON sc.concept_id = p.scid JOIN @vocab.concept c ON c.concept_id = p.cid;

SELECT t.measurement_source_value AS source_name, t.measurement_concept_id AS cid, COUNT(*) AS n_rows, c.concept_name AS stored_name
FROM @cdm.measurement t JOIN @vocab.concept c ON c.concept_id = t.measurement_concept_id
WHERE t.measurement_concept_id <> 0 AND (t.measurement_source_concept_id IS NULL OR t.measurement_source_concept_id = 0) AND t.measurement_source_value IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM @vocab.concept sc WHERE sc.concept_code = t.measurement_source_value AND sc.vocabulary_id IN ('LOINC','SNOMED'))
GROUP BY t.measurement_source_value, t.measurement_concept_id, c.concept_name;

WITH src AS (
  SELECT t.observation_id AS id, t.observation_concept_id AS cid, t.observation_source_concept_id AS scid FROM @cdm.observation t WHERE t.observation_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N3_mapsToConsistency' AS check_name, 'OBSERVATION' AS cdm_table,
  (SELECT COUNT(*) FROM (SELECT id FROM mapped WHERE cid <> 0 GROUP BY id
     HAVING SUM(CASE WHEN target = cid THEN 1 ELSE 0 END) = 0) x) AS num_violated_rows,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid <> 0) AS num_denominator_rows;

WITH src AS (
  SELECT t.observation_id AS id, t.observation_concept_id AS cid, t.observation_source_concept_id AS scid FROM @cdm.observation t WHERE t.observation_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N4_missedMapping' AS check_name, 'OBSERVATION' AS cdm_table,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid = 0) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.observation WHERE observation_concept_id = 0) AS num_denominator_rows;

WITH rws AS (SELECT t.observation_id AS id, t.observation_concept_id AS cid, t.observation_source_concept_id AS scid, t.observation_source_value AS sv FROM @cdm.observation t WHERE t.observation_concept_id = 0),
cand AS (SELECT r.id, r.scid AS c FROM rws r WHERE r.scid > 0),
valid AS (SELECT DISTINCT cand.id, cand.c FROM cand JOIN @vocab.concept x ON x.concept_id = cand.c),
mt AS (SELECT DISTINCT v.id, cr.concept_id_2 AS target FROM valid v
  JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = v.c AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL),
o AS (SELECT r.id, CASE WHEN vi.id IS NULL AND r.cid <> 0 THEN 'Not assessable' WHEN vi.id IS NULL THEN 'Source' WHEN ma.id IS NULL THEN 'Vocabulary'
                        WHEN mh.id IS NULL THEN 'Mapping' ELSE 'Consistent' END AS origin
  FROM rws r
  LEFT JOIN (SELECT DISTINCT id FROM valid) vi ON vi.id = r.id
  LEFT JOIN (SELECT DISTINCT id FROM mt) ma ON ma.id = r.id
  LEFT JOIN (SELECT DISTINCT mt.id FROM mt JOIN rws r2 ON r2.id = mt.id AND r2.cid = mt.target) mh ON mh.id = r.id),
g AS (SELECT COALESCE(SUM(CASE WHEN origin = 'Source' THEN 1 ELSE 0 END), 0) AS n_src,
             COALESCE(SUM(CASE WHEN origin = 'Vocabulary' THEN 1 ELSE 0 END), 0) AS n_voc, COUNT(*) AS n FROM o)
SELECT v.check_name, 'OBSERVATION' AS cdm_table, v.num_violated_rows, g.n AS num_denominator_rows
FROM g CROSS APPLY (VALUES ('N7_unresolvedSource', g.n_src), ('N8_noStandardMapping', g.n_voc)) v(check_name, num_violated_rows);

WITH src AS (
  SELECT t.observation_id AS id, t.observation_concept_id AS cid, t.observation_source_concept_id AS scid FROM @cdm.observation t WHERE t.observation_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
, pairs AS (SELECT s.scid, s.cid, COUNT(DISTINCT s.id) AS n_rows FROM src s WHERE s.cid <> 0 GROUP BY s.scid, s.cid)
SELECT p.scid, p.cid, p.n_rows, sc.concept_name AS source_name, c.concept_name AS stored_name,
  (SELECT TOP 1 c2.concept_name FROM @vocab.concept_relationship cr2 JOIN @vocab.concept c2 ON c2.concept_id = cr2.concept_id_2
    WHERE cr2.concept_id_1 = p.scid AND cr2.relationship_id = 'Maps to' AND cr2.invalid_reason IS NULL) AS target_name,
  CASE WHEN EXISTS (SELECT 1 FROM @vocab.concept_relationship cr
        WHERE cr.concept_id_1 = p.scid AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL
          AND (cr.concept_id_2 = p.cid
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = cr.concept_id_2 AND ca.descendant_concept_id = p.cid)
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = p.cid AND ca.descendant_concept_id = cr.concept_id_2)))
       THEN 1 ELSE 0 END AS related
FROM pairs p JOIN @vocab.concept sc ON sc.concept_id = p.scid JOIN @vocab.concept c ON c.concept_id = p.cid;

SELECT t.observation_source_value AS source_name, t.observation_concept_id AS cid, COUNT(*) AS n_rows, c.concept_name AS stored_name
FROM @cdm.observation t JOIN @vocab.concept c ON c.concept_id = t.observation_concept_id
WHERE t.observation_concept_id <> 0 AND (t.observation_source_concept_id IS NULL OR t.observation_source_concept_id = 0) AND t.observation_source_value IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM @vocab.concept sc WHERE sc.concept_code = t.observation_source_value AND sc.vocabulary_id IN ('SNOMED','LOINC'))
GROUP BY t.observation_source_value, t.observation_concept_id, c.concept_name;

WITH src AS (
  SELECT t.device_exposure_id AS id, t.device_concept_id AS cid, t.device_source_concept_id AS scid FROM @cdm.device_exposure t WHERE t.device_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N3_mapsToConsistency' AS check_name, 'DEVICE_EXPOSURE' AS cdm_table,
  (SELECT COUNT(*) FROM (SELECT id FROM mapped WHERE cid <> 0 GROUP BY id
     HAVING SUM(CASE WHEN target = cid THEN 1 ELSE 0 END) = 0) x) AS num_violated_rows,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid <> 0) AS num_denominator_rows;

WITH src AS (
  SELECT t.device_exposure_id AS id, t.device_concept_id AS cid, t.device_source_concept_id AS scid FROM @cdm.device_exposure t WHERE t.device_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
SELECT 'N4_missedMapping' AS check_name, 'DEVICE_EXPOSURE' AS cdm_table,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid = 0) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.device_exposure WHERE device_concept_id = 0) AS num_denominator_rows;

WITH rws AS (SELECT t.device_exposure_id AS id, t.device_concept_id AS cid, t.device_source_concept_id AS scid, t.device_source_value AS sv FROM @cdm.device_exposure t WHERE t.device_concept_id = 0),
cand AS (SELECT r.id, r.scid AS c FROM rws r WHERE r.scid > 0),
valid AS (SELECT DISTINCT cand.id, cand.c FROM cand JOIN @vocab.concept x ON x.concept_id = cand.c),
mt AS (SELECT DISTINCT v.id, cr.concept_id_2 AS target FROM valid v
  JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = v.c AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL),
o AS (SELECT r.id, CASE WHEN vi.id IS NULL AND r.cid <> 0 THEN 'Not assessable' WHEN vi.id IS NULL THEN 'Source' WHEN ma.id IS NULL THEN 'Vocabulary'
                        WHEN mh.id IS NULL THEN 'Mapping' ELSE 'Consistent' END AS origin
  FROM rws r
  LEFT JOIN (SELECT DISTINCT id FROM valid) vi ON vi.id = r.id
  LEFT JOIN (SELECT DISTINCT id FROM mt) ma ON ma.id = r.id
  LEFT JOIN (SELECT DISTINCT mt.id FROM mt JOIN rws r2 ON r2.id = mt.id AND r2.cid = mt.target) mh ON mh.id = r.id),
g AS (SELECT COALESCE(SUM(CASE WHEN origin = 'Source' THEN 1 ELSE 0 END), 0) AS n_src,
             COALESCE(SUM(CASE WHEN origin = 'Vocabulary' THEN 1 ELSE 0 END), 0) AS n_voc, COUNT(*) AS n FROM o)
SELECT v.check_name, 'DEVICE_EXPOSURE' AS cdm_table, v.num_violated_rows, g.n AS num_denominator_rows
FROM g CROSS APPLY (VALUES ('N7_unresolvedSource', g.n_src), ('N8_noStandardMapping', g.n_voc)) v(check_name, num_violated_rows);

WITH src AS (
  SELECT t.device_exposure_id AS id, t.device_concept_id AS cid, t.device_source_concept_id AS scid FROM @cdm.device_exposure t WHERE t.device_source_concept_id > 0),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
, pairs AS (SELECT s.scid, s.cid, COUNT(DISTINCT s.id) AS n_rows FROM src s WHERE s.cid <> 0 GROUP BY s.scid, s.cid)
SELECT p.scid, p.cid, p.n_rows, sc.concept_name AS source_name, c.concept_name AS stored_name,
  (SELECT TOP 1 c2.concept_name FROM @vocab.concept_relationship cr2 JOIN @vocab.concept c2 ON c2.concept_id = cr2.concept_id_2
    WHERE cr2.concept_id_1 = p.scid AND cr2.relationship_id = 'Maps to' AND cr2.invalid_reason IS NULL) AS target_name,
  CASE WHEN EXISTS (SELECT 1 FROM @vocab.concept_relationship cr
        WHERE cr.concept_id_1 = p.scid AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL
          AND (cr.concept_id_2 = p.cid
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = cr.concept_id_2 AND ca.descendant_concept_id = p.cid)
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = p.cid AND ca.descendant_concept_id = cr.concept_id_2)))
       THEN 1 ELSE 0 END AS related
FROM pairs p JOIN @vocab.concept sc ON sc.concept_id = p.scid JOIN @vocab.concept c ON c.concept_id = p.cid;

SELECT t.device_source_value AS source_name, t.device_concept_id AS cid, COUNT(*) AS n_rows, c.concept_name AS stored_name
FROM @cdm.device_exposure t JOIN @vocab.concept c ON c.concept_id = t.device_concept_id
WHERE t.device_concept_id <> 0 AND (t.device_source_concept_id IS NULL OR t.device_source_concept_id = 0) AND t.device_source_value IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM @vocab.concept sc WHERE sc.concept_code = t.device_source_value AND sc.vocabulary_id IN ('SNOMED'))
GROUP BY t.device_source_value, t.device_concept_id, c.concept_name;
