-- University Media Library - Oracle object-relational implementation
-- Run as MASTER1 in SQL*Plus.  PARTIE 0 is executed separately as SYSTEM.
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 100

-- =====================================================================
-- PARTIE 0 - once, as SYSTEM
-- =====================================================================
-- CREATE USER master1 IDENTIFIED BY master1
--   DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;
-- GRANT CREATE SESSION, CREATE TABLE, CREATE TYPE, CREATE VIEW,
--       CREATE PROCEDURE, CREATE TRIGGER, CREATE SEQUENCE, CREATE JOB TO master1;

-- =====================================================================
-- PARTIE A0 - repeatable schema and data reset
-- =====================================================================
BEGIN
  FOR x IN (SELECT object_name FROM user_objects
            WHERE object_type = 'TABLE' AND object_name IN
            ('STATISTIQUES','RAYON_INFO','NOTIFICATION','EMPRUNT_TABLE',
             'ADHERENT_TABLE','EXEMPLAIRE_TABLE','DOCUMENT_TABLE','AUTEUR_TABLE')) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE '||x.object_name||' CASCADE CONSTRAINTS PURGE';
  END LOOP;
  FOR x IN (SELECT object_name FROM user_objects
            WHERE object_type IN ('TYPE','TYPE BODY')
            AND object_name IN
            ('MOIS_VRY_TYPE','MOIS_ELT_VRY_TYPE','CATEGORIES_NT_TYPE',
             'CATEGORIE_ELT_NT_TYPE','EXEMPLAIRE_REF_NT_TYPE','RAYON_TYPE',
             'EMPRUNT_TYPE','EXTERNE_TYPE','ENSEIGNANT_TYPE','ETUDIANT_TYPE',
             'ADHERENT_TYPE','AUTEUR_ELT_NT_TYPE','THESE_TYPE','REVUE_TYPE',
             'LIVRE_TYPE','DOCUMENT_TYPE','AUTEUR_TYPE','ADRESSE_TYPE',
             'TEL_VRY_TYPE','MOTS_CLES_ELT_VRY_TYPE')) LOOP
    BEGIN EXECUTE IMMEDIATE 'DROP TYPE '||x.object_name||' FORCE'; EXCEPTION WHEN OTHERS THEN NULL; END;
  END LOOP;
END;
/

-- =====================================================================
-- PARTIE A - object model
-- =====================================================================
CREATE TYPE mots_cles_elt_vry_type AS VARRAY(5) OF VARCHAR2(80);
/
CREATE TYPE tel_vry_type AS VARRAY(3) OF VARCHAR2(30);
/
CREATE TYPE adresse_type AS OBJECT (
  num_rue NUMBER, rue VARCHAR2(80), ville VARCHAR2(50), cp VARCHAR2(10)
);
/
CREATE TYPE auteur_type AS OBJECT (
  num_auteur NUMBER, nom VARCHAR2(60), prenom VARCHAR2(60),
  nationalite VARCHAR2(40), date_naissance DATE
);
/
CREATE TYPE document_type;
/
CREATE TYPE auteur_elt_nt_type AS OBJECT (ref_auteur REF auteur_type, role CHAR(1));
/
CREATE TYPE auteur_elt_nt_tab_type AS TABLE OF auteur_elt_nt_type;
/
CREATE TYPE document_type AS OBJECT (
  cote VARCHAR2(20), titre VARCHAR2(200), annee_edition NUMBER(4),
  editeur VARCHAR2(100), langue VARCHAR2(30), nb_pages NUMBER,
  date_acquisition DATE, prix_acquisition NUMBER(10,2),
  mots_cles mots_cles_elt_vry_type, auteurs auteur_elt_nt_tab_type
) NOT FINAL NOT INSTANTIABLE;
/
CREATE TYPE livre_type UNDER document_type (
  isbn VARCHAR2(20), collection VARCHAR2(100), num_edition NUMBER
);
/
CREATE TYPE revue_type UNDER document_type (
  issn VARCHAR2(20), periodicite VARCHAR2(30), volume NUMBER, numero NUMBER
);
/
CREATE TYPE these_type UNDER document_type (
  diplome VARCHAR2(80), etablissement_soutenance VARCHAR2(150),
  specialite VARCHAR2(100), date_soutenance DATE
);
/
CREATE TYPE exemplaire_type AS OBJECT (
  code_barres VARCHAR2(30), date_mise_rayon DATE, rayon VARCHAR2(30),
  etat VARCHAR2(10), disponible CHAR(1), ref_document REF document_type
);
/
CREATE TYPE adherent_type;
/
CREATE TYPE adherent_type AS OBJECT (
  num_carte NUMBER, nom VARCHAR2(60), prenom VARCHAR2(60), date_naissance DATE,
  adresse adresse_type, tel tel_vry_type, email VARCHAR2(120),
  date_inscription DATE, date_expiration DATE, statut VARCHAR2(10),
  ref_parrain REF adherent_type
) NOT FINAL NOT INSTANTIABLE;
/
CREATE TYPE etudiant_type UNDER adherent_type (
  matricule VARCHAR2(30), niveau VARCHAR2(30), filiere VARCHAR2(100)
);
/
CREATE TYPE enseignant_type UNDER adherent_type (
  grade VARCHAR2(50), departement VARCHAR2(100)
);
/
CREATE TYPE externe_type UNDER adherent_type (
  num_piece_identite VARCHAR2(40), cotisation_annuelle NUMBER(10,2)
);
/
CREATE TYPE emprunt_type AS OBJECT (
  ref_adherent REF adherent_type, ref_exemplaire REF exemplaire_type,
  date_emprunt DATE, date_retour_prevue DATE, date_retour_reelle DATE,
  etat_retour VARCHAR2(10)
);
/

CREATE TABLE auteur_table OF auteur_type
  (CONSTRAINT pk_auteur PRIMARY KEY (num_auteur));
CREATE TABLE document_table OF document_type
  (CONSTRAINT pk_document PRIMARY KEY (cote),
   CONSTRAINT ck_document_prix CHECK (prix_acquisition >= 0))
  OBJECT IDENTIFIER IS PRIMARY KEY
  NESTED TABLE auteurs STORE AS auteurs_nt_tab;
CREATE TABLE exemplaire_table OF exemplaire_type
  (CONSTRAINT pk_exemplaire PRIMARY KEY (code_barres),
   CONSTRAINT ck_ex_etat CHECK (etat IN ('BON','MOYEN','MAUVAIS','PERDU')),
   CONSTRAINT ck_ex_dispo CHECK (disponible IN ('O','N')),
   CONSTRAINT nn_ex_doc CHECK (ref_document IS NOT NULL))
  OBJECT IDENTIFIER IS PRIMARY KEY;
CREATE TABLE adherent_table OF adherent_type
  (CONSTRAINT pk_adherent PRIMARY KEY (num_carte),
   CONSTRAINT ck_ad_statut CHECK (statut IN ('ACTIF','SUSPENDU')),
   CONSTRAINT nn_ad_adresse CHECK (adresse IS NOT NULL));
CREATE TABLE emprunt_table OF emprunt_type
  (CONSTRAINT nn_em_ad CHECK (ref_adherent IS NOT NULL),
   CONSTRAINT nn_em_ex CHECK (ref_exemplaire IS NOT NULL),
   CONSTRAINT ck_em_dates CHECK (date_retour_prevue > date_emprunt));
CREATE TABLE notification (
  id_notification NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  num_carte NUMBER, code_barres VARCHAR2(30), type_notification VARCHAR2(30),
  message VARCHAR2(400), date_notification DATE DEFAULT SYSDATE,
  CONSTRAINT fk_notif_ad FOREIGN KEY (num_carte) REFERENCES adherent_table(num_carte)
);
CREATE INDEX ix_em_ad ON emprunt_table (ref_adherent);
CREATE INDEX ix_em_ex ON emprunt_table (ref_exemplaire);
ALTER TABLE document_table ADD CONSTRAINT uq_livre_isbn UNIQUE (isbn);
ALTER TABLE document_table ADD CONSTRAINT uq_revue_issn UNIQUE (issn);

-- Seed objects: subtype constructors are used because supertypes are abstract.
INSERT INTO auteur_table VALUES (auteur_type(1,'CAMUS','Albert','FR',DATE '1913-11-07'));
INSERT INTO auteur_table VALUES (auteur_type(2,'ORACLE','Ada','US',DATE '1815-12-10'));
INSERT INTO auteur_table VALUES (auteur_type(3,'DUPONT','Nadia','DZ',DATE '1985-04-02'));
INSERT INTO document_table
SELECT livre_type('D001','Bases de donnees objet',2022,'Tech Press','FR',350,SYSDATE-100,6500,
                   mots_cles_elt_vry_type('BASES DE DONNEES','ORACLE'),
                   auteur_elt_nt_tab_type(auteur_elt_nt_type(REF(a),'P')), '978000000001','BDDA',2)
FROM auteur_table a WHERE a.num_auteur=1;
INSERT INTO document_table
SELECT revue_type('R001','Revue Oracle',2024,'Tech Press','FR',80,SYSDATE-60,1200,
                   mots_cles_elt_vry_type('ORACLE'),
                   auteur_elt_nt_tab_type(auteur_elt_nt_type(REF(a),'P')),
                   '204900000001','MENSUELLE',12,4)
FROM auteur_table a WHERE a.num_auteur=2;
INSERT INTO document_table
SELECT these_type('T001','Optimisation des collections',2023,'Universite DZ','FR',110,SYSDATE-40,3000,
                   mots_cles_elt_vry_type('BASES DE DONNEES'),
                   auteur_elt_nt_tab_type(auteur_elt_nt_type(REF(a),'P')),
                   'MASTER','Universite DZ','Informatique',DATE '2023-06-15')
FROM auteur_table a WHERE a.num_auteur=3;
INSERT INTO exemplaire_table
SELECT exemplaire_type('CB001',SYSDATE-90,'A1','BON','O',REF(d)) FROM document_table d WHERE d.cote='D001';
INSERT INTO exemplaire_table
SELECT exemplaire_type('CB002',SYSDATE-80,'A1','MOYEN','O',REF(d)) FROM document_table d WHERE d.cote='D001';
INSERT INTO exemplaire_table
SELECT exemplaire_type('CB003',SYSDATE-50,'B2','BON','O',REF(d)) FROM document_table d WHERE d.cote='R001';
INSERT INTO adherent_table VALUES
  (etudiant_type(1,'BENALI','Sara',DATE '2002-03-01',
   adresse_type(1,'Rue Didouche','Alger','16000'),tel_vry_type('0551000000','0661000000'),
   'sara@example.edu',SYSDATE-300,SYSDATE+100,'ACTIF',NULL,'M001','L3','BDDA'));
INSERT INTO adherent_table VALUES
  (enseignant_type(2,'MARTIN','Paul',DATE '1975-08-20',
   adresse_type(2,'Rue des Ecoles','Oran','31000'),tel_vry_type('041000000'),
   'paul@example.edu',SYSDATE-600,SYSDATE+200,'ACTIF',NULL,'MCF','Informatique'));
INSERT INTO adherent_table VALUES
  (externe_type(3,'KHELIFI','Amel',DATE '1990-01-11',
   adresse_type(3,'Rue du Port','Annaba','23000'),tel_vry_type(),
   'amel@example.com',SYSDATE-200,SYSDATE+20,'ACTIF',
   (SELECT REF(a) FROM adherent_table a WHERE a.num_carte=2),'ID-003',500));
COMMIT;

-- =====================================================================
-- PARTIE B - manipulations and catalogued routines
-- =====================================================================
CREATE OR REPLACE PROCEDURE ajout_adherent (
  p_adherent IN adherent_type
) IS
BEGIN
  INSERT INTO adherent_table VALUES (p_adherent);
END;
/
CREATE OR REPLACE PROCEDURE change_Portable(paramnum IN NUMBER, paramtel IN VARCHAR2) IS
  v_tel tel_vry_type;
BEGIN
  SELECT tel INTO v_tel FROM adherent_table WHERE num_carte=paramnum FOR UPDATE;
  IF v_tel.COUNT < 2 THEN v_tel.EXTEND(2-v_tel.COUNT); END IF;
  v_tel(2) := paramtel;
  UPDATE adherent_table SET tel=v_tel WHERE num_carte=paramnum;
EXCEPTION WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20010,'Adherent inconnu');
END;
/
CREATE OR REPLACE PROCEDURE drop_adherent(paramnum IN NUMBER) IS
  r REF adherent_type;
BEGIN
  SELECT REF(a) INTO r FROM adherent_table a WHERE a.num_carte=paramnum;
  UPDATE adherent_table SET ref_parrain=NULL WHERE ref_parrain=r;
  DELETE FROM emprunt_table WHERE ref_adherent=r;
  DELETE FROM adherent_table WHERE num_carte=paramnum;
  COMMIT;
EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
END;
/
CREATE OR REPLACE FUNCTION nb_exemplaires_disponibles RETURN NUMBER IS n NUMBER;
BEGIN SELECT COUNT(*) INTO n FROM exemplaire_table WHERE disponible='O'; RETURN n; END;
/
CREATE OR REPLACE FUNCTION ville_adherent(paramnum IN NUMBER) RETURN VARCHAR2 IS v VARCHAR2(50);
BEGIN SELECT adresse.ville INTO v FROM adherent_table WHERE num_carte=paramnum; RETURN v;
EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL; END;
/
-- Q5a
INSERT INTO adherent_table VALUES
  (etudiant_type(99,'MEHIDI','Yacine',DATE '2001-01-01',
   adresse_type(4,'Rue 99','Alger','16000'),tel_vry_type('0550000000'),
   'mehidi@example.edu',SYSDATE,SYSDATE+365,'ACTIF',NULL,'M099','L3','BDDA'));
-- Q5b: omitting DATE_EMPRUNT demonstrates its DEFAULT SYSDATE.
INSERT INTO emprunt_table(ref_adherent,ref_exemplaire,date_retour_prevue)
SELECT REF(a),REF(e),SYSDATE+15 FROM adherent_table a, exemplaire_table e
WHERE a.num_carte=99 AND e.code_barres='CB003';
-- Q5c
INSERT INTO TABLE(SELECT d.auteurs FROM document_table d WHERE d.cote='D001')
SELECT auteur_elt_nt_type(REF(a),'C') FROM auteur_table a WHERE a.num_auteur=3;
-- Q5d
UPDATE adherent_table a SET ref_parrain=(SELECT REF(p) FROM adherent_table p WHERE p.num_carte=1)
WHERE a.num_carte=3;
-- Q5e/f are demonstrated by the procedures above.
COMMIT;

-- =====================================================================
-- PARTIE C - Q6 query catalogue
-- =====================================================================
-- Q6.1 Members (phone collection deliberately omitted).
SELECT num_carte,nom,prenom,adresse,email FROM adherent_table ORDER BY num_carte;
-- Q6.2-Q6.3 concrete documents and expensive documents.
SELECT d.cote,d.titre,TREAT(VALUE(d) AS livre_type).isbn FROM document_table d
 WHERE VALUE(d) IS OF (ONLY livre_type) ORDER BY d.annee_edition DESC;
SELECT d.cote,d.titre,TREAT(VALUE(d) AS revue_type).issn FROM document_table d
 WHERE VALUE(d) IS OF (ONLY revue_type) ORDER BY d.annee_edition DESC;
SELECT d.cote,d.titre FROM document_table d WHERE d.prix_acquisition>5000;
-- Q6.4-Q6.6 reference navigation and overdue loans.
SELECT e.code_barres,e.rayon,e.ref_document.titre,e.ref_document.editeur FROM exemplaire_table e;
SELECT em.ref_adherent.num_carte,em.ref_exemplaire.ref_document.titre
 FROM emprunt_table em WHERE em.date_retour_reelle IS NULL;
SELECT em.ref_adherent.num_carte,TRUNC(SYSDATE-em.date_retour_prevue) jours_retard
 FROM emprunt_table em WHERE em.date_retour_reelle IS NULL AND em.date_retour_prevue<SYSDATE;
-- Q6.7 sponsors (DEREF is used for versions that reject chained TREAT dot notation).
SELECT a.num_carte,a.nom,DEREF(a.ref_parrain).nom parrain,
       DEREF(DEREF(a.ref_parrain).ref_parrain).nom parrain_du_parrain
 FROM adherent_table a WHERE VALUE(a) IS OF (ONLY externe_type);
-- Q6.8-Q6.12 aggregates.
SELECT a.num_carte,a.nom,COUNT(em.ref_adherent) nb_prets
 FROM adherent_table a LEFT JOIN emprunt_table em ON REF(a)=em.ref_adherent
 GROUP BY a.num_carte,a.nom;
SELECT em.ref_exemplaire.ref_document.titre,COUNT(*) n FROM emprunt_table em
 GROUP BY em.ref_exemplaire.ref_document.titre ORDER BY n DESC;
SELECT SUM(50*GREATEST(0,TRUNC(NVL(date_retour_reelle,SYSDATE)-date_retour_prevue))) penalites
 FROM emprunt_table;
-- Q6.13-Q6.18 collections.
SELECT a.num_carte,COUNT(t.COLUMN_VALUE) nb_telephones FROM adherent_table a
 LEFT JOIN TABLE(a.tel) t ON 1=1 GROUP BY a.num_carte;
SELECT a.num_carte,t.COLUMN_VALUE FROM adherent_table a,TABLE(a.tel) t;
SELECT d.cote,k.COLUMN_VALUE FROM document_table d,TABLE(d.mots_cles) k;
SELECT d.cote,DEREF(x.ref_auteur).nom,x.role FROM document_table d,TABLE(d.auteurs) x;
SELECT DEREF(x.ref_auteur).nationalite,COUNT(*) FROM document_table d,TABLE(d.auteurs) x
 WHERE x.role='P' GROUP BY DEREF(x.ref_auteur).nationalite;
-- Q6.19-Q6.23 management queries.
SELECT * FROM adherent_table a WHERE a.adresse.ville='Alger';
SELECT num_carte,nom,date_expiration FROM adherent_table
 WHERE date_expiration BETWEEN SYSDATE AND SYSDATE+30;
SELECT code_barres,etat FROM exemplaire_table WHERE etat IN ('MAUVAIS','PERDU');
SELECT a.num_carte,a.nom,COUNT(em.ref_adherent) nb_en_cours FROM adherent_table a
 LEFT JOIN emprunt_table em ON REF(a)=em.ref_adherent AND em.date_retour_reelle IS NULL
 GROUP BY a.num_carte,a.nom;

-- =====================================================================
-- PARTIE D - methods, PL/SQL and triggers
-- =====================================================================
ALTER TYPE document_type ADD MEMBER FUNCTION nbAuteurs RETURN NUMBER CASCADE;
CREATE OR REPLACE TYPE BODY document_type AS
  MEMBER FUNCTION nbAuteurs RETURN NUMBER IS BEGIN RETURN auteurs.COUNT; END;
END;
/
ALTER TYPE adherent_type ADD MEMBER FUNCTION nbEmpruntsEnCours RETURN NUMBER CASCADE;
CREATE OR REPLACE TYPE BODY adherent_type AS
  MEMBER FUNCTION nbEmpruntsEnCours RETURN NUMBER IS n NUMBER;
  BEGIN SELECT COUNT(*) INTO n FROM emprunt_table e
    WHERE e.ref_adherent.num_carte=SELF.num_carte
      AND e.date_retour_reelle IS NULL; RETURN n; END;
END;
/
CREATE OR REPLACE TRIGGER trg_controle_emprunt
BEFORE INSERT ON emprunt_table FOR EACH ROW
DECLARE
  s VARCHAR2(10); exp DATE; dispo CHAR(1);
BEGIN
  SELECT statut,date_expiration INTO s,exp FROM adherent_table a WHERE REF(a)=:NEW.ref_adherent;
  SELECT disponible INTO dispo FROM exemplaire_table e WHERE REF(e)=:NEW.ref_exemplaire;
  IF s<>'ACTIF' OR exp<SYSDATE THEN RAISE_APPLICATION_ERROR(-20001,'Adherent non autorise'); END IF;
  IF dispo<>'O' THEN RAISE_APPLICATION_ERROR(-20002,'Exemplaire indisponible'); END IF;
END;
/
CREATE OR REPLACE TRIGGER trg_controle_quota
AFTER INSERT ON emprunt_table
DECLARE
  n NUMBER; quota NUMBER;
BEGIN
  FOR a IN (SELECT x.num_carte,
                   CASE WHEN VALUE(x) IS OF (ONLY etudiant_type) THEN 3
                        WHEN VALUE(x) IS OF (ONLY enseignant_type) THEN 10
                        ELSE 2 END quota
              FROM adherent_table x) LOOP
    SELECT COUNT(*) INTO n FROM emprunt_table e
     WHERE e.ref_adherent.num_carte=a.num_carte AND e.date_retour_reelle IS NULL;
    IF n>a.quota THEN RAISE_APPLICATION_ERROR(-20003,'Quota depasse'); END IF;
  END LOOP;
END;
/
CREATE OR REPLACE TRIGGER trg_maj_emprunt
AFTER INSERT OR UPDATE OF date_retour_reelle ON emprunt_table FOR EACH ROW
BEGIN
  IF INSERTING THEN
    UPDATE exemplaire_table e SET disponible='N' WHERE REF(e)=:NEW.ref_exemplaire;
  ELSIF :NEW.date_retour_reelle IS NOT NULL THEN
    UPDATE exemplaire_table SET disponible=CASE WHEN :NEW.etat_retour='PERDU' THEN 'N' ELSE 'O' END,
      etat=NVL(:NEW.etat_retour,etat) WHERE REF(e)=:NEW.ref_exemplaire;
  END IF;
END;
/
CREATE OR REPLACE TRIGGER trg_suspension
AFTER UPDATE OF date_retour_reelle ON emprunt_table
DECLARE n NUMBER;
BEGIN
  FOR a IN (SELECT num_carte FROM adherent_table) LOOP
    SELECT COUNT(*) INTO n FROM emprunt_table e
     WHERE e.ref_adherent.num_carte=a.num_carte
       AND e.date_retour_reelle IS NOT NULL
       AND e.date_retour_reelle>e.date_retour_prevue;
    IF n>=3 THEN UPDATE adherent_table x SET statut='SUSPENDU' WHERE x.num_carte=a.num_carte; END IF;
  END LOOP;
END;
/
CREATE OR REPLACE TRIGGER trg_notif_retour
AFTER INSERT OR UPDATE ON emprunt_table FOR EACH ROW
BEGIN
  IF :NEW.date_retour_reelle IS NULL AND :NEW.date_retour_prevue<=SYSDATE+3 THEN
    INSERT INTO notification(num_carte,code_barres,type_notification,message)
    VALUES (:NEW.ref_adherent.num_carte,:NEW.ref_exemplaire.code_barres,
      CASE WHEN :NEW.date_retour_prevue<SYSDATE THEN 'RETARD' ELSE 'RETOUR_PROCHE' END,
      'Echeance de retour du pret');
  END IF;
END;
/
CREATE OR REPLACE TRIGGER trg_notif_abonnement
AFTER INSERT OR UPDATE ON adherent_table FOR EACH ROW
BEGIN
  IF :NEW.date_expiration<=SYSDATE+8 THEN
    INSERT INTO notification(num_carte,type_notification,message)
    VALUES (:NEW.num_carte,CASE WHEN :NEW.date_expiration<SYSDATE THEN 'ABONNEMENT_EXPIRE'
                                ELSE 'ABONNEMENT_PROCHE' END,'Verifier votre abonnement');
  END IF;
END;
/
-- Q7a: safe VARRAY access.
DECLARE v tel_vry_type; BEGIN SELECT tel INTO v FROM adherent_table WHERE num_carte=3;
  IF v.EXISTS(2) AND v(2) IS NOT NULL THEN DBMS_OUTPUT.PUT_LINE(v(2));
  ELSE DBMS_OUTPUT.PUT_LINE('Aucun deuxieme telephone'); END IF;
END;
/

-- =====================================================================
-- PARTIE E - recursive references, statistics, object view
-- =====================================================================
CREATE TYPE categorie_elt_nt_type AS OBJECT (categorie VARCHAR2(15), domaine VARCHAR2(50), nb_prets NUMBER);
/
CREATE TYPE categories_nt_type AS TABLE OF categorie_elt_nt_type;
/
CREATE TYPE mois_elt_vry_type AS OBJECT (mois NUMBER(2), nb_prets_total NUMBER, categories_nt categories_nt_type);
/
CREATE TYPE mois_vry_type AS VARRAY(12) OF mois_elt_vry_type;
/
CREATE TABLE statistiques (annee NUMBER(4), mois_vry mois_vry_type);
INSERT INTO statistiques VALUES
 (2025,mois_vry_type(mois_elt_vry_type(1,2,categories_nt_type(
   categorie_elt_nt_type('ETUDIANT','BDDA',2))),mois_elt_vry_type(2,1,categories_nt_type(
   categorie_elt_nt_type('ENSEIGNANT','ORACLE',1)))));
INSERT INTO statistiques VALUES
 (2026,mois_vry_type(mois_elt_vry_type(1,3,categories_nt_type(
   categorie_elt_nt_type('ETUDIANT','BDDA',2),categorie_elt_nt_type('EXTERNE','ORACLE',1)))));
CREATE TYPE exemplaire_ref_nt_type AS TABLE OF REF exemplaire_type;
/
CREATE TYPE rayon_type AS OBJECT (rayon VARCHAR2(30), exemplaires exemplaire_ref_nt_type);
/
CREATE VIEW rayon_vor OF rayon_type WITH OBJECT IDENTIFIER (rayon) AS
SELECT e.rayon, CAST(MULTISET(SELECT REF(x) FROM exemplaire_table x
  WHERE x.rayon=e.rayon) AS exemplaire_ref_nt_type)
FROM (SELECT DISTINCT rayon FROM exemplaire_table) e;
CREATE TABLE rayon_info (rayon VARCHAR2(30) PRIMARY KEY, responsable VARCHAR2(80));
INSERT INTO rayon_info VALUES ('A1','Documentation');
INSERT INTO rayon_info VALUES ('B2','Periodiques');
-- Q12.1 collection query; Q12.2 traditional relational join.
SELECT r.rayon,DEREF(x.COLUMN_VALUE).code_barres FROM rayon_vor r,TABLE(r.exemplaires) x;
SELECT r.rayon,i.responsable FROM rayon_vor r JOIN rayon_info i ON i.rayon=r.rayon;
COMMIT;
