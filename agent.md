# Agent Guide: University Media Library, Oracle Object-Relational Mini-Project

> Goal: produce **one single, commented, re-runnable `.sql` script** (Parts A to E) plus material for a PDF report. The script must run as-is, in order, in SQL*Plus.

---

## 0. How to use this guide

You are a coding agent. Build the project part by part. After each part, run the script against an Oracle instance (XE 18c/21c/23ai or equivalent) and fix errors before moving on. Do not move to the next part with failing statements.

**Hard rules from the assignment**

1. Everything must be Oracle **object-relational** (object types, inheritance, REF, VARRAY, nested tables, methods, recursive types, object views).
2. Naming: `xxx_type` for types, `xxx_elt_vry_type` for VARRAY element types/VARRAYs, `xxx_elt_nt_type` for nested-table element types/NTs.
3. Abstract supertypes (`document`, `adherent`) are **never instantiated** (`NOT FINAL NOT INSTANTIABLE`). Only subtypes are stored.
4. The script must contain: schema regeneration (DROP TABLE, then DROP TYPE in dependency order) and data regeneration (DELETE).
5. Language of messages/comments: French is fine for the deliverable (it is a French-language course), but identifiers below are kept as in the spec. The user asked for this guide in English; keep code comments in whichever language the user later prefers.
6. Output files:
   - `mediatheque.sql`: single script organised in sections `PARTIE A` … `PARTIE E`.
   - `report_notes.md`: design choices + list of screenshots/tests to capture (the PDF report and UML diagram are produced by the student; you supply a PlantUML/Mermaid source for the class diagram).

**Suggested script skeleton**

```
-- PARTIE 0  : (as SYSTEM) create user MASTER1
-- PARTIE A0 : regeneration (DROP ... ) + data reset (DELETE ...)
-- PARTIE A  : types, tables, constraints, inserts
-- PARTIE B  : manipulations (Q5 a-f)
-- PARTIE C  : queries (Q6, 23 queries)
-- PARTIE D  : PL/SQL blocks, methods, triggers
-- PARTIE E  : recursive type, multi-level collections, object view
```

> Tip: put `SET SERVEROUTPUT ON SIZE UNLIMITED`, `SET DEFINE OFF`, `SET LINESIZE 200`, `SET PAGESIZE 100` at the top. End every PL/SQL unit with `/` on its own line. After each `CREATE ... TYPE BODY / TRIGGER / PROCEDURE` add `SHOW ERRORS` during development.

---

## 1. Domain summary (what the data model must capture)

### 1.1 Documents (abstract supertype, 3 concrete subtypes)

Common attributes: `cote` (PK), `titre`, `annee_edition`, `editeur`, `langue`, `nb_pages`, `date_acquisition`, `prix_acquisition`, `mots_cles` (VARRAY of max **5**), `auteurs` (nested table, see 1.2).

| Subtype | Specific attributes |
|---|---|
| Livre | `isbn` (unique), `collection`, `num_edition` |
| Revue | `issn` (unique), `periodicite`, `volume`, `numero` |
| These (thèse/mémoire) | `diplome`, `etablissement_soutenance`, `specialite`, `date_soutenance` |

### 1.2 Authors and the document-author link

- `auteur_type`: `num_auteur` (PK), `nom`, `prenom`, `nationalite`, `date_naissance`. Table `auteur_table`.
- Many-to-many document ↔ author with an **association attribute** `role` ∈ {`P` principal, `C` co-author, `D` thesis director, `T` translator}.
- Implementation: a **nested table** inside the document type, element type `auteur_elt_nt_type(ref_auteur REF auteur_type, role CHAR(1))`.

### 1.3 Copies (exemplaires)

`code_barres` (unique/PK), `date_mise_rayon`, `rayon`, `etat` ∈ {BON, MOYEN, MAUVAIS, PERDU}, `disponible` ∈ {O, N}, `ref_document REF document_type` (NOT NULL).

### 1.4 Members (adherents): abstract supertype, 3 concrete subtypes

Common: `num_carte` (PK/unique), `nom`, `prenom`, `date_naissance`, `adresse` (object: `num_rue`, `rue`, `ville`, `cp`), `tel` (VARRAY(3) of VARCHAR2: fixe, portable1, portable2; elements may be NULL), `email`, `date_inscription`, `date_expiration`, `statut` ∈ {ACTIF, SUSPENDU} default `ACTIF`.

| Subtype | Specific attributes | Quota | Loan duration |
|---|---|---|---|
| Etudiant | `matricule`, `niveau`, `filiere` | 3 | 15 days |
| Enseignant | `grade`, `departement` | 10 | 30 days |
| Externe | `num_piece_identite`, `cotisation_annuelle` (+ mandatory sponsor `ref_parrain`) | 2 | 7 days |

### 1.5 Loans (emprunts)

Attributes: `ref_adherent`, `ref_exemplaire` (both NOT NULL), `date_emprunt` (DEFAULT SYSDATE), `date_retour_prevue` (> `date_emprunt`), `date_retour_reelle` (NULL until returned), `etat_retour`.
A copy can be borrowed many times over time, **never by two members simultaneously**.

### 1.6 Business rules

- Late penalty: **50 DA/day**.
- Degraded return: MOYEN → 500 DA; MAUVAIS → 2000 DA; PERDU → `prix_acquisition` of the document + 1000 DA.
- Suspension: after **3 late returns** the member becomes SUSPENDU automatically. A suspended member, or one with an expired subscription, cannot borrow.
- Notifications (table `Notification`): 3 days before `date_retour_prevue`, and again when overdue; 8 days before subscription expiry, and again when expired.
- Monthly loan statistics: per year, per month, number of loans per member category broken down by domain (main keyword).

---

## 2. Recommended design decisions (state these in the report)

1. **Single-table-per-hierarchy**: `document_table OF document_type` and `adherent_table OF adherent_type` hold subtype rows (substitutability). Insert with constructors of the subtypes only.
2. **Reference columns** use `REF` with `SCOPE IS` (or a `REFERENTIAL` constraint via `REFERENCES`) plus `CHECK (ref_x IS NOT NULL)`, as the assignment requires. Note: **`ref_parrain` must stay nullable** (drop_adherent sets it to NULL; non-externes have none). Enforce "an Externe must have a sponsor" through a trigger or a CHECK on the subtype rather than NOT NULL on the shared column.
3. **Sponsor attribute placement**: the spec (Part E, Q10) asks to add `ref_Parrain REF adherent_type` to the adherent type with `ALTER TYPE ... CASCADE`. But Part A (Q4) inserts an externe with a sponsor, so the attribute has to exist before. **Recommended**: in Part A, create the types, then immediately run `ALTER TYPE adherent_type ADD ATTRIBUTE ref_parrain REF adherent_type CASCADE;` before creating tables. In Part E show the recursive-type updates and the double-dot query, and mention in the report that the ALTER was executed early so Part A data could include a sponsored externe. (Alternative, if the lecturer insists on the literal order: insert externes with sponsor `NULL` in Part A and perform the sponsor UPDATEs in Part E.)
4. **Constraint on subtype attributes** (`isbn`, `issn`): try `ALTER TABLE document_table ADD CONSTRAINT uq_isbn UNIQUE (isbn)`; if Oracle rejects it, use a unique function-based index on `TREAT(VALUE(d) AS livre_type).isbn` or on the hidden column, or enforce with a trigger. Test and document whichever works.
5. **Notifications by time cannot be triggered by time alone.** Oracle triggers fire on DML. Implement notification triggers so they fire on DML (INSERT/UPDATE of `emprunt_table` / `adherent_table`), and add a procedure `generer_notifications` run by `DBMS_SCHEDULER` (or called manually in the demo), which touches the relevant rows (`UPDATE ... SET col = col`) or directly inserts notifications. Explain this in the report.
6. **Mutating table (ORA-04091)**: row-level triggers on `emprunt_table` that query `emprunt_table` (quota, simultaneous loans) will fail on multi-row DML. Use a **compound trigger** (collect keys in `AFTER EACH ROW`, process in `AFTER STATEMENT`) or restrict checks to single-row INSERT ... VALUES and document it. Prefer the compound trigger.
7. **Statistiques** (Part E) are a separate table with multi-level collections; they are not derived live from loans (insert sample data for two years).

---

## 3. Part A: Design and schema creation

### Q1: UML class diagram

Produce a Mermaid or PlantUML source (and ask the student to render and paste it into the report). It must show:

- Inheritance: `Document` (abstract) → `Livre`, `Revue`, `These`; `Adherent` (abstract) → `Etudiant`, `Enseignant`, `Externe`.
- Associations with cardinalities:
  - `Document 1 — 1..* Exemplaire`
  - `Document 1..* — 1..* Auteur` with **association class** `Role` (P/C/D/T)
  - `Adherent 1 — 0..* Emprunt 0..* — 1 Exemplaire` (**Emprunt as an association class**, or an n-ary association Adherent–Exemplaire with attributes)
  - Recursive association `Externe 0..* — 1 Adherent` (sponsor / *parrain*)
- Methods on classes (see Part D, Q8).

### Q2: User `MASTER1`

Run as `SYSTEM`/DBA:

```sql
CREATE USER master1 IDENTIFIED BY master1 DEFAULT TABLESPACE users TEMPORARY TABLESPACE temp;
GRANT CREATE SESSION, CREATE TYPE, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE,
      CREATE TRIGGER, CREATE SEQUENCE, CREATE JOB TO master1;
ALTER USER master1 QUOTA UNLIMITED ON users;
-- Optional: GRANT EXECUTE ON DBMS_SCHEDULER, DBMS_OUTPUT TO master1;
CONNECT master1/master1
```

(Adjust the tablespace name to the target database, e.g. `USERS` or `DATA`.)

### Q3: Types and tables

**Creation order (dependencies matter):**

1. `adresse_type`
2. `tel_elt_vry_type` / VARRAY: `CREATE TYPE tel_vry_type AS VARRAY(3) OF VARCHAR2(20)`
3. `motcle_vry_type`: `VARRAY(5) OF VARCHAR2(50)`
4. `auteur_type` (+ table `auteur_table`)
5. `auteur_elt_nt_type AS OBJECT (ref_auteur REF auteur_type, role CHAR(1))`; `auteur_nt_type AS TABLE OF auteur_elt_nt_type`
6. `document_type` (NOT FINAL NOT INSTANTIABLE) with `MEMBER` method **specs** added later via `ALTER TYPE ... CASCADE`; subtypes `livre_type`, `revue_type`, `these_type` (`UNDER document_type`)
7. `exemplaire_type` (needs REF document_type)
8. `adherent_type` (NOT FINAL NOT INSTANTIABLE) + subtypes `etudiant_type`, `enseignant_type`, `externe_type`; then `ALTER TYPE adherent_type ADD ATTRIBUTE ref_parrain REF adherent_type CASCADE`
9. `emprunt_type` (REF adherent_type, REF exemplaire_type)
10. `notification` table (relational is fine): `id`, `type_notif`, `ref/num`, `message`, `date_notif`

**Starter DDL (adapt, do not copy blindly)**

```sql
CREATE OR REPLACE TYPE adresse_type AS OBJECT (
  num_rue NUMBER, rue VARCHAR2(60), ville VARCHAR2(40), cp VARCHAR2(10));
/
CREATE OR REPLACE TYPE tel_vry_type AS VARRAY(3) OF VARCHAR2(20);
/
CREATE OR REPLACE TYPE motcle_vry_type AS VARRAY(5) OF VARCHAR2(50);
/
CREATE OR REPLACE TYPE auteur_type AS OBJECT (
  num_auteur NUMBER, nom VARCHAR2(40), prenom VARCHAR2(40),
  nationalite VARCHAR2(30), date_naissance DATE);
/
CREATE TABLE auteur_table OF auteur_type (CONSTRAINT pk_auteur PRIMARY KEY (num_auteur));

CREATE OR REPLACE TYPE auteur_elt_nt_type AS OBJECT (ref_auteur REF auteur_type, role CHAR(1));
/
CREATE OR REPLACE TYPE auteur_nt_type AS TABLE OF auteur_elt_nt_type;
/
CREATE OR REPLACE TYPE document_type AS OBJECT (
  cote VARCHAR2(20), titre VARCHAR2(200), annee_edition NUMBER(4),
  editeur VARCHAR2(80), langue VARCHAR2(20), nb_pages NUMBER,
  date_acquisition DATE, prix_acquisition NUMBER(10,2),
  mots_cles motcle_vry_type, auteurs auteur_nt_type
) NOT FINAL NOT INSTANTIABLE;
/
CREATE OR REPLACE TYPE livre_type UNDER document_type (
  isbn VARCHAR2(20), collection VARCHAR2(60), num_edition NUMBER);
/
-- revue_type (issn, periodicite, volume, numero), these_type (diplome, etablissement, specialite, date_soutenance) ...
```

Tables:

```sql
CREATE TABLE document_table OF document_type (
  CONSTRAINT pk_document PRIMARY KEY (cote),
  CONSTRAINT ck_prix CHECK (prix_acquisition > 0)
) NESTED TABLE auteurs STORE AS auteurs_ntab;

ALTER TABLE auteurs_ntab ADD CONSTRAINT ck_role CHECK (role IN ('P','C','D','T'));
ALTER TABLE auteurs_ntab ADD CONSTRAINT ck_ref_auteur CHECK (ref_auteur IS NOT NULL);
-- optionally: ADD SCOPE FOR (ref_auteur) IS auteur_table
```

Other tables to create with required constraints:

| Table | Constraints to include |
|---|---|
| `exemplaire_table OF exemplaire_type` | PK/UNIQUE `code_barres`; `etat IN ('BON','MOYEN','MAUVAIS','PERDU')`; `disponible IN ('O','N')`; `CHECK (ref_document IS NOT NULL)`; `SCOPE IS document_table` / referential integrity |
| `adherent_table OF adherent_type` | PK `num_carte`; `statut IN ('ACTIF','SUSPENDU')` and `DEFAULT 'ACTIF'`; `date_expiration > date_inscription` (optional); `ref_parrain` scoped to `adherent_table` and nullable |
| `emprunt_table OF emprunt_type` | `date_emprunt DEFAULT SYSDATE`; `CHECK (date_retour_prevue > date_emprunt)`; `CHECK (ref_adherent IS NOT NULL)`, `CHECK (ref_exemplaire IS NOT NULL)`; `etat_retour` domain; ref scoping |

Provide also:

- **Regeneration script**: `DROP TABLE emprunt_table; DROP TABLE exemplaire_table; DROP TABLE adherent_table; DROP TABLE document_table; DROP TABLE auteur_table; DROP TABLE notification; ...` then `DROP TYPE` in reverse dependency order (`... FORCE` where needed, subtypes before supertypes). Wrap in anonymous blocks that ignore "does not exist" errors (`EXCEPTION WHEN OTHERS THEN NULL`) so the script is re-runnable.
- **Data regeneration**: `DELETE FROM emprunt_table; DELETE FROM exemplaire_table; DELETE FROM document_table; DELETE FROM adherent_table; DELETE FROM auteur_table;` (children first).

### Q4: Minimum test data

| Entity | Quantity / requirements |
|---|---|
| Adherents | 6: 2 `etudiant_type`, 2 `enseignant_type`, 2 `externe_type` (one externe sponsored by an enseignant). Phone VARRAYs: mix of full, partially filled, NULL elements, e.g. `tel_vry_type('0555..', NULL, '0770..')`, `tel_vry_type()` (empty), `tel_vry_type('0555..')` |
| Authors | 5 |
| Documents | 8: 4 livres, 2 revues, 2 thèses, each with `motcle_vry_type(...)` (include the keyword `'BASES DE DONNEES'` in at least two) |
| Document authors | nested table entries with varied roles (P, C, D for theses, T for translated books) built with `SELECT REF(a) FROM auteur_table a WHERE ...` |
| Copies | 15 (mix of states and availability; at least 2 MAUVAIS/PERDU) |
| Loans | 12 total: ≥3 late (not returned, `date_retour_prevue < SYSDATE`), 2 returned with degraded state (MOYEN/MAUVAIS), 2 with `date_retour_prevue` in ≈3 days. Use `SYSDATE - n`, `SYSDATE + n`; refs via `(SELECT REF(a) FROM adherent_table a WHERE a.num_carte = 1)` |

Insertion pattern:

```sql
INSERT INTO document_table VALUES (
  livre_type('D001','Bases de donnees relationnelles',2019,'Eyrolles','FR',420,
             DATE '2020-01-15', 6500, motcle_vry_type('BASES DE DONNEES','SQL'),
             auteur_nt_type(
               auteur_elt_nt_type((SELECT REF(a) FROM auteur_table a WHERE a.num_auteur=1),'P')),
             '978-2-1234-5678-9','Informatique',3));
```

Keep **load order** so refs resolve: auteurs → documents → exemplaires → adherents → emprunts. Make sure inserts of loans respect the loan rules (or insert them before enabling the triggers, then enable).

> **Trigger interplay:** the BEFORE INSERT check trigger will reject some seed loans (quota, availability). Either insert seed data before creating Part D triggers, or temporarily `ALTER TRIGGER ... DISABLE` around the seed inserts.

---

## 4. Part B: Manipulations (Q5)

| # | Task | Notes |
|---|---|---|
| a | Insert adherent 99, `MEHIDI`, étudiant, VARRAY with **one** element | `tel_vry_type('0550000000')` |
| b | Insert a loan for adherent 99 **without** `date_emprunt` | Use column list: `INSERT INTO emprunt_table (ref_adherent, ref_exemplaire, date_retour_prevue) VALUES (...)`. Show that `date_emprunt` = SYSDATE. Comment: the object constructor `emprunt_type(...)` can't be used when not all attributes are given, so use column-list insert. |
| c | Add a second author to a document | `INSERT INTO TABLE (SELECT d.auteurs FROM document_table d WHERE d.cote='D001') VALUES (auteur_elt_nt_type((SELECT REF(a) ...),'C'));` |
| d | Update sponsor of an externe | `UPDATE adherent_table a SET a.ref_parrain = (SELECT REF(p) ...) WHERE a.num_carte = <externe>` |
| e | Write & test `change_Portable(paramnum IN NUMBER, paramtel IN VARCHAR2)` | Show table before/after. Logic: select `tel` into a local VARRAY; if `COUNT < 2` → `EXTEND` until position 2 exists (respect `LIMIT = 3`); set `tel(2) := paramtel`; `UPDATE`. Handle `NO_DATA_FOUND`. |
| f | Write & test `drop_adherent(paramnum IN NUMBER)` | In a transaction: `UPDATE adherent_table SET ref_parrain = NULL WHERE ref_parrain = (REF of adherent)`; `DELETE FROM emprunt_table WHERE ref_adherent = ...`; `DELETE FROM adherent_table WHERE num_carte = paramnum`; `COMMIT`; on error `ROLLBACK`. List affected objects (member, loans, sponsored externes) before/after. Test on adherent 99. |

Also create the cataloged procedure **`ajout_adherent`** and the two cataloged functions from "Éléments à programmer":

- `nb_exemplaires_disponibles RETURN NUMBER` (count where `disponible='O'`).
- `ville_adherent(paramnum IN NUMBER) RETURN VARCHAR2` (return `a.adresse.ville`; handle NO_DATA_FOUND).

> Oracle gotcha: you cannot compare REFs with `=` against a subquery result of different type in some contexts; use `WHERE a.ref_parrain = (SELECT REF(p) FROM adherent_table p WHERE p.num_carte = x)`, and use `DEREF`/dot-notation (`e.ref_document.titre`) for navigation.

---

## 5. Part C: SQL queries (Q6, 23 queries)

Write each query with a comment `-- Q6.n` and a one-line explanation. Hints:

**Simple**
1. Members without phones: `SELECT num_carte, nom, prenom, adresse, email, ... FROM adherent_table` (omit `tel`).
2. Books, then reviews, then theses, each `ORDER BY annee_edition DESC`. Use `TREAT(VALUE(d) AS livre_type)` or `WHERE VALUE(d) IS OF (ONLY livre_type)`; three separate queries (or `UNION ALL`).
3. `WHERE prix_acquisition > 5000`.

**Reference navigation (dot notation)**
4. `SELECT e.code_barres, e.rayon, e.ref_document.titre, e.ref_document.editeur FROM exemplaire_table e`.
5. Current loans of a given member (`date_retour_reelle IS NULL`) with `em.ref_exemplaire.ref_document.titre`.
6. Overdue: `date_retour_prevue < SYSDATE AND date_retour_reelle IS NULL`, days late = `TRUNC(SYSDATE - date_retour_prevue)`.
7. Externes: `TREAT(VALUE(a) AS externe_type).ref_parrain.nom`, then the sponsor's sponsor via double dot notation. (If dot notation through `TREAT` is not accepted, use a subquery/`DEREF` or a join on `REF`.)
8. Members who never borrowed: version 1 `NOT IN (SELECT em.ref_adherent ...)`, version 2 `LEFT JOIN` on `REF(a) = em.ref_adherent` with `IS NULL`. Beware NULLs with `NOT IN`.

**Aggregates**
9. `LEFT JOIN` + `COUNT(em.ref_adherent)` grouped by member.
10. Most-borrowed documents via `HAVING COUNT(*) = (SELECT MAX(COUNT(*)) FROM ... GROUP BY ...)`.
11. Per category: use `TREAT`/`VALUE`/`IS OF`; count members and average number of loans per member (consider members with zero loans).
12. Total late penalties per member: `SUM(50 * GREATEST(0, TRUNC(NVL(date_retour_reelle, SYSDATE) - date_retour_prevue)))`.

**Collections (TABLE operator)**
13. Phones count for member 1: `SELECT COUNT(*) FROM TABLE(SELECT tel FROM adherent_table WHERE num_carte=1)`; then per member: `FROM adherent_table a, TABLE(a.tel) t GROUP BY a.num_carte`. Explain: `COUNT(*)` counts all array slots including NULLs; `COUNT(t.COLUMN_VALUE)` counts only non-NULL values. (For a VARRAY of scalars the column is `COLUMN_VALUE`; alias it, e.g. `numTel`.)
14. Phone lists: `SELECT a.num_carte, t.COLUMN_VALUE FROM adherent_table a, TABLE(a.tel) t`. (Use `LEFT JOIN TABLE(...)`/`(+)` to keep members with empty arrays if desired.)
15. Keywords per document; documents with keyword `'BASES DE DONNEES'` (`WHERE 'BASES DE DONNEES' IN (SELECT COLUMN_VALUE FROM TABLE(d.mots_cles))` or join).
16. Authors of document with a given cote: (a) first TABLE form `FROM TABLE(SELECT d.auteurs FROM document_table d WHERE d.cote=...)`; (b) second form with correlated `TABLE(d.auteurs)` for all docs; (c) nested cursor `CURSOR(SELECT ... FROM TABLE(d.auteurs))`. Dereference authors with `DEREF(x.ref_auteur).nom` or `x.ref_auteur.nom`.
17. Principal authors (`role='P'`) with nationality: join the nested table with `auteur_table` via `a.nationalite` or `REF(a) = x.ref_auteur`.
18. Documents per author: group by `DEREF(x.ref_auteur).num_auteur`.

**Management**
19. Members by city: `WHERE a.adresse.ville = :ville` (or group by city).
20. Subscriptions expiring within 30 days: `date_expiration BETWEEN SYSDATE AND SYSDATE+30`.
21. Copies with `etat IN ('MAUVAIS','PERDU')`.
22. Members over quota: compare count of non-returned loans with `quotaMax` (CASE over category via `VALUE`/`IS OF`, or use the method once defined; place this query after Part D methods or hardcode 3/10/2).
23. Delete expired externes (> 1 year): first `DELETE FROM emprunt_table WHERE ref_adherent IN (SELECT REF(a) ...)`, null out `ref_parrain` pointing to them, then delete members. Do in a transaction (`COMMIT`/`ROLLBACK`).

---

## 6. Part D: PL/SQL

### Q7: Anonymous blocks

| Block | Requirements |
|---|---|
| a | Show 2nd element of `tel` for member 3. If `tel.COUNT < 2` or element is NULL → friendly message. Use `tel.EXISTS(2)` and `IS NULL` checks. Handle `SUBSCRIPT_BEYOND_COUNT` / `NO_DATA_FOUND`. |
| b | Same with a cursor for members having ≥1 loan (`WHERE EXISTS` / `IN`), safely handle short VARRAYs. |
| c | **Parameterised cursor** `(p_jours NUMBER)` listing overdue loans with delay > p_jours, member, title, penalty. Handle `NO_DATA_FOUND` and user-defined `aucun_retard EXCEPTION` (raise if cursor returned nothing). |
| d | Extend the keyword VARRAY of a document: `SELECT mots_cles INTO v ...`; check `v.COUNT < v.LIMIT` before `EXTEND`; refuse the 6th keyword with a message; `v(v.LAST) := 'NEW'`; `UPDATE` table. |
| e | Add an author to a document's nested table: `SELECT auteurs INTO v_aut ...`; `v_aut.EXTEND; v_aut(v_aut.LAST) := auteur_elt_nt_type(ref, role)`; `UPDATE document_table SET auteurs = v_aut WHERE cote = ...`. |

### Q8: Methods

Process: `ALTER TYPE document_type ADD MEMBER FUNCTION ... CASCADE;` → `CREATE OR REPLACE TYPE BODY ...`. **Because the supertype is NOT INSTANTIABLE, declare abstract-ish methods as `NOT INSTANTIABLE MEMBER FUNCTION` where subtypes must implement them, or implement them in the supertype body when behaviour is common.** Test each in SQL (`SELECT VALUE(d)... d.nbExemplaires()` — note method calls require a table alias) and in PL/SQL (use `SELECT VALUE(d) INTO v FROM ...` and `TREAT`/`VALUE()`).

| # | Type | Method | Behaviour |
|---|---|---|---|
| a | document | `nbExemplaires`, `nbDisponibles` | `SELECT COUNT(*) FROM exemplaire_table e WHERE e.ref_document.cote = SELF.cote` (+ `disponible='O'`) |
| b | document | `nbAuteurs` and **overloaded** `nbAuteurs(roleparam IN CHAR)` | `SELF.auteurs.COUNT`; filtered version loops or `SELECT COUNT(*) FROM TABLE(SELF.auteurs) WHERE role = roleparam` |
| c | document | `estAuteur(numaut NUMBER, roleparam CHAR) RETURN BOOLEAN` | scan nested table, deref author number |
| d | document | `supprimeAuteur(numaut NUMBER)` (MEMBER PROCEDURE) | `DELETE FROM TABLE(SELECT d.auteurs ...)` or rebuild collection; raise/print anomaly if absent. Note: a MEMBER procedure changing `SELF` needs `SELF IN OUT`; typically do the DML in the table instead |
| e | adherent | `supprimeTel(indice NUMBER)` | `tel.DELETE` is not supported on VARRAY except `DELETE`-all/`TRIM`; set the element to NULL or rebuild the array; if no phone at that index print message |
| f | adherent | `nbEmpruntsEnCours`, `quotaMax` (OVERRIDING in each subtype: 3 / 10 / 2), `dureePret` (15 / 30 / 7) | `quotaMax`/`dureePret` declared `NOT INSTANTIABLE MEMBER FUNCTION` in `adherent_type` and overridden with `OVERRIDING MEMBER FUNCTION` in subtypes (or `MEMBER FUNCTION` implemented in each subtype body) → polymorphism demo |
| g | adherent | `peutEmprunter RETURN BOOLEAN` | `statut='ACTIF' AND date_expiration >= SYSDATE AND nbEmpruntsEnCours < quotaMax` |
| h | emprunt | `calculePenalite RETURN NUMBER` | late days × 50 + degraded (MOYEN 500, MAUVAIS 2000) + lost (prix_acquisition + 1000). Use `DEREF(ref_exemplaire)` and `DEREF(...ref_document)` |
| i | adherent | `passeEmprunt(codebarre VARCHAR2)` | find copy (`NO_DATA_FOUND` → "exemplaire inconnu"), check `peutEmprunter`, insert loan with `date_retour_prevue = SYSDATE + dureePret`, update availability. `PRAGMA EXCEPTION_INIT(e_ref_null, -1400)` (or the ORA code for CHECK/NOT NULL violation actually observed, e.g. -2290 for CHECK) for NOT NULL on references. Test: valid, suspended member, quota exceeded, non-existent copy |
| j | adherent/emprunt | `passeRetour(codebarre VARCHAR2, etat VARCHAR2)` | set `date_retour_reelle=SYSDATE`, `etat_retour`, update copy `etat` and `disponible='O'` (unless PERDU), print penalty via `calculePenalite`, check suspension rule (3 late returns) |
| k | adherent | `afficheHistorique` | cursor over member's loans, print each with title, dates, penalty, then total |
| l | document | `STATIC PROCEDURE retireDocument(cote VARCHAR2)` | print counts of copies and loans concerned; delete loans of copies → copies → document; handle missing document; `COMMIT`/`ROLLBACK`, `WHEN OTHERS`. Test on one book, one thesis, plus error cases |

> **Common pitfall**: methods in a type body that query `emprunt_table` while also called from a trigger on `emprunt_table` can cause mutating-table errors. Keep trigger logic independent or use compound triggers.

### Q9: Triggers

For **each** trigger document: event, timing (BEFORE/AFTER), level (row/statement), a test dataset and expected result.

| Trigger | Event / timing / level | Logic |
|---|---|---|
| `trg_notif_retour` | `AFTER INSERT OR UPDATE ON emprunt_table` (row) | If `date_retour_reelle IS NULL` and `date_retour_prevue - SYSDATE <= 3` and ≥ 0 → insert "retour proche". If `date_retour_prevue < SYSDATE` → insert "retard". Avoid duplicates (check existing notification). Pair with a scheduled procedure (see §2.5). |
| `trg_notif_abonnement` | `AFTER INSERT OR UPDATE ON adherent_table` (row) | 8 days before `date_expiration` → notification; after expiry → notification |
| `trg_controle_emprunt` | `BEFORE INSERT ON emprunt_table` | Raise `RAISE_APPLICATION_ERROR(-20001..)` if the member is SUSPENDU, subscription expired, quota reached, or copy not available (`disponible='N'`). Use a compound trigger to avoid ORA-04091 on quota counting |
| `trg_maj_emprunt` | `AFTER INSERT ON emprunt_table` | Set copy `disponible='N'`; (for returns) `AFTER UPDATE OF date_retour_reelle` sets `disponible='O'` (or keeps 'N' if PERDU) |
| `trg_suspension` | `AFTER UPDATE OF date_retour_reelle` (compound) | After a late return, count the member's late loans; if ≥ 3 → `UPDATE adherent_table SET statut='SUSPENDU'` |
| (optional) `trg_externe_parrain` | `BEFORE INSERT/UPDATE ON adherent_table` | Externe must have non-null sponsor |

---

## 7. Part E: Advanced object features

### Q10: Recursive type
- `ALTER TYPE adherent_type ADD ATTRIBUTE ref_parrain REF adherent_type CASCADE` (see decision 3 in §2).
- `UPDATE` sponsors; query returning, for each externe: name, sponsor name, sponsor's sponsor name (`TREAT(VALUE(a) AS externe_type).ref_parrain.nom` and `....ref_parrain.ref_parrain.nom`).

### Q11: Multi-level collections

```sql
CREATE TYPE categorie_elt_nt_type AS OBJECT (categorie VARCHAR2(15), domaine VARCHAR2(50), nb_prets NUMBER);
/
CREATE TYPE categories_nt_type AS TABLE OF categorie_elt_nt_type;
/
CREATE TYPE mois_elt_vry_type AS OBJECT (mois NUMBER(2), nb_prets_total NUMBER, categories_nt categories_nt_type);
/
CREATE TYPE mois_vry_type AS VARRAY(12) OF mois_elt_vry_type;
/
CREATE TABLE statistiques (annee NUMBER(4), mois_vry mois_vry_type)
  NESTED TABLE ... -- nested table inside VARRAY element: Oracle stores it in the VARRAY's storage; for object-in-varray with nested table you need 
  ;                -- "VARRAY mois_vry STORE AS LOB" or nested-table storage clause as supported by your version; test and adapt.
```

- Insert data for 2 years (at least several months, several category/domain rows).
- PL/SQL block: read VARRAY, `EXTEND` for a new month, build and attach a nested table (`categories_nt_type(...)` with `EXTEND`), update the table.
- Query total loans by category across all months: `TABLE(s.mois_vry)` then `TABLE(m.categories_nt)`, `GROUP BY categorie ORDER BY SUM(nb_prets) DESC`.

> Oracle restriction: a nested table inside a VARRAY element needs care (storage clause); if rejected, test whether the collection nesting works with `STORE AS` on the nested column; document the working form.

### Q12: Object view `Rayon_VOR`
- Define `rayon_type(rayon VARCHAR2, exemplaires exemplaire_ref_nt_type)` where the NT is `TABLE OF REF exemplaire_type` (or of exemplaire objects).
- `CREATE VIEW Rayon_VOR OF rayon_type WITH OBJECT IDENTIFIER (rayon) AS SELECT e.rayon, CAST(MULTISET(SELECT MAKE_REF(...) / REF(x) FROM exemplaire_table x WHERE x.rayon = e.rayon) AS exemplaire_ref_nt_type) FROM (SELECT DISTINCT rayon FROM exemplaire_table) e;`
- Two TABLE queries: (1) list copies of a given rayon; (2) a **traditional join** with a relational table (e.g., join the view's collection with `notification` or a small relational `rayon_info` table).

---

## 8. Test & demo checklist (for the 10-minute oral)

- [ ] Script runs end-to-end from scratch (including drop/regenerate) without errors.
- [ ] All Part A constraints rejected on purpose (bad role, negative price, return date before borrow date, NULL ref).
- [ ] Triggers: suspended member rejected; expired subscription rejected; quota exceeded rejected (3 for étudiant, 10 for enseignant, 2 for externe); unavailable copy rejected; return updates availability; third late return suspends member; notifications created.
- [ ] Methods tested in SQL and PL/SQL (including polymorphic `quotaMax`/`dureePret`).
- [ ] `passeEmprunt` tests: valid / suspended / quota exceeded / unknown copy.
- [ ] `retireDocument` on a book, a thesis, and a non-existent cote.
- [ ] Capture screenshots for every test (for the PDF report).

## 9. Common Oracle pitfalls (read before coding)

- `NOT INSTANTIABLE` types cannot be constructed; always insert via subtype constructors.
- A table of a supertype can store subtypes; querying subtype attributes needs `TREAT(VALUE(x) AS subtype)` or `VALUE(x) IS OF (ONLY subtype)`.
- Method calls need a **table alias** (`d.nbAuteurs()`).
- `ALTER TYPE ... ADD ... CASCADE` is needed to propagate to dependent tables/types; if body already exists, recompile the body.
- DROP TYPE fails while dependants exist; drop tables first, then subtypes, then supertypes (`FORCE` if necessary).
- REF comparison: use `REF(a) = em.ref_adherent`; REFs can dangle after deletes (`IS DANGLING`); that is why `drop_adherent` deletes the loans first.
- `NOT IN` with NULL subquery results returns no rows; filter NULLs.
- VARRAY elements can be NULL; the VARRAY can be partially filled; always check `COUNT`, `LIMIT`, and `EXISTS`.
- Row-level triggers must not read the table they fire on (ORA-04091): use compound triggers.
- `SYSDATE` arithmetic returns fractional days: wrap with `TRUNC`.
- Never use `COMMIT` inside a trigger; procedures called by triggers should not either.

## 10. Deliverables recap

1. `mediatheque.sql`: one file, sections A to E, fully re-runnable, commented.
2. UML diagram source (Mermaid/PlantUML) + `report_notes.md` (design decisions from §2, test table from §8, screenshot list).
3. Oral demo script (ordered list of statements to run for triggers and methods).

**Deadline: 02/12/2026.** Late reports are penalised; not handing in the report gives zero on the theory part; plagiarism gives zero to both groups.