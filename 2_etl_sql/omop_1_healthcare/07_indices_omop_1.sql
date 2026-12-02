/**********************************************************************************************
  FILE 03 of 4 — OMOP CDM 5.4 INDICES   SQL Server / T-SQL
  Run AFTER 02_primary_keys.sql. Change the USE for a different database.
  (No unique indices here; the primary key constraints provide those.)
**********************************************************************************************/
USE omop_1;
GO

/* Standardized clinical data */
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_person_id' AND object_id = OBJECT_ID('person')) DROP INDEX idx_person_id ON person;
CREATE CLUSTERED INDEX idx_person_id            ON person (person_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_gender' AND object_id = OBJECT_ID('person')) DROP INDEX idx_gender ON person;
CREATE INDEX           idx_gender               ON person (gender_concept_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_observation_period_id_1' AND object_id = OBJECT_ID('observation_period')) DROP INDEX idx_observation_period_id_1 ON observation_period;
CREATE CLUSTERED INDEX idx_observation_period_id_1 ON observation_period (person_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_visit_person_id_1' AND object_id = OBJECT_ID('visit_occurrence')) DROP INDEX idx_visit_person_id_1 ON visit_occurrence;
CREATE CLUSTERED INDEX idx_visit_person_id_1    ON visit_occurrence (person_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_visit_concept_id_1' AND object_id = OBJECT_ID('visit_occurrence')) DROP INDEX idx_visit_concept_id_1 ON visit_occurrence;
CREATE INDEX           idx_visit_concept_id_1   ON visit_occurrence (visit_concept_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_condition_person_id_1' AND object_id = OBJECT_ID('condition_occurrence')) DROP INDEX idx_condition_person_id_1 ON condition_occurrence;
CREATE CLUSTERED INDEX idx_condition_person_id_1  ON condition_occurrence (person_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_condition_concept_id_1' AND object_id = OBJECT_ID('condition_occurrence')) DROP INDEX idx_condition_concept_id_1 ON condition_occurrence;
CREATE INDEX           idx_condition_concept_id_1 ON condition_occurrence (condition_concept_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_condition_visit_id_1' AND object_id = OBJECT_ID('condition_occurrence')) DROP INDEX idx_condition_visit_id_1 ON condition_occurrence;
CREATE INDEX           idx_condition_visit_id_1   ON condition_occurrence (visit_occurrence_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_drug_person_id_1' AND object_id = OBJECT_ID('drug_exposure')) DROP INDEX idx_drug_person_id_1 ON drug_exposure;
CREATE CLUSTERED INDEX idx_drug_person_id_1     ON drug_exposure (person_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_drug_concept_id_1' AND object_id = OBJECT_ID('drug_exposure')) DROP INDEX idx_drug_concept_id_1 ON drug_exposure;
CREATE INDEX           idx_drug_concept_id_1    ON drug_exposure (drug_concept_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_drug_visit_id_1' AND object_id = OBJECT_ID('drug_exposure')) DROP INDEX idx_drug_visit_id_1 ON drug_exposure;
CREATE INDEX           idx_drug_visit_id_1      ON drug_exposure (visit_occurrence_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_procedure_person_id_1' AND object_id = OBJECT_ID('procedure_occurrence')) DROP INDEX idx_procedure_person_id_1 ON procedure_occurrence;
CREATE CLUSTERED INDEX idx_procedure_person_id_1  ON procedure_occurrence (person_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_procedure_concept_id_1' AND object_id = OBJECT_ID('procedure_occurrence')) DROP INDEX idx_procedure_concept_id_1 ON procedure_occurrence;
CREATE INDEX           idx_procedure_concept_id_1 ON procedure_occurrence (procedure_concept_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_procedure_visit_id_1' AND object_id = OBJECT_ID('procedure_occurrence')) DROP INDEX idx_procedure_visit_id_1 ON procedure_occurrence;
CREATE INDEX           idx_procedure_visit_id_1   ON procedure_occurrence (visit_occurrence_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_device_person_id_1' AND object_id = OBJECT_ID('device_exposure')) DROP INDEX idx_device_person_id_1 ON device_exposure;
CREATE CLUSTERED INDEX idx_device_person_id_1   ON device_exposure (person_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_device_concept_id_1' AND object_id = OBJECT_ID('device_exposure')) DROP INDEX idx_device_concept_id_1 ON device_exposure;
CREATE INDEX           idx_device_concept_id_1  ON device_exposure (device_concept_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_device_visit_id_1' AND object_id = OBJECT_ID('device_exposure')) DROP INDEX idx_device_visit_id_1 ON device_exposure;
CREATE INDEX           idx_device_visit_id_1    ON device_exposure (visit_occurrence_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_measurement_person_id_1' AND object_id = OBJECT_ID('measurement')) DROP INDEX idx_measurement_person_id_1 ON measurement;
CREATE CLUSTERED INDEX idx_measurement_person_id_1  ON measurement (person_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_measurement_concept_id_1' AND object_id = OBJECT_ID('measurement')) DROP INDEX idx_measurement_concept_id_1 ON measurement;
CREATE INDEX           idx_measurement_concept_id_1 ON measurement (measurement_concept_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_measurement_visit_id_1' AND object_id = OBJECT_ID('measurement')) DROP INDEX idx_measurement_visit_id_1 ON measurement;
CREATE INDEX           idx_measurement_visit_id_1   ON measurement (visit_occurrence_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_observation_person_id_1' AND object_id = OBJECT_ID('observation')) DROP INDEX idx_observation_person_id_1 ON observation;
CREATE CLUSTERED INDEX idx_observation_person_id_1  ON observation (person_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_observation_concept_id_1' AND object_id = OBJECT_ID('observation')) DROP INDEX idx_observation_concept_id_1 ON observation;
CREATE INDEX           idx_observation_concept_id_1 ON observation (observation_concept_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_observation_visit_id_1' AND object_id = OBJECT_ID('observation')) DROP INDEX idx_observation_visit_id_1 ON observation;
CREATE INDEX           idx_observation_visit_id_1   ON observation (visit_occurrence_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_death_person_id_1' AND object_id = OBJECT_ID('death')) DROP INDEX idx_death_person_id_1 ON death;
CREATE CLUSTERED INDEX idx_death_person_id_1    ON death (person_id ASC) WITH (MAXDOP = 1);

/* Standardized health system data */
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_care_site_id_1' AND object_id = OBJECT_ID('care_site')) DROP INDEX idx_care_site_id_1 ON care_site;
CREATE CLUSTERED INDEX idx_care_site_id_1       ON care_site (care_site_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_location_id_1' AND object_id = OBJECT_ID('location')) DROP INDEX idx_location_id_1 ON location;
CREATE CLUSTERED INDEX idx_location_id_1        ON location (location_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_provider_id_1' AND object_id = OBJECT_ID('provider')) DROP INDEX idx_provider_id_1 ON provider;
CREATE CLUSTERED INDEX idx_provider_id_1        ON provider (provider_id ASC) WITH (MAXDOP = 1);

/* Standardized derived elements */
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_drug_era_person_id_1' AND object_id = OBJECT_ID('drug_era')) DROP INDEX idx_drug_era_person_id_1 ON drug_era;
CREATE CLUSTERED INDEX idx_drug_era_person_id_1 ON drug_era (person_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_drug_era_concept_id_1' AND object_id = OBJECT_ID('drug_era')) DROP INDEX idx_drug_era_concept_id_1 ON drug_era;
CREATE INDEX           idx_drug_era_concept_id_1 ON drug_era (drug_concept_id ASC) WITH (MAXDOP = 1);

/* Standardized vocabularies */
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_concept_id' AND object_id = OBJECT_ID('concept')) DROP INDEX idx_concept_concept_id ON concept;
CREATE CLUSTERED INDEX idx_concept_concept_id   ON concept (concept_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_code' AND object_id = OBJECT_ID('concept')) DROP INDEX idx_concept_code ON concept;
CREATE INDEX           idx_concept_code         ON concept (concept_code ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_vocabluary_id' AND object_id = OBJECT_ID('concept')) DROP INDEX idx_concept_vocabluary_id ON concept;
CREATE INDEX           idx_concept_vocabluary_id ON concept (vocabulary_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_domain_id' AND object_id = OBJECT_ID('concept')) DROP INDEX idx_concept_domain_id ON concept;
CREATE INDEX           idx_concept_domain_id    ON concept (domain_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_class_id' AND object_id = OBJECT_ID('concept')) DROP INDEX idx_concept_class_id ON concept;
CREATE INDEX           idx_concept_class_id     ON concept (concept_class_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_vocabulary_vocabulary_id' AND object_id = OBJECT_ID('vocabulary')) DROP INDEX idx_vocabulary_vocabulary_id ON vocabulary;
CREATE CLUSTERED INDEX idx_vocabulary_vocabulary_id ON vocabulary (vocabulary_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_domain_domain_id' AND object_id = OBJECT_ID('domain')) DROP INDEX idx_domain_domain_id ON domain;
CREATE CLUSTERED INDEX idx_domain_domain_id     ON domain (domain_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_class_class_id' AND object_id = OBJECT_ID('concept_class')) DROP INDEX idx_concept_class_class_id ON concept_class;
CREATE CLUSTERED INDEX idx_concept_class_class_id ON concept_class (concept_class_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_relationship_id_1' AND object_id = OBJECT_ID('concept_relationship')) DROP INDEX idx_concept_relationship_id_1 ON concept_relationship;
CREATE CLUSTERED INDEX idx_concept_relationship_id_1 ON concept_relationship (concept_id_1 ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_relationship_id_2' AND object_id = OBJECT_ID('concept_relationship')) DROP INDEX idx_concept_relationship_id_2 ON concept_relationship;
CREATE INDEX           idx_concept_relationship_id_2 ON concept_relationship (concept_id_2 ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_relationship_id_3' AND object_id = OBJECT_ID('concept_relationship')) DROP INDEX idx_concept_relationship_id_3 ON concept_relationship;
CREATE INDEX           idx_concept_relationship_id_3 ON concept_relationship (relationship_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_relationship_rel_id' AND object_id = OBJECT_ID('relationship')) DROP INDEX idx_relationship_rel_id ON relationship;
CREATE CLUSTERED INDEX idx_relationship_rel_id  ON relationship (relationship_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_synonym_id' AND object_id = OBJECT_ID('concept_synonym')) DROP INDEX idx_concept_synonym_id ON concept_synonym;
CREATE CLUSTERED INDEX idx_concept_synonym_id   ON concept_synonym (concept_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_ancestor_id_1' AND object_id = OBJECT_ID('concept_ancestor')) DROP INDEX idx_concept_ancestor_id_1 ON concept_ancestor;
CREATE CLUSTERED INDEX idx_concept_ancestor_id_1 ON concept_ancestor (ancestor_concept_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_concept_ancestor_id_2' AND object_id = OBJECT_ID('concept_ancestor')) DROP INDEX idx_concept_ancestor_id_2 ON concept_ancestor;
CREATE INDEX           idx_concept_ancestor_id_2 ON concept_ancestor (descendant_concept_id ASC) WITH (MAXDOP = 1);

IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_drug_strength_id_1' AND object_id = OBJECT_ID('drug_strength')) DROP INDEX idx_drug_strength_id_1 ON drug_strength;
CREATE CLUSTERED INDEX idx_drug_strength_id_1   ON drug_strength (drug_concept_id ASC) WITH (MAXDOP = 1);
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_drug_strength_id_2' AND object_id = OBJECT_ID('drug_strength')) DROP INDEX idx_drug_strength_id_2 ON drug_strength;
CREATE INDEX           idx_drug_strength_id_2   ON drug_strength (ingredient_concept_id ASC) WITH (MAXDOP = 1);
GO
PRINT 'omop_1: indices created.';
GO
