-- shuilu_portable (台灣水鹿可攜版) 0.1.0 — Portable Verification Suite (PG 14-19)
-- Usage: psql -X -d DB -v schema=shuilu_portable -f tests/verify_portable.sql
\set ON_ERROR_STOP on

BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SET LOCAL search_path = :schema, pg_catalog;

DO $$
DECLARE
    v_cnt int;
    v_bad int;
    v_res jsonb;
    v_num numeric;
    v_state text;
    v_passed int := 0;
BEGIN
    -- =========================================================================
    -- 0. Catalog audit: 16/16 IMMUTABLE (i) + PARALLEL SAFE (s) + STRICT (t)
    -- =========================================================================
    SELECT count(*),
           count(*) FILTER (WHERE provolatile <> 'i' OR proparallel <> 's' OR NOT proisstrict)
      INTO v_cnt, v_bad
      FROM pg_proc
     WHERE pronamespace = current_schema()::regnamespace AND proname LIKE 'shuilu_%';

    IF v_cnt <> 16 OR v_bad <> 0 THEN
        RAISE EXCEPTION '00 Catalog audit failed: count=%, bad=%', v_cnt, v_bad;
    END IF;
    SELECT count(*) INTO v_bad
      FROM pg_depend d
      JOIN pg_proc p ON p.oid = d.objid
      LEFT JOIN pg_proc rp ON d.refclassid = 'pg_proc'::regclass AND rp.oid = d.refobjid
      LEFT JOIN pg_namespace rn ON rn.oid = rp.pronamespace
     WHERE p.pronamespace = current_schema()::regnamespace
       AND d.refclassid = 'pg_proc'::regclass
       AND rn.nspname IS DISTINCT FROM 'pg_catalog';
    IF v_bad <> 0 THEN
        RAISE EXCEPTION '00 Dependency audit failed: non-pg_catalog proc deps=%', v_bad;
    END IF;
    v_passed := v_passed + 1;

    -- =========================================================================
    -- Group A: Taiwan Official IDs & UBN (5 functions)
    -- =========================================================================
    -- A1. shuilu_tw_national_id_valid (valid, lowercase+trim, invalid checksum, invalid gender)
    IF NOT shuilu_tw_national_id_valid('A123456789')
       OR NOT shuilu_tw_national_id_valid('  a123456789  ')
       OR NOT shuilu_tw_national_id_valid('F200000008')
       OR shuilu_tw_national_id_valid('A123456788')
       OR shuilu_tw_national_id_valid('A323456789')
       OR shuilu_tw_national_id_valid('A12345678') THEN
        RAISE EXCEPTION 'A1 shuilu_tw_national_id_valid failed';
    END IF;
    v_passed := v_passed + 1;

    -- A2. shuilu_tw_national_id_parse (valid Taipei male)
    v_res := shuilu_tw_national_id_parse(' a123456789 ');
    IF (v_res->>'valid')::boolean IS NOT TRUE
       OR v_res->>'normalized' <> 'A123456789'
       OR v_res->>'area_code' <> 'A'
       OR v_res->>'area_name' <> '臺北市'
       OR v_res->>'gender' <> 'male'
       OR v_res->'reason' <> 'null'::jsonb THEN
        RAISE EXCEPTION 'A2 parse valid mismatch: %', v_res;
    END IF;
    v_passed := v_passed + 1;

    -- A3. shuilu_tw_national_id_parse (legacy county Y 陽明山管理局 checksum fail + format fail)
    v_res := shuilu_tw_national_id_parse('Y200000001');
    IF (v_res->>'valid')::boolean IS NOT FALSE
       OR v_res->>'area_name' <> '陽明山管理局'
       OR v_res->>'gender' <> 'female'
       OR v_res->>'reason' <> 'invalid_checksum' THEN
        RAISE EXCEPTION 'A3 parse invalid_checksum mismatch: %', v_res;
    END IF;
    v_res := shuilu_tw_national_id_parse('L100000000');
    IF v_res->>'area_name' <> '臺中縣' THEN
        RAISE EXCEPTION 'A3 legacy L area mismatch: %', v_res;
    END IF;
    v_res := shuilu_tw_national_id_parse('NOT-AN-ID');
    IF (v_res->>'valid')::boolean IS NOT FALSE
       OR v_res->>'reason' <> 'invalid_format'
       OR v_res->'normalized' <> 'null'::jsonb THEN
        RAISE EXCEPTION 'A3 parse invalid_format mismatch: %', v_res;
    END IF;
    v_passed := v_passed + 1;

    -- A4. shuilu_tw_arc_valid (2021 new-style 8/9 + legacy A/B/C/D + rejects)
    IF NOT shuilu_tw_arc_valid('A800000005')
       OR NOT shuilu_tw_arc_valid('  a900000007 ')
       OR NOT shuilu_tw_arc_valid('AC00000003')
       OR NOT shuilu_tw_arc_valid('ab00000001')
       OR shuilu_tw_arc_valid('A800000004')
       OR shuilu_tw_arc_valid('AE00000001')
       OR shuilu_tw_arc_valid('A123456789') THEN
        RAISE EXCEPTION 'A4 shuilu_tw_arc_valid failed';
    END IF;
    v_passed := v_passed + 1;

    -- A5. shuilu_tw_ubn_valid (classic real UBNs, 2023 mod-5 only, 7th-digit-7 edge cases)
    IF NOT shuilu_tw_ubn_valid('04595257')
       OR NOT shuilu_tw_ubn_valid('22099131')
       OR NOT shuilu_tw_ubn_valid('53212539')
       OR NOT shuilu_tw_ubn_valid('04595252')
       OR NOT shuilu_tw_ubn_valid('10458574')
       OR NOT shuilu_tw_ubn_valid('10458579')
       OR shuilu_tw_ubn_valid('04595253')
       OR shuilu_tw_ubn_valid('2209-9131') THEN
        RAISE EXCEPTION 'A5 shuilu_tw_ubn_valid failed';
    END IF;
    v_passed := v_passed + 1;

    -- A6. shuilu_tw_ubn_check (2023 mod-5 only vs legacy mod-10 + 7th-digit-7)
    v_res := shuilu_tw_ubn_check('04595252');
    IF (v_res->>'valid')::boolean IS NOT TRUE
       OR (v_res->>'valid_2023_mod5')::boolean IS NOT TRUE
       OR (v_res->>'valid_legacy_mod10')::boolean IS NOT FALSE
       OR (v_res->>'seventh_digit_rule_used')::boolean IS NOT FALSE
       OR (v_res->>'checksum')::int <> 35 THEN
        RAISE EXCEPTION 'A6 ubn_check 2023 mod5 mismatch: %', v_res;
    END IF;
    v_res := shuilu_tw_ubn_check('10458579');
    IF (v_res->>'valid')::boolean IS NOT TRUE
       OR (v_res->>'valid_2023_mod5')::boolean IS NOT TRUE
       OR (v_res->>'valid_legacy_mod10')::boolean IS NOT FALSE
       OR (v_res->>'seventh_digit_rule_used')::boolean IS NOT TRUE
       OR (v_res->>'checksum')::int <> 34 THEN
        RAISE EXCEPTION 'A6 ubn_check 7th-digit-7 mismatch: %', v_res;
    END IF;
    v_res := shuilu_tw_ubn_check('1234');
    IF (v_res->>'valid')::boolean IS NOT FALSE OR v_res->>'reason' <> 'invalid_format' THEN
        RAISE EXCEPTION 'A6 ubn_check invalid_format mismatch: %', v_res;
    END IF;
    v_passed := v_passed + 1;

    -- =========================================================================
    -- Group B: Taiwan Invoice, Carriers & Standard Barcodes (6 functions)
    -- =========================================================================
    -- B1. shuilu_tw_invoice_valid
    IF NOT shuilu_tw_invoice_valid('AB-12345678')
       OR NOT shuilu_tw_invoice_valid(' ab12345678 ')
       OR shuilu_tw_invoice_valid('A1-12345678')
       OR shuilu_tw_invoice_valid('AB--12345678')
       OR shuilu_tw_invoice_valid('AB-1234567') THEN
        RAISE EXCEPTION 'B1 shuilu_tw_invoice_valid failed';
    END IF;
    v_passed := v_passed + 1;

    -- B2. shuilu_tw_mobile_barcode_valid (strict uppercase)
    IF NOT shuilu_tw_mobile_barcode_valid('/ABC+123')
       OR NOT shuilu_tw_mobile_barcode_valid(' /A.B-C+9 ')
       OR shuilu_tw_mobile_barcode_valid('/abc+123')
       OR shuilu_tw_mobile_barcode_valid('ABC+1234')
       OR shuilu_tw_mobile_barcode_valid('/ABC+12') THEN
        RAISE EXCEPTION 'B2 shuilu_tw_mobile_barcode_valid failed';
    END IF;
    v_passed := v_passed + 1;

    -- B3. shuilu_tw_donate_code_valid
    IF NOT shuilu_tw_donate_code_valid('520')
       OR NOT shuilu_tw_donate_code_valid(' 1234567 ')
       OR shuilu_tw_donate_code_valid('12')
       OR shuilu_tw_donate_code_valid('12345678')
       OR shuilu_tw_donate_code_valid('52A') THEN
        RAISE EXCEPTION 'B3 shuilu_tw_donate_code_valid failed';
    END IF;
    v_passed := v_passed + 1;

    -- B4. shuilu_tw_natural_person_cert_valid (strict uppercase)
    IF NOT shuilu_tw_natural_person_cert_valid('TP03000001234567')
       OR shuilu_tw_natural_person_cert_valid('tp03000001234567')
       OR shuilu_tw_natural_person_cert_valid('TP0300000123456')
       OR shuilu_tw_natural_person_cert_valid('T103000001234567') THEN
        RAISE EXCEPTION 'B4 shuilu_tw_natural_person_cert_valid failed';
    END IF;
    v_passed := v_passed + 1;

    -- B5. shuilu_luhn_valid
    IF NOT shuilu_luhn_valid('79927398713')
       OR NOT shuilu_luhn_valid('4532-0151-1283-0366')
       OR NOT shuilu_luhn_valid('4532 0151 1283 0366')
       OR shuilu_luhn_valid('79927398714')
       OR shuilu_luhn_valid('0')
       OR shuilu_luhn_valid('7992739871A') THEN
        RAISE EXCEPTION 'B5 shuilu_luhn_valid failed';
    END IF;
    v_passed := v_passed + 1;

    -- B6. shuilu_gtin_valid (EAN-8, UPC-A 12, EAN-13, GTIN-14)
    IF NOT shuilu_gtin_valid('96385074')
       OR NOT shuilu_gtin_valid('036000291452')
       OR NOT shuilu_gtin_valid('978-0-306-40615-7')
       OR NOT shuilu_gtin_valid('4710088412348')
       OR NOT shuilu_gtin_valid('00012345600012')
       OR shuilu_gtin_valid('978-0-306-40615-8')
       OR shuilu_gtin_valid('1234567890') THEN
        RAISE EXCEPTION 'B6 shuilu_gtin_valid failed';
    END IF;
    v_passed := v_passed + 1;

    -- =========================================================================
    -- Group C: Phone, Email, Text Hygiene & Declarative Data Quality Gate (5)
    -- =========================================================================
    -- C1. shuilu_tw_phone_normalize (mobile +886, +88609, 886)
    v_res := shuilu_tw_phone_normalize('+886 912-345-678');
    IF (v_res->>'valid')::boolean IS NOT TRUE
       OR v_res->>'kind' <> 'mobile'
       OR v_res->>'e164' <> '+886912345678'
       OR v_res->>'display' <> '0912-345-678'
       OR v_res->'area_code' <> 'null'::jsonb THEN
        RAISE EXCEPTION 'C1 mobile normalize mismatch: %', v_res;
    END IF;
    IF (shuilu_tw_phone_normalize('+8860912345678')->>'e164') <> '+886912345678'
       OR (shuilu_tw_phone_normalize('886912345678')->>'e164') <> '+886912345678' THEN
        RAISE EXCEPTION 'C1 +88609 / 886 mobile normalize failed';
    END IF;
    v_passed := v_passed + 1;

    -- C2. shuilu_tw_phone_normalize (landlines & extensions: 02, 04, 07, 082, 0836)
    v_res := shuilu_tw_phone_normalize('(02) 2345-6789 轉 123');
    IF (v_res->>'valid')::boolean IS NOT TRUE
       OR v_res->>'kind' <> 'landline'
       OR v_res->>'area_code' <> '02'
       OR v_res->>'e164' <> '+886223456789'
       OR v_res->>'display' <> '02-2345-6789'
       OR v_res->>'extension' <> '123' THEN
        RAISE EXCEPTION 'C2 landline 02 mismatch: %', v_res;
    END IF;
    v_res := shuilu_tw_phone_normalize('0836-22345 ext. 9');
    IF v_res->>'area_code' <> '0836' OR v_res->>'extension' <> '9' THEN
        RAISE EXCEPTION 'C2 landline 0836 mismatch: %', v_res;
    END IF;
    v_res := shuilu_tw_phone_normalize('082-312345分機88');
    IF v_res->>'area_code' <> '082' OR v_res->>'extension' <> '88' THEN
        RAISE EXCEPTION 'C2 landline 082 mismatch: %', v_res;
    END IF;
    v_res := shuilu_tw_phone_normalize('07-3123456#42');
    IF v_res->>'area_code' <> '07' OR v_res->>'display' <> '07-312-3456' OR v_res->>'extension' <> '42' THEN
        RAISE EXCEPTION 'C2 landline 07 mismatch: %', v_res;
    END IF;
    IF (shuilu_tw_phone_normalize('02-123456')->>'valid')::boolean IS NOT FALSE THEN
        RAISE EXCEPTION 'C2 invalid short 02 should fail';
    END IF;
    v_passed := v_passed + 1;

    -- C3. shuilu_email_check (valid, typo suggestion, disposable, invalid)
    v_res := shuilu_email_check('  User.Name+tag@GMAIL.COM ');
    IF (v_res->>'valid')::boolean IS NOT TRUE
       OR v_res->>'normalized' <> 'user.name+tag@gmail.com'
       OR v_res->>'local_part' <> 'user.name+tag'
       OR v_res->>'domain' <> 'gmail.com'
       OR (v_res->>'is_disposable')::boolean IS NOT FALSE
       OR v_res->'suggested_domain' <> 'null'::jsonb THEN
        RAISE EXCEPTION 'C3 email valid mismatch: %', v_res;
    END IF;
    v_res := shuilu_email_check('alice@gmial.com');
    IF v_res->>'suggested_domain' <> 'gmail.com' THEN
        RAISE EXCEPTION 'C3 email typo mismatch: %', v_res;
    END IF;
    v_res := shuilu_email_check('bob@mailinator.com');
    IF (v_res->>'is_disposable')::boolean IS NOT TRUE THEN
        RAISE EXCEPTION 'C3 email disposable mismatch: %', v_res;
    END IF;
    IF (shuilu_email_check('bad..dot@example.com')->>'valid')::boolean IS NOT FALSE
       OR (shuilu_email_check('no-tld@localhost')->>'valid')::boolean IS NOT FALSE
       OR (shuilu_email_check('a@b@c.com')->>'valid')::boolean IS NOT FALSE THEN
        RAISE EXCEPTION 'C3 invalid emails should fail';
    END IF;
    v_passed := v_passed + 1;

    -- C4. shuilu_text_hygiene (clean + dirty with all 4 issue categories)
    v_res := shuilu_text_hygiene('台灣水鹿 Formosan Sambar');
    IF (v_res->>'clean')::boolean IS NOT TRUE
       OR v_res->>'cleaned' <> '台灣水鹿 Formosan Sambar'
       OR v_res->'issues' <> '[]'::jsonb
       OR (v_res->>'removed_count')::int <> 0
       OR (v_res->>'normalized_count')::int <> 0 THEN
        RAISE EXCEPTION 'C4 clean text mismatch: %', v_res;
    END IF;

    v_res := shuilu_text_hygiene(E'  ​ＡＢＣ　１２３  
line2  ');
    IF (v_res->>'clean')::boolean IS NOT FALSE
       OR v_res->>'cleaned' <> E'ABC 123 
line2'
       OR v_res->'issues' <> '["control_chars","extra_whitespace","fullwidth_ascii","invisible_chars"]'::jsonb
       OR (v_res->>'removed_count')::int <> 2 THEN
        RAISE EXCEPTION 'C4 dirty text mismatch: %', v_res;
    END IF;
    v_passed := v_passed + 1;

    -- C5. shuilu_jsonb_gate (all rules + deterministic sorted errors + CJK char_length)
    v_res := shuilu_jsonb_gate(
        jsonb_build_object(
            'name', '水鹿',
            'id', 'A123456789',
            'ubn', '22099131',
            'invoice', 'AB-12345678',
            'carrier', '/ABC+123',
            'donate', '520',
            'cert', 'TP03000001234567',
            'card', '79927398713',
            'gtin', '4710088412348',
            'phone', '+886 912-345-678',
            'email', 'deer@example.com',
            'arc', 'A800000005',
            'age', 25,
            'tier', 'gold'
        ),
        jsonb_build_object(
            'name', jsonb_build_object('required', true, 'type', 'string', 'min_length', 2, 'max_length', 10),
            'id', jsonb_build_object('required', true, 'type', 'string', 'validator', 'tw_national_id'),
            'ubn', jsonb_build_object('required', true, 'type', 'string', 'validator', 'tw_ubn'),
            'invoice', jsonb_build_object('type', 'string', 'validator', 'tw_invoice'),
            'carrier', jsonb_build_object('type', 'string', 'validator', 'tw_mobile_barcode'),
            'donate', jsonb_build_object('type', 'string', 'validator', 'tw_donate_code'),
            'cert', jsonb_build_object('type', 'string', 'validator', 'tw_natural_person_cert'),
            'card', jsonb_build_object('type', 'string', 'validator', 'luhn'),
            'gtin', jsonb_build_object('type', 'string', 'validator', 'gtin'),
            'phone', jsonb_build_object('type', 'string', 'validator', 'tw_phone'),
            'email', jsonb_build_object('type', 'string', 'validator', 'email'),
            'arc', jsonb_build_object('type', 'string', 'validator', 'tw_arc'),
            'age', jsonb_build_object('type', 'integer', 'min', 18, 'max', 120),
            'tier', jsonb_build_object('in', jsonb_build_array('silver', 'gold', 'platinum'))
        )
    );
    IF (v_res->>'valid')::boolean IS NOT TRUE
       OR (v_res->>'checked_fields')::int <> 14
       OR (v_res->>'passed_fields')::int <> 14
       OR (v_res->>'error_count')::int <> 0
       OR (v_res->>'score')::numeric <> 100.00 THEN
        RAISE EXCEPTION 'C5 jsonb_gate all-pass mismatch: %', v_res;
    END IF;
    v_passed := v_passed + 1;

    -- C6. shuilu_jsonb_gate (failing fields in deterministic sorted order + numeric equality in 'in')
    v_res := shuilu_jsonb_gate(
        '{"z_field": "", "a_num": 1.0, "m_age": 12}'::jsonb,
        '{
            "z_field": {"required": true},
            "a_num": {"type": "integer", "in": [1, 2, 3]},
            "m_age": {"type": "integer", "min": 18}
        }'::jsonb
    );
    IF (v_res->>'valid')::boolean IS NOT FALSE
       OR (v_res->>'checked_fields')::int <> 3
       OR (v_res->>'passed_fields')::int <> 1
       OR (v_res->>'error_count')::int <> 2
       OR (v_res->>'score')::numeric <> 33.33
       OR v_res->'errors'->0->>'field' <> 'm_age'
       OR v_res->'errors'->1->>'field' <> 'z_field' THEN
        RAISE EXCEPTION 'C6 jsonb_gate partial-fail mismatch: %', v_res;
    END IF;
    v_passed := v_passed + 1;

    -- C7. shuilu_record_dq_score (object, weighted array, empty -> 100.00)
    IF shuilu_record_dq_score('{}'::jsonb) <> 100.00
       OR shuilu_record_dq_score('[]'::jsonb) <> 100.00
       OR shuilu_record_dq_score('{"a": true, "b": true, "c": false}'::jsonb) <> 66.67
       OR shuilu_record_dq_score('[{"passed": true, "weight": 2.5}, {"passed": false, "weight": 1.5}]'::jsonb) <> 62.50
       OR shuilu_record_dq_score('[{"passed": true}, {"passed": false}]'::jsonb) <> 50.00 THEN
        RAISE EXCEPTION 'C7 shuilu_record_dq_score mismatch';
    END IF;
    v_passed := v_passed + 1;

    -- =========================================================================
    -- Group D: SQLSTATE '22023' Error Handling & STRICT NULL Checks
    -- =========================================================================
    -- D1. jsonb_gate non-object doc -> 22023
    BEGIN
        PERFORM shuilu_jsonb_gate('[]'::jsonb, '{}'::jsonb);
        RAISE EXCEPTION 'D1 expected 22023';
    EXCEPTION WHEN SQLSTATE '22023' THEN
        v_passed := v_passed + 1;
    END;

    -- D2. jsonb_gate unknown validator -> 22023
    BEGIN
        PERFORM shuilu_jsonb_gate('{"a": "x"}'::jsonb, '{"a": {"validator": "bogus"}}'::jsonb);
        RAISE EXCEPTION 'D2 expected 22023';
    EXCEPTION WHEN SQLSTATE '22023' THEN
        v_passed := v_passed + 1;
    END;

    -- D3. record_dq_score non-positive weight -> 22023
    BEGIN
        PERFORM shuilu_record_dq_score('[{"passed": true, "weight": 0}]'::jsonb);
        RAISE EXCEPTION 'D3 expected 22023';
    EXCEPTION WHEN SQLSTATE '22023' THEN
        v_passed := v_passed + 1;
    END;

    -- D4. record_dq_score invalid shape -> 22023
    BEGIN
        PERFORM shuilu_record_dq_score('"invalid"'::jsonb);
        RAISE EXCEPTION 'D4 expected 22023';
    EXCEPTION WHEN SQLSTATE '22023' THEN
        v_passed := v_passed + 1;
    END;

    -- D5. STRICT NULL checks across all 16 functions
    IF shuilu_tw_national_id_valid(NULL) IS NOT NULL
       OR shuilu_tw_national_id_parse(NULL) IS NOT NULL
       OR shuilu_tw_arc_valid(NULL) IS NOT NULL
       OR shuilu_tw_ubn_valid(NULL) IS NOT NULL
       OR shuilu_tw_ubn_check(NULL) IS NOT NULL
       OR shuilu_tw_invoice_valid(NULL) IS NOT NULL
       OR shuilu_tw_mobile_barcode_valid(NULL) IS NOT NULL
       OR shuilu_tw_donate_code_valid(NULL) IS NOT NULL
       OR shuilu_tw_natural_person_cert_valid(NULL) IS NOT NULL
       OR shuilu_luhn_valid(NULL) IS NOT NULL
       OR shuilu_gtin_valid(NULL) IS NOT NULL
       OR shuilu_tw_phone_normalize(NULL) IS NOT NULL
       OR shuilu_email_check(NULL) IS NOT NULL
       OR shuilu_text_hygiene(NULL) IS NOT NULL
       OR shuilu_jsonb_gate(NULL, '{}'::jsonb) IS NOT NULL
       OR shuilu_jsonb_gate('{}'::jsonb, NULL) IS NOT NULL
       OR shuilu_record_dq_score(NULL) IS NOT NULL THEN
        RAISE EXCEPTION 'D5 STRICT NULL check failed';
    END IF;
    v_passed := v_passed + 1;


    -- D6. All 26 Taiwan county codes mapped in shuilu_tw_national_id_parse
    SELECT count(*) INTO v_cnt
      FROM unnest(ARRAY['A','B','C','D','E','F','G','H','I','J','K','L','M','N','O','P','Q','R','S','T','U','V','W','X','Y','Z']) AS ch
     WHERE shuilu_tw_national_id_parse(ch || '100000000')->>'area_name' IS NOT NULL;
    IF v_cnt <> 26 THEN
        RAISE EXCEPTION 'D6 expected 26 county names, got %', v_cnt;
    END IF;
    v_passed := v_passed + 1;

    -- D7. All 12 NCC landline area codes in shuilu_tw_phone_normalize
    SELECT count(*) INTO v_cnt
      FROM unnest(ARRAY[
          '02-23456789','04-22345678','03-5123456','05-2123456','06-2123456','07-3123456','08-7123456',
          '037-321234','049-222123','082-312345','089-321234','0836-22345'
      ]) AS ph
     WHERE (shuilu_tw_phone_normalize(ph)->>'valid')::boolean IS TRUE
       AND shuilu_tw_phone_normalize(ph)->>'kind' = 'landline';
    IF v_cnt <> 12 THEN
        RAISE EXCEPTION 'D7 expected 12 valid NCC landlines, got %', v_cnt;
    END IF;
    v_passed := v_passed + 1;

    -- D8. shuilu_jsonb_gate empty rules & optional null fields pass with score 100.00
    v_res := shuilu_jsonb_gate('{}'::jsonb, '{}'::jsonb);
    IF (v_res->>'valid')::boolean IS NOT TRUE OR (v_res->>'score')::numeric <> 100.00 THEN
        RAISE EXCEPTION 'D8 empty rules mismatch: %', v_res;
    END IF;
    v_res := shuilu_jsonb_gate('{"opt": null}'::jsonb, '{"opt": {"type": "string", "validator": "email"}}'::jsonb);
    IF (v_res->>'valid')::boolean IS NOT TRUE OR (v_res->>'passed_fields')::int <> 1 THEN
        RAISE EXCEPTION 'D8 optional null field mismatch: %', v_res;
    END IF;
    v_passed := v_passed + 1;

    -- D9. shuilu_jsonb_gate CJK char_length & min/max exact decimals
    v_res := shuilu_jsonb_gate(
        '{"s": "台灣水鹿", "n": 99.995}'::jsonb,
        '{"s": {"type": "string", "min_length": 4, "max_length": 4}, "n": {"type": "number", "min": 99.99, "max": 100}}'::jsonb
    );
    IF (v_res->>'valid')::boolean IS NOT TRUE THEN
        RAISE EXCEPTION 'D9 CJK/decimal gate mismatch: %', v_res;
    END IF;
    v_passed := v_passed + 1;

    -- D10. shuilu_luhn_valid boundary (2 digits valid, 33 digits rejected) & shuilu_gtin_valid lengths
    IF NOT shuilu_luhn_valid('00')
       OR shuilu_luhn_valid(repeat('0', 33))
       OR shuilu_gtin_valid('1234567')
       OR shuilu_gtin_valid('123456789012345') THEN
        RAISE EXCEPTION 'D10 luhn/gtin boundary failed';
    END IF;
    v_passed := v_passed + 1;

    -- D11. shuilu_text_hygiene preserves internal tabs & LF while removing invisible/control chars
    v_res := shuilu_text_hygiene(E'a	b
c');
    IF (v_res->>'clean')::boolean IS NOT TRUE OR v_res->>'cleaned' <> E'a	b
c' THEN
        RAISE EXCEPTION 'D11 tab/LF preservation failed: %', v_res;
    END IF;
    v_passed := v_passed + 1;

    IF v_passed <> 31 THEN
        RAISE EXCEPTION 'Expected 31 assertion suites, got %', v_passed;
    END IF;
    RAISE NOTICE 'ALL % SHUILU VERIFICATION ASSERTIONS PASSED', v_passed;
END $$;

-- =============================================================================
-- Group E: DDL Integration — CHECK, GENERATED ALWAYS AS (...) STORED, Expr Index
-- =============================================================================
CREATE TEMP TABLE shuilu_customers (
    id serial PRIMARY KEY,
    national_id text NOT NULL CHECK (shuilu_tw_national_id_valid(national_id)),
    ubn text NOT NULL CHECK (shuilu_tw_ubn_valid(ubn)),
    phone_raw text NOT NULL,
    phone_e164 text GENERATED ALWAYS AS (shuilu_tw_phone_normalize(phone_raw)->>'e164') STORED,
    raw_note text NOT NULL,
    clean_note text GENERATED ALWAYS AS (shuilu_text_hygiene(raw_note)->>'cleaned') STORED
);

CREATE INDEX idx_shuilu_customers_ubn_2023
    ON shuilu_customers ((shuilu_tw_ubn_check(ubn)->>'valid_legacy_mod10'));

INSERT INTO shuilu_customers (national_id, ubn, phone_raw, raw_note)
VALUES
    ('a123456789', '22099131', '+886 912-345-678', E'  ​ＴＳＭＣ  '),
    ('F200000008', '04595252', '(02) 2345-6789 轉 88', 'Clean Note');

DO $$
DECLARE
    v_e164 text;
    v_note text;
    v_cnt int;
BEGIN
    SELECT phone_e164, clean_note INTO v_e164, v_note
      FROM shuilu_customers WHERE ubn = '22099131';
    IF v_e164 <> '+886912345678' OR v_note <> 'TSMC' THEN
        RAISE EXCEPTION 'E1 GENERATED STORED mismatch: e164=%, note=%', v_e164, v_note;
    END IF;

    SELECT count(*) INTO v_cnt
      FROM shuilu_customers
     WHERE (shuilu_tw_ubn_check(ubn)->>'valid_legacy_mod10') = 'false';
    IF v_cnt <> 1 THEN
        RAISE EXCEPTION 'E2 Expression index query mismatch: cnt=%', v_cnt;
    END IF;

    -- Verify CHECK constraint rejects invalid UBN
    BEGIN
        INSERT INTO shuilu_customers (national_id, ubn, phone_raw, raw_note)
        VALUES ('A123456789', '04595253', '0912345678', 'bad');
        RAISE EXCEPTION 'E3 CHECK constraint failed to reject invalid UBN';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'E1-E3 DDL INTEGRATION PASSED (CHECK + GENERATED STORED + EXPRESSION INDEX)';
    END;
END $$;

ROLLBACK;
