-- shuilu_portable 0.1.0 pg_tle installer
-- Registers shuilu_portable as a Trusted Language Extension (requires pg_tle and pgtle_admin role).
-- Usage:
--   psql -X -d YOURDB -f sql/shuilu_portable_pgtle.sql
--   CREATE EXTENSION shuilu_portable;
\set ON_ERROR_STOP on
SELECT pgtle.install_extension(
    'shuilu_portable',
    '0.1.0',
    'shuilu_portable (台灣水鹿可攜版): pure SQL/PL/pgSQL portable edition of shuilu (data quality gate & Taiwan official ID / ARC / 2023 UBN / invoice / barcode / NCC phone validation)',
$_shuilu_portable_$
-- shuilu_portable 0.1.0: pure SQL/PL/pgSQL portable edition of shuilu 0.1.0 (台灣水鹿)
-- Same 16 function names, signatures, IMMUTABLE/PARALLEL SAFE/STRICT attributes,
-- Taiwan official ID / ARC / 2023 UBN / invoice / carrier / Luhn / GTIN / NCC phone /
-- email / text hygiene / declarative JSONB quality gate / weighted DQ score semantics,
-- JSONB key sets, and SQLSTATE 22023 errors as Rust/pgrx shuilu 0.1.0.
-- Compatible with PostgreSQL 14-19; zero dependencies outside pg_catalog.
-- Works as standalone SQL, CREATE EXTENSION, or pg_tle.

-- =========================================================================
-- Group A: Taiwan Official IDs & UBN (5 functions)
-- =========================================================================

-- 1. shuilu_tw_national_id_valid
CREATE OR REPLACE FUNCTION shuilu_tw_national_id_valid(val text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_norm text;
    v_code int;
    v_sum  int;
    v_w    int[] := ARRAY[7, 6, 5, 4, 3, 2, 1, 1];
    v_i    int;
BEGIN
    v_norm := pg_catalog.translate(
        pg_catalog.btrim(val, E' 	
'),
        'abcdefghijklmnopqrstuvwxyz',
        'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    );
    IF pg_catalog.length(v_norm) <> 10 OR v_norm !~ '\A[A-Z][12][0-9]{8}\Z' THEN
        RETURN false;
    END IF;

    v_code := CASE pg_catalog.substr(v_norm, 1, 1)
        WHEN 'A' THEN 10 WHEN 'B' THEN 11 WHEN 'C' THEN 12 WHEN 'D' THEN 13
        WHEN 'E' THEN 14 WHEN 'F' THEN 15 WHEN 'G' THEN 16 WHEN 'H' THEN 17
        WHEN 'I' THEN 34 WHEN 'J' THEN 18 WHEN 'K' THEN 19 WHEN 'L' THEN 20
        WHEN 'M' THEN 21 WHEN 'N' THEN 22 WHEN 'O' THEN 35 WHEN 'P' THEN 23
        WHEN 'Q' THEN 24 WHEN 'R' THEN 25 WHEN 'S' THEN 26 WHEN 'T' THEN 27
        WHEN 'U' THEN 28 WHEN 'V' THEN 29 WHEN 'W' THEN 32 WHEN 'X' THEN 30
        WHEN 'Y' THEN 31 WHEN 'Z' THEN 33
        ELSE NULL
    END;
    IF v_code IS NULL THEN
        RETURN false;
    END IF;

    v_sum := (v_code / 10) + (v_code % 10) * 9
           + (pg_catalog.ascii(pg_catalog.substr(v_norm, 2, 1)) - 48) * 8;
    FOR v_i IN 1..8 LOOP
        v_sum := v_sum + (pg_catalog.ascii(pg_catalog.substr(v_norm, v_i + 2, 1)) - 48) * v_w[v_i];
    END LOOP;

    RETURN (v_sum % 10) = 0;
END;
$fn$;

-- 2. shuilu_tw_national_id_parse
CREATE OR REPLACE FUNCTION shuilu_tw_national_id_parse(val text)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_norm      text;
    v_letter    text;
    v_code      int;
    v_area_name text;
    v_gender    text;
    v_sum       int;
    v_valid     boolean;
    v_w         int[] := ARRAY[7, 6, 5, 4, 3, 2, 1, 1];
    v_i         int;
BEGIN
    v_norm := pg_catalog.translate(
        pg_catalog.btrim(val, E' 	
'),
        'abcdefghijklmnopqrstuvwxyz',
        'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    );
    IF pg_catalog.length(v_norm) <> 10 OR v_norm !~ '\A[A-Z][12][0-9]{8}\Z' THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', false,
            'normalized', NULL,
            'area_code', NULL,
            'area_name', NULL,
            'gender', NULL,
            'reason', 'invalid_format'
        );
    END IF;

    v_letter := pg_catalog.substr(v_norm, 1, 1);
    CASE v_letter
        WHEN 'A' THEN v_code := 10; v_area_name := '臺北市';
        WHEN 'B' THEN v_code := 11; v_area_name := '臺中市';
        WHEN 'C' THEN v_code := 12; v_area_name := '基隆市';
        WHEN 'D' THEN v_code := 13; v_area_name := '臺南市';
        WHEN 'E' THEN v_code := 14; v_area_name := '高雄市';
        WHEN 'F' THEN v_code := 15; v_area_name := '新北市';
        WHEN 'G' THEN v_code := 16; v_area_name := '宜蘭縣';
        WHEN 'H' THEN v_code := 17; v_area_name := '桃園市';
        WHEN 'I' THEN v_code := 34; v_area_name := '嘉義市';
        WHEN 'J' THEN v_code := 18; v_area_name := '新竹縣';
        WHEN 'K' THEN v_code := 19; v_area_name := '苗栗縣';
        WHEN 'L' THEN v_code := 20; v_area_name := '臺中縣';
        WHEN 'M' THEN v_code := 21; v_area_name := '南投縣';
        WHEN 'N' THEN v_code := 22; v_area_name := '彰化縣';
        WHEN 'O' THEN v_code := 35; v_area_name := '新竹市';
        WHEN 'P' THEN v_code := 23; v_area_name := '雲林縣';
        WHEN 'Q' THEN v_code := 24; v_area_name := '嘉義縣';
        WHEN 'R' THEN v_code := 25; v_area_name := '臺南縣';
        WHEN 'S' THEN v_code := 26; v_area_name := '高雄縣';
        WHEN 'T' THEN v_code := 27; v_area_name := '屏東縣';
        WHEN 'U' THEN v_code := 28; v_area_name := '花蓮縣';
        WHEN 'V' THEN v_code := 29; v_area_name := '臺東縣';
        WHEN 'W' THEN v_code := 32; v_area_name := '金門縣';
        WHEN 'X' THEN v_code := 30; v_area_name := '澎湖縣';
        WHEN 'Y' THEN v_code := 31; v_area_name := '陽明山管理局';
        WHEN 'Z' THEN v_code := 33; v_area_name := '連江縣';
        ELSE
            RETURN pg_catalog.jsonb_build_object(
                'valid', false,
                'normalized', NULL,
                'area_code', NULL,
                'area_name', NULL,
                'gender', NULL,
                'reason', 'invalid_format'
            );
    END CASE;

    v_gender := CASE WHEN pg_catalog.substr(v_norm, 2, 1) = '1' THEN 'male' ELSE 'female' END;
    v_sum := (v_code / 10) + (v_code % 10) * 9
           + (pg_catalog.ascii(pg_catalog.substr(v_norm, 2, 1)) - 48) * 8;
    FOR v_i IN 1..8 LOOP
        v_sum := v_sum + (pg_catalog.ascii(pg_catalog.substr(v_norm, v_i + 2, 1)) - 48) * v_w[v_i];
    END LOOP;
    v_valid := (v_sum % 10) = 0;

    RETURN pg_catalog.jsonb_build_object(
        'valid', v_valid,
        'normalized', v_norm,
        'area_code', v_letter,
        'area_name', v_area_name,
        'gender', v_gender,
        'reason', CASE WHEN v_valid THEN NULL ELSE 'invalid_checksum' END
    );
END;
$fn$;

-- 3. shuilu_tw_arc_valid (2021 new-style [A-Z][89][0-9]{8} + legacy [A-Z][ABCD][0-9]{8})
CREATE OR REPLACE FUNCTION shuilu_tw_arc_valid(val text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_norm text;
    v_code int;
    v_d1   int;
    v_sum  int;
    v_w    int[] := ARRAY[7, 6, 5, 4, 3, 2, 1, 1];
    v_i    int;
BEGIN
    v_norm := pg_catalog.translate(
        pg_catalog.btrim(val, E' 	
'),
        'abcdefghijklmnopqrstuvwxyz',
        'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    );
    IF pg_catalog.length(v_norm) <> 10 OR v_norm !~ '\A[A-Z][89ABCD][0-9]{8}\Z' THEN
        RETURN false;
    END IF;

    v_code := CASE pg_catalog.substr(v_norm, 1, 1)
        WHEN 'A' THEN 10 WHEN 'B' THEN 11 WHEN 'C' THEN 12 WHEN 'D' THEN 13
        WHEN 'E' THEN 14 WHEN 'F' THEN 15 WHEN 'G' THEN 16 WHEN 'H' THEN 17
        WHEN 'I' THEN 34 WHEN 'J' THEN 18 WHEN 'K' THEN 19 WHEN 'L' THEN 20
        WHEN 'M' THEN 21 WHEN 'N' THEN 22 WHEN 'O' THEN 35 WHEN 'P' THEN 23
        WHEN 'Q' THEN 24 WHEN 'R' THEN 25 WHEN 'S' THEN 26 WHEN 'T' THEN 27
        WHEN 'U' THEN 28 WHEN 'V' THEN 29 WHEN 'W' THEN 32 WHEN 'X' THEN 30
        WHEN 'Y' THEN 31 WHEN 'Z' THEN 33
        ELSE NULL
    END;
    IF v_code IS NULL THEN
        RETURN false;
    END IF;

    v_d1 := CASE pg_catalog.substr(v_norm, 2, 1)
        WHEN '8' THEN 8
        WHEN '9' THEN 9
        WHEN 'A' THEN 0
        WHEN 'B' THEN 1
        WHEN 'C' THEN 2
        WHEN 'D' THEN 3
        ELSE NULL
    END;
    IF v_d1 IS NULL THEN
        RETURN false;
    END IF;

    v_sum := (v_code / 10) + (v_code % 10) * 9 + v_d1 * 8;
    FOR v_i IN 1..8 LOOP
        v_sum := v_sum + (pg_catalog.ascii(pg_catalog.substr(v_norm, v_i + 2, 1)) - 48) * v_w[v_i];
    END LOOP;

    RETURN (v_sum % 10) = 0;
END;
$fn$;

-- 4. shuilu_tw_ubn_valid (MOF 2023-04 mod-5 rule + 7th-digit-7 special rule)
CREATE OR REPLACE FUNCTION shuilu_tw_ubn_valid(val text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_norm text;
    v_w    int[] := ARRAY[1, 2, 1, 2, 1, 2, 4, 1];
    v_sum  int := 0;
    v_p    int;
    v_i    int;
BEGIN
    v_norm := pg_catalog.btrim(val, E' 	
');
    IF pg_catalog.length(v_norm) <> 8 OR v_norm !~ '\A[0-9]{8}\Z' THEN
        RETURN false;
    END IF;

    FOR v_i IN 1..8 LOOP
        v_p := (pg_catalog.ascii(pg_catalog.substr(v_norm, v_i, 1)) - 48) * v_w[v_i];
        v_sum := v_sum + (v_p / 10) + (v_p % 10);
    END LOOP;

    RETURN (v_sum % 5 = 0)
        OR (pg_catalog.substr(v_norm, 7, 1) = '7' AND ((v_sum + 1) % 5 = 0));
END;
$fn$;

-- 5. shuilu_tw_ubn_check
CREATE OR REPLACE FUNCTION shuilu_tw_ubn_check(val text)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_norm        text;
    v_w           int[] := ARRAY[1, 2, 1, 2, 1, 2, 4, 1];
    v_sum         int := 0;
    v_p           int;
    v_i           int;
    v_is_seven    boolean;
    v_direct_mod5 boolean;
    v_mod5        boolean;
    v_mod10       boolean;
    v_7th_used    boolean;
BEGIN
    v_norm := pg_catalog.btrim(val, E' 	
');
    IF pg_catalog.length(v_norm) <> 8 OR v_norm !~ '\A[0-9]{8}\Z' THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', false,
            'normalized', NULL,
            'valid_2023_mod5', false,
            'valid_legacy_mod10', false,
            'seventh_digit_rule_used', false,
            'checksum', NULL,
            'reason', 'invalid_format'
        );
    END IF;

    FOR v_i IN 1..8 LOOP
        v_p := (pg_catalog.ascii(pg_catalog.substr(v_norm, v_i, 1)) - 48) * v_w[v_i];
        v_sum := v_sum + (v_p / 10) + (v_p % 10);
    END LOOP;

    v_is_seven    := (pg_catalog.substr(v_norm, 7, 1) = '7');
    v_direct_mod5 := (v_sum % 5 = 0);
    v_mod5        := v_direct_mod5 OR (v_is_seven AND ((v_sum + 1) % 5 = 0));
    v_mod10       := (v_sum % 10 = 0) OR (v_is_seven AND ((v_sum + 1) % 10 = 0));
    v_7th_used    := (NOT v_direct_mod5) AND v_is_seven AND ((v_sum + 1) % 5 = 0);

    RETURN pg_catalog.jsonb_build_object(
        'valid', v_mod5,
        'normalized', v_norm,
        'valid_2023_mod5', v_mod5,
        'valid_legacy_mod10', v_mod10,
        'seventh_digit_rule_used', v_7th_used,
        'checksum', v_sum,
        'reason', CASE WHEN v_mod5 THEN NULL ELSE 'invalid_checksum' END
    );
END;
$fn$;

-- =========================================================================
-- Group B: Taiwan Invoice, Carriers & Standard Barcodes (6 functions)
-- =========================================================================

-- 6. shuilu_tw_invoice_valid
CREATE OR REPLACE FUNCTION shuilu_tw_invoice_valid(val text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_norm text;
BEGIN
    v_norm := pg_catalog.translate(
        pg_catalog.btrim(val, E' 	
'),
        'abcdefghijklmnopqrstuvwxyz',
        'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    );
    RETURN v_norm ~ '\A[A-Z]{2}-?[0-9]{8}\Z';
END;
$fn$;

-- 7. shuilu_tw_mobile_barcode_valid (strict uppercase)
CREATE OR REPLACE FUNCTION shuilu_tw_mobile_barcode_valid(val text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_norm text;
BEGIN
    v_norm := pg_catalog.btrim(val, E' 	
');
    RETURN pg_catalog.length(v_norm) = 8 AND v_norm ~ '\A/[0-9A-Z.+-]{7}\Z';
END;
$fn$;

-- 8. shuilu_tw_donate_code_valid
CREATE OR REPLACE FUNCTION shuilu_tw_donate_code_valid(val text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_norm text;
BEGIN
    v_norm := pg_catalog.btrim(val, E' 	
');
    RETURN v_norm ~ '\A[0-9]{3,7}\Z';
END;
$fn$;

-- 9. shuilu_tw_natural_person_cert_valid (strict uppercase)
CREATE OR REPLACE FUNCTION shuilu_tw_natural_person_cert_valid(val text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_norm text;
BEGIN
    v_norm := pg_catalog.btrim(val, E' 	
');
    RETURN pg_catalog.length(v_norm) = 16 AND v_norm ~ '\A[A-Z]{2}[0-9]{14}\Z';
END;
$fn$;

-- 10. shuilu_luhn_valid
CREATE OR REPLACE FUNCTION shuilu_luhn_valid(val text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_clean text;
    v_len   int;
    v_i     int;
    v_pos   int := 0;
    v_d     int;
    v_sum   int := 0;
BEGIN
    v_clean := pg_catalog.translate(pg_catalog.btrim(val, E' 	
'), ' -', '');
    v_len := pg_catalog.length(v_clean);
    IF v_len < 2 OR v_len > 32 OR v_clean !~ '\A[0-9]+\Z' THEN
        RETURN false;
    END IF;

    FOR v_i IN REVERSE v_len..1 LOOP
        v_d := pg_catalog.ascii(pg_catalog.substr(v_clean, v_i, 1)) - 48;
        IF (v_pos % 2) = 1 THEN
            v_d := v_d * 2;
            IF v_d > 9 THEN
                v_d := v_d - 9;
            END IF;
        END IF;
        v_sum := v_sum + v_d;
        v_pos := v_pos + 1;
    END LOOP;

    RETURN (v_sum % 10) = 0;
END;
$fn$;

-- 11. shuilu_gtin_valid (EAN-8, UPC-A 12, EAN-13, GTIN-14)
CREATE OR REPLACE FUNCTION shuilu_gtin_valid(val text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_clean text;
    v_len   int;
    v_chk   int;
    v_i     int;
    v_pos   int := 0;
    v_d     int;
    v_sum   int := 0;
BEGIN
    v_clean := pg_catalog.translate(pg_catalog.btrim(val, E' 	
'), ' -', '');
    v_len := pg_catalog.length(v_clean);
    IF v_len NOT IN (8, 12, 13, 14) OR v_clean !~ '\A[0-9]+\Z' THEN
        RETURN false;
    END IF;

    v_chk := pg_catalog.ascii(pg_catalog.substr(v_clean, v_len, 1)) - 48;
    FOR v_i IN REVERSE (v_len - 1)..1 LOOP
        v_d := pg_catalog.ascii(pg_catalog.substr(v_clean, v_i, 1)) - 48;
        v_sum := v_sum + v_d * (CASE WHEN (v_pos % 2) = 0 THEN 3 ELSE 1 END);
        v_pos := v_pos + 1;
    END LOOP;

    RETURN ((10 - (v_sum % 10)) % 10) = v_chk;
END;
$fn$;

-- =========================================================================
-- Group C: Phone, Email, Text Hygiene & Declarative Data Quality Gate (5)
-- =========================================================================

-- 12. shuilu_tw_phone_normalize
CREATE OR REPLACE FUNCTION shuilu_tw_phone_normalize(val text)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_trimmed  text;
    v_main     text;
    v_ext      text := NULL;
    v_m        text[];
    v_before   text;
    v_blen     int;
    v_tail4    text;
    v_tail3    text;
    v_cleaned  text;
    v_rest     text;
    v_digits   text;
    v_dlen     int;
    v_p3       text;
    v_p2       text;
BEGIN
    v_trimmed := pg_catalog.btrim(val, E' 	
');
    IF v_trimmed = '' THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', false, 'kind', NULL, 'area_code', NULL,
            'e164', NULL, 'display', NULL, 'extension', NULL,
            'reason', 'invalid_format'
        );
    END IF;

    -- Split optional trailing extension: (?:#|ext.?|轉|分機)s*([0-9]+)$
    v_main := v_trimmed;
    v_m := pg_catalog.regexp_match(v_trimmed, '\A([\s\S]*[^0-9])?([0-9]+)\Z');
    IF v_m IS NOT NULL AND v_m[1] IS NOT NULL THEN
        v_before := pg_catalog.btrim(v_m[1], E' 	
');
        v_blen   := pg_catalog.length(v_before);
        IF v_blen >= 1 AND pg_catalog.right(v_before, 1) = '#' THEN
            v_main := pg_catalog.btrim(pg_catalog.left(v_before, v_blen - 1), E' 	
');
            v_ext  := v_m[2];
        ELSIF v_blen >= 2 AND pg_catalog.right(v_before, 2) = '分機' THEN
            v_main := pg_catalog.btrim(pg_catalog.left(v_before, v_blen - 2), E' 	
');
            v_ext  := v_m[2];
        ELSIF v_blen >= 1 AND pg_catalog.right(v_before, 1) = '轉' THEN
            v_main := pg_catalog.btrim(pg_catalog.left(v_before, v_blen - 1), E' 	
');
            v_ext  := v_m[2];
        ELSE
            v_tail4 := CASE WHEN v_blen >= 4 THEN pg_catalog.translate(
                pg_catalog.right(v_before, 4),
                'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz'
            ) ELSE '' END;
            v_tail3 := CASE WHEN v_blen >= 3 THEN pg_catalog.translate(
                pg_catalog.right(v_before, 3),
                'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz'
            ) ELSE '' END;
            IF v_tail4 = 'ext.' THEN
                v_main := pg_catalog.btrim(pg_catalog.left(v_before, v_blen - 4), E' 	
');
                v_ext  := v_m[2];
            ELSIF v_tail3 = 'ext' THEN
                v_main := pg_catalog.btrim(pg_catalog.left(v_before, v_blen - 3), E' 	
');
                v_ext  := v_m[2];
            END IF;
        END IF;
    END IF;

    v_cleaned := pg_catalog.translate(v_main, ' -().', '');

    IF pg_catalog.left(v_cleaned, 4) = '+886' THEN
        v_rest := pg_catalog.substr(v_cleaned, 5);
        v_digits := CASE WHEN pg_catalog.left(v_rest, 1) = '0' THEN v_rest ELSE '0' || v_rest END;
    ELSIF pg_catalog.left(v_cleaned, 3) = '886' AND pg_catalog.length(v_cleaned) >= 11 THEN
        v_rest := pg_catalog.substr(v_cleaned, 4);
        v_digits := CASE WHEN pg_catalog.left(v_rest, 1) = '0' THEN v_rest ELSE '0' || v_rest END;
    ELSE
        v_digits := v_cleaned;
    END IF;

    v_dlen := pg_catalog.length(v_digits);
    IF v_dlen = 0 OR v_digits !~ '\A[0-9]+\Z' THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', false, 'kind', NULL, 'area_code', NULL,
            'e164', NULL, 'display', NULL, 'extension', NULL,
            'reason', 'invalid_format'
        );
    END IF;

    -- Mobile: ^09[0-9]{8}$
    IF v_dlen = 10 AND pg_catalog.left(v_digits, 2) = '09' THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', true,
            'kind', 'mobile',
            'area_code', NULL,
            'e164', '+886' || pg_catalog.substr(v_digits, 2),
            'display', pg_catalog.substr(v_digits, 1, 4) || '-' || pg_catalog.substr(v_digits, 5, 3) || '-' || pg_catalog.substr(v_digits, 8, 3),
            'extension', v_ext,
            'reason', NULL
        );
    END IF;

    -- Landline: 0836 (5-digit local -> 9 digits total)
    IF v_dlen = 9 AND pg_catalog.left(v_digits, 4) = '0836' THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', true,
            'kind', 'landline',
            'area_code', '0836',
            'e164', '+886' || pg_catalog.substr(v_digits, 2),
            'display', '0836-' || pg_catalog.substr(v_digits, 5, 5),
            'extension', v_ext,
            'reason', NULL
        );
    END IF;

    -- 3-digit area codes: 037, 049, 082, 089 (6-digit local -> 9 digits total)
    IF v_dlen = 9 THEN
        v_p3 := pg_catalog.left(v_digits, 3);
        IF v_p3 IN ('037', '049', '082', '089') THEN
            RETURN pg_catalog.jsonb_build_object(
                'valid', true,
                'kind', 'landline',
                'area_code', v_p3,
                'e164', '+886' || pg_catalog.substr(v_digits, 2),
                'display', v_p3 || '-' || pg_catalog.substr(v_digits, 4, 6),
                'extension', v_ext,
                'reason', NULL
            );
        END IF;
    END IF;

    -- 2-digit area codes with 8-digit local (10 digits total): 02, 04
    IF v_dlen = 10 THEN
        v_p2 := pg_catalog.left(v_digits, 2);
        IF v_p2 IN ('02', '04') THEN
            RETURN pg_catalog.jsonb_build_object(
                'valid', true,
                'kind', 'landline',
                'area_code', v_p2,
                'e164', '+886' || pg_catalog.substr(v_digits, 2),
                'display', v_p2 || '-' || pg_catalog.substr(v_digits, 3, 4) || '-' || pg_catalog.substr(v_digits, 7, 4),
                'extension', v_ext,
                'reason', NULL
            );
        END IF;
    END IF;

    -- 2-digit area codes with 7-digit local (9 digits total): 03, 05, 06, 07, 08
    IF v_dlen = 9 THEN
        v_p2 := pg_catalog.left(v_digits, 2);
        IF v_p2 IN ('03', '05', '06', '07', '08') THEN
            RETURN pg_catalog.jsonb_build_object(
                'valid', true,
                'kind', 'landline',
                'area_code', v_p2,
                'e164', '+886' || pg_catalog.substr(v_digits, 2),
                'display', v_p2 || '-' || pg_catalog.substr(v_digits, 3, 3) || '-' || pg_catalog.substr(v_digits, 6, 4),
                'extension', v_ext,
                'reason', NULL
            );
        END IF;
    END IF;

    RETURN pg_catalog.jsonb_build_object(
        'valid', false, 'kind', NULL, 'area_code', NULL,
        'e164', NULL, 'display', NULL, 'extension', NULL,
        'reason', 'invalid_format'
    );
END;
$fn$;

-- 13. shuilu_email_check
CREATE OR REPLACE FUNCTION shuilu_email_check(val text)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_norm       text;
    v_at         int;
    v_local      text;
    v_domain     text;
    v_labels     text[];
    v_nlabels    int;
    v_i          int;
    v_lbl        text;
    v_tld        text;
    v_disposable boolean;
    v_suggested  text;
BEGIN
    v_norm := pg_catalog.translate(
        pg_catalog.btrim(val, E' 	
'),
        'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
        'abcdefghijklmnopqrstuvwxyz'
    );

    v_at := pg_catalog.strpos(v_norm, '@');
    IF v_at <= 1 THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', false, 'normalized', NULL, 'local_part', NULL, 'domain', NULL,
            'is_disposable', false, 'suggested_domain', NULL, 'reason', 'invalid_format'
        );
    END IF;

    v_local  := pg_catalog.substr(v_norm, 1, v_at - 1);
    v_domain := pg_catalog.substr(v_norm, v_at + 1);

    IF pg_catalog.strpos(v_domain, '@') > 0 THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', false, 'normalized', NULL, 'local_part', NULL, 'domain', NULL,
            'is_disposable', false, 'suggested_domain', NULL, 'reason', 'invalid_format'
        );
    END IF;

    -- Validate local part
    IF pg_catalog.length(v_local) < 1 OR pg_catalog.length(v_local) > 64
       OR pg_catalog.left(v_local, 1) = '.' OR pg_catalog.right(v_local, 1) = '.'
       OR pg_catalog.strpos(v_local, '..') > 0
       OR v_local !~ '\A[a-z0-9.!#$%&''*+/=?^_`{|}~-]+\Z' THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', false, 'normalized', NULL, 'local_part', NULL, 'domain', NULL,
            'is_disposable', false, 'suggested_domain', NULL, 'reason', 'invalid_format'
        );
    END IF;

    -- Validate domain
    IF pg_catalog.length(v_domain) < 1 OR pg_catalog.length(v_domain) > 253
       OR pg_catalog.strpos(v_domain, '.') = 0 THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', false, 'normalized', NULL, 'local_part', NULL, 'domain', NULL,
            'is_disposable', false, 'suggested_domain', NULL, 'reason', 'invalid_format'
        );
    END IF;

    v_labels  := pg_catalog.string_to_array(v_domain, '.');
    v_nlabels := pg_catalog.array_length(v_labels, 1);
    IF v_nlabels IS NULL OR v_nlabels < 2 THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', false, 'normalized', NULL, 'local_part', NULL, 'domain', NULL,
            'is_disposable', false, 'suggested_domain', NULL, 'reason', 'invalid_format'
        );
    END IF;

    FOR v_i IN 1..v_nlabels LOOP
        v_lbl := v_labels[v_i];
        IF pg_catalog.length(v_lbl) < 1 OR pg_catalog.length(v_lbl) > 63
           OR pg_catalog.left(v_lbl, 1) = '-' OR pg_catalog.right(v_lbl, 1) = '-'
           OR v_lbl !~ '\A[a-z0-9-]+\Z' THEN
            RETURN pg_catalog.jsonb_build_object(
                'valid', false, 'normalized', NULL, 'local_part', NULL, 'domain', NULL,
                'is_disposable', false, 'suggested_domain', NULL, 'reason', 'invalid_format'
            );
        END IF;
    END LOOP;

    v_tld := v_labels[v_nlabels];
    IF pg_catalog.length(v_tld) < 2 OR v_tld !~ '\A[a-z]+\Z' THEN
        RETURN pg_catalog.jsonb_build_object(
            'valid', false, 'normalized', NULL, 'local_part', NULL, 'domain', NULL,
            'is_disposable', false, 'suggested_domain', NULL, 'reason', 'invalid_format'
        );
    END IF;

    v_disposable := v_domain IN (
        'mailinator.com', 'guerrillamail.com', '10minutemail.com', 'tempmail.com',
        'yopmail.com', 'trashmail.com', 'sharklasers.com', 'dispostable.com'
    );

    v_suggested := CASE v_domain
        WHEN 'gmial.com'   THEN 'gmail.com'
        WHEN 'gmal.com'    THEN 'gmail.com'
        WHEN 'gmail.con'   THEN 'gmail.com'
        WHEN 'gamil.com'   THEN 'gmail.com'
        WHEN 'gnail.com'   THEN 'gmail.com'
        WHEN 'yaho.com'    THEN 'yahoo.com'
        WHEN 'yahoo.con'   THEN 'yahoo.com'
        WHEN 'yaho.com.tw' THEN 'yahoo.com.tw'
        WHEN 'yahoo.com.t' THEN 'yahoo.com.tw'
        WHEN 'hotmial.com' THEN 'hotmail.com'
        WHEN 'hotmal.com'  THEN 'hotmail.com'
        WHEN 'hotmail.con' THEN 'hotmail.com'
        WHEN 'outlok.com'  THEN 'outlook.com'
        WHEN 'outllok.com' THEN 'outlook.com'
        WHEN 'outlook.con' THEN 'outlook.com'
        WHEN 'iclod.com'   THEN 'icloud.com'
        WHEN 'icoud.com'   THEN 'icloud.com'
        ELSE NULL
    END;

    RETURN pg_catalog.jsonb_build_object(
        'valid', true,
        'normalized', v_norm,
        'local_part', v_local,
        'domain', v_domain,
        'is_disposable', v_disposable,
        'suggested_domain', v_suggested,
        'reason', NULL
    );
END;
$fn$;

-- 14. shuilu_text_hygiene
CREATE OR REPLACE FUNCTION shuilu_text_hygiene(val text)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_len             int := pg_catalog.length(val);
    v_i               int := 1;
    v_ch              text;
    v_cp              int;
    v_pass1           text := '';
    v_pass2           text;
    v_cleaned         text;
    v_removed         bigint := 0;
    v_normalized      bigint := 0;
    v_has_control     boolean := false;
    v_has_extra_ws    boolean := false;
    v_has_fullwidth   boolean := false;
    v_has_invisible   boolean := false;
    v_collapsed_diff  int;
    v_trimmed_diff    int;
    v_issues          jsonb := '[]'::jsonb;
BEGIN
    -- Pass 1: strip invisible & control chars, convert fullwidth, normalize CRLF/CR to LF
    WHILE v_i <= v_len LOOP
        v_ch := pg_catalog.substr(val, v_i, 1);
        v_cp := pg_catalog.ascii(v_ch);

        IF v_cp IN (8203, 8204, 8205, 65279, 173, 8288) THEN
            v_removed := v_removed + 1;
            v_has_invisible := true;
            v_i := v_i + 1;
        ELSIF (v_cp >= 0 AND v_cp <= 8)
           OR v_cp IN (11, 12, 127)
           OR (v_cp >= 14 AND v_cp <= 31) THEN
            v_removed := v_removed + 1;
            v_has_control := true;
            v_i := v_i + 1;
        ELSIF v_cp = 12288 THEN
            v_pass1 := v_pass1 || ' ';
            v_normalized := v_normalized + 1;
            v_has_fullwidth := true;
            v_i := v_i + 1;
        ELSIF v_cp >= 65281 AND v_cp <= 65374 THEN
            v_pass1 := v_pass1 || pg_catalog.chr(v_cp - 65248);
            v_normalized := v_normalized + 1;
            v_has_fullwidth := true;
            v_i := v_i + 1;
        ELSIF v_cp = 13 THEN
            IF v_i < v_len AND pg_catalog.ascii(pg_catalog.substr(val, v_i + 1, 1)) = 10 THEN
                v_i := v_i + 2;
            ELSE
                v_i := v_i + 1;
            END IF;
            v_pass1 := v_pass1 || E'
';
            v_normalized := v_normalized + 1;
            v_has_extra_ws := true;
        ELSE
            v_pass1 := v_pass1 || v_ch;
            v_i := v_i + 1;
        END IF;
    END LOOP;

    -- Pass 2: collapse consecutive ASCII spaces (' ') to single space
    v_pass2 := pg_catalog.regexp_replace(v_pass1, ' {2,}', ' ', 'g');
    v_collapsed_diff := pg_catalog.length(v_pass1) - pg_catalog.length(v_pass2);
    IF v_collapsed_diff > 0 THEN
        v_normalized := v_normalized + v_collapsed_diff;
        v_has_extra_ws := true;
    END IF;

    -- Pass 3: trim outer ASCII whitespace
    v_cleaned := pg_catalog.btrim(v_pass2, E' 	
');
    v_trimmed_diff := pg_catalog.length(v_pass2) - pg_catalog.length(v_cleaned);
    IF v_trimmed_diff > 0 THEN
        v_normalized := v_normalized + v_trimmed_diff;
        v_has_extra_ws := true;
    END IF;

    -- Sorted issues array (matches Rust BTreeSet<&str> order)
    IF v_has_control THEN
        v_issues := v_issues || pg_catalog.jsonb_build_array('control_chars');
    END IF;
    IF v_has_extra_ws THEN
        v_issues := v_issues || pg_catalog.jsonb_build_array('extra_whitespace');
    END IF;
    IF v_has_fullwidth THEN
        v_issues := v_issues || pg_catalog.jsonb_build_array('fullwidth_ascii');
    END IF;
    IF v_has_invisible THEN
        v_issues := v_issues || pg_catalog.jsonb_build_array('invisible_chars');
    END IF;

    RETURN pg_catalog.jsonb_build_object(
        'clean', (v_cleaned = val),
        'cleaned', v_cleaned,
        'issues', v_issues,
        'removed_count', v_removed,
        'normalized_count', v_normalized
    );
END;
$fn$;

-- 15. shuilu_jsonb_gate
CREATE OR REPLACE FUNCTION shuilu_jsonb_gate(doc jsonb, rules jsonb)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_rec          record;
    v_field        text;
    v_rule         jsonb;
    v_errors       jsonb := '[]'::jsonb;
    v_checked      bigint := 0;
    v_passed       bigint := 0;
    v_errs_before  int;
    v_has_key      boolean;
    v_val          jsonb;
    v_val_type     text;
    v_val_str      text;
    v_val_num      numeric;
    v_required     boolean;
    v_is_missing   boolean;
    v_exp_type     text;
    v_type_ok      boolean;
    v_num          numeric;
    v_min_len      bigint;
    v_max_len      bigint;
    v_bound_str    text;
    v_bound_num    numeric;
    v_vname        text;
    v_vok          boolean;
    v_score        numeric;
    -- Inline validator locals
    v_s            text;
    v_norm         text;
    v_code         int;
    v_d1           int;
    v_sum          int;
    v_p            int;
    v_i            int;
    v_len          int;
    v_pos          int;
    v_d            int;
    v_chk          int;
    v_w_id         int[] := ARRAY[7, 6, 5, 4, 3, 2, 1, 1];
    v_w_ubn        int[] := ARRAY[1, 2, 1, 2, 1, 2, 4, 1];
    v_m            text[];
    v_before       text;
    v_blen         int;
    v_tail4        text;
    v_tail3        text;
    v_cleaned      text;
    v_rest         text;
    v_digits       text;
    v_dlen         int;
    v_at           int;
    v_local        text;
    v_domain       text;
    v_labels       text[];
    v_nlabels      int;
    v_lbl          text;
    v_tld          text;
BEGIN
    IF pg_catalog.jsonb_typeof(doc) <> 'object' THEN
        RAISE EXCEPTION 'shuilu: doc must be a JSON object' USING ERRCODE = '22023';
    END IF;
    IF pg_catalog.jsonb_typeof(rules) <> 'object' THEN
        RAISE EXCEPTION 'shuilu: rules must be a JSON object' USING ERRCODE = '22023';
    END IF;

    FOR v_rec IN
        SELECT k, v
        FROM pg_catalog.jsonb_each(rules) AS t(k, v)
        ORDER BY k COLLATE "C"
    LOOP
        v_field := v_rec.k;
        v_rule  := v_rec.v;

        IF pg_catalog.jsonb_typeof(v_rule) <> 'object' THEN
            RAISE EXCEPTION 'shuilu: rule for field ''%'' must be a JSON object', v_field
                USING ERRCODE = '22023';
        END IF;

        -- Upfront rule schema validation
        IF v_rule ? 'required' AND pg_catalog.jsonb_typeof(v_rule->'required') <> 'boolean' THEN
            RAISE EXCEPTION 'shuilu: rule.required for field ''%'' must be a boolean', v_field
                USING ERRCODE = '22023';
        END IF;
        IF v_rule ? 'type' THEN
            IF pg_catalog.jsonb_typeof(v_rule->'type') <> 'string' THEN
                RAISE EXCEPTION 'shuilu: rule.type for field ''%'' must be a string', v_field
                    USING ERRCODE = '22023';
            END IF;
            v_exp_type := v_rule->>'type';
            IF v_exp_type NOT IN ('string', 'number', 'integer', 'boolean', 'array', 'object') THEN
                RAISE EXCEPTION 'shuilu: unsupported rule.type ''%'' for field ''%''', v_exp_type, v_field
                    USING ERRCODE = '22023';
            END IF;
        END IF;
        IF v_rule ? 'in' AND pg_catalog.jsonb_typeof(v_rule->'in') <> 'array' THEN
            RAISE EXCEPTION 'shuilu: rule.in for field ''%'' must be a JSON array', v_field
                USING ERRCODE = '22023';
        END IF;
        IF v_rule ? 'validator' THEN
            IF pg_catalog.jsonb_typeof(v_rule->'validator') <> 'string' THEN
                RAISE EXCEPTION 'shuilu: rule.validator for field ''%'' must be a string', v_field
                    USING ERRCODE = '22023';
            END IF;
            v_vname := v_rule->>'validator';
            IF v_vname NOT IN (
                'tw_national_id', 'tw_arc', 'tw_ubn', 'tw_invoice', 'tw_mobile_barcode',
                'tw_donate_code', 'tw_natural_person_cert', 'luhn', 'gtin', 'tw_phone', 'email'
            ) THEN
                RAISE EXCEPTION 'shuilu: unknown validator ''%''', v_vname
                    USING ERRCODE = '22023';
            END IF;
        END IF;

        v_checked := v_checked + 1;
        v_errs_before := pg_catalog.jsonb_array_length(v_errors);

        v_has_key := (doc ? v_field);
        IF v_has_key THEN
            v_val      := doc -> v_field;
            v_val_type := pg_catalog.jsonb_typeof(v_val);
        ELSE
            v_val      := NULL;
            v_val_type := NULL;
        END IF;

        -- 1. required
        v_required := COALESCE((v_rule->>'required')::boolean, false);
        v_is_missing := (NOT v_has_key)
                     OR (v_val_type = 'null')
                     OR (v_val_type = 'string' AND (doc ->> v_field) = '');
        IF v_required AND v_is_missing THEN
            v_errors := v_errors || pg_catalog.jsonb_build_array(
                pg_catalog.jsonb_build_object(
                    'field', v_field,
                    'rule', 'required',
                    'message', 'field is required'
                )
            );
            CONTINUE;
        END IF;

        IF (NOT v_has_key) OR (v_val_type = 'null') THEN
            v_passed := v_passed + 1;
            CONTINUE;
        END IF;

        -- 2. type
        IF v_rule ? 'type' THEN
            v_exp_type := v_rule->>'type';
            v_type_ok := CASE v_exp_type
                WHEN 'string'  THEN v_val_type = 'string'
                WHEN 'number'  THEN v_val_type = 'number'
                WHEN 'integer' THEN v_val_type = 'number'
                                AND ((v_val::text)::numeric = pg_catalog.trunc((v_val::text)::numeric))
                WHEN 'boolean' THEN v_val_type = 'boolean'
                WHEN 'array'   THEN v_val_type = 'array'
                WHEN 'object'  THEN v_val_type = 'object'
                ELSE false
            END;
            IF NOT v_type_ok THEN
                v_errors := v_errors || pg_catalog.jsonb_build_array(
                    pg_catalog.jsonb_build_object(
                        'field', v_field,
                        'rule', 'type',
                        'message', 'expected type ' || v_exp_type
                    )
                );
                CONTINUE;
            END IF;
        END IF;

        -- 3. min_length / max_length
        IF v_rule ? 'min_length' THEN
            IF pg_catalog.jsonb_typeof(v_rule->'min_length') <> 'number' THEN
                RAISE EXCEPTION 'shuilu: rule.min_length for field ''%'' must be a non-negative integer', v_field
                    USING ERRCODE = '22023';
            END IF;
            v_num := ((v_rule->'min_length')::text)::numeric;
            IF v_num < 0 OR v_num <> pg_catalog.trunc(v_num) OR v_num > 9223372036854775807 THEN
                RAISE EXCEPTION 'shuilu: rule.min_length for field ''%'' must be a non-negative integer', v_field
                    USING ERRCODE = '22023';
            END IF;
            v_min_len := pg_catalog.trunc(v_num)::bigint;
            IF v_val_type = 'string' AND pg_catalog.length(doc ->> v_field) < v_min_len THEN
                v_errors := v_errors || pg_catalog.jsonb_build_array(
                    pg_catalog.jsonb_build_object(
                        'field', v_field,
                        'rule', 'min_length',
                        'message', 'length must be at least ' || v_min_len::text
                    )
                );
            END IF;
        END IF;

        IF v_rule ? 'max_length' THEN
            IF pg_catalog.jsonb_typeof(v_rule->'max_length') <> 'number' THEN
                RAISE EXCEPTION 'shuilu: rule.max_length for field ''%'' must be a non-negative integer', v_field
                    USING ERRCODE = '22023';
            END IF;
            v_num := ((v_rule->'max_length')::text)::numeric;
            IF v_num < 0 OR v_num <> pg_catalog.trunc(v_num) OR v_num > 9223372036854775807 THEN
                RAISE EXCEPTION 'shuilu: rule.max_length for field ''%'' must be a non-negative integer', v_field
                    USING ERRCODE = '22023';
            END IF;
            v_max_len := pg_catalog.trunc(v_num)::bigint;
            IF v_val_type = 'string' AND pg_catalog.length(doc ->> v_field) > v_max_len THEN
                v_errors := v_errors || pg_catalog.jsonb_build_array(
                    pg_catalog.jsonb_build_object(
                        'field', v_field,
                        'rule', 'max_length',
                        'message', 'length must be at most ' || v_max_len::text
                    )
                );
            END IF;
        END IF;

        -- 4. min / max
        IF v_rule ? 'min' THEN
            IF pg_catalog.jsonb_typeof(v_rule->'min') <> 'number' THEN
                RAISE EXCEPTION 'shuilu: rule.min for field ''%'' must be a number', v_field
                    USING ERRCODE = '22023';
            END IF;
            v_bound_str := (v_rule->'min')::text;
            v_bound_num := v_bound_str::numeric;
            IF v_val_type = 'number' THEN
                v_val_num := (v_val::text)::numeric;
                IF v_val_num < v_bound_num THEN
                    v_errors := v_errors || pg_catalog.jsonb_build_array(
                        pg_catalog.jsonb_build_object(
                            'field', v_field,
                            'rule', 'min',
                            'message', 'value must be at least ' || v_bound_str
                        )
                    );
                END IF;
            END IF;
        END IF;

        IF v_rule ? 'max' THEN
            IF pg_catalog.jsonb_typeof(v_rule->'max') <> 'number' THEN
                RAISE EXCEPTION 'shuilu: rule.max for field ''%'' must be a number', v_field
                    USING ERRCODE = '22023';
            END IF;
            v_bound_str := (v_rule->'max')::text;
            v_bound_num := v_bound_str::numeric;
            IF v_val_type = 'number' THEN
                v_val_num := (v_val::text)::numeric;
                IF v_val_num > v_bound_num THEN
                    v_errors := v_errors || pg_catalog.jsonb_build_array(
                        pg_catalog.jsonb_build_object(
                            'field', v_field,
                            'rule', 'max',
                            'message', 'value must be at most ' || v_bound_str
                        )
                    );
                END IF;
            END IF;
        END IF;

        -- 5. in
        IF v_rule ? 'in' THEN
            IF NOT EXISTS (
                SELECT 1
                FROM pg_catalog.jsonb_array_elements(v_rule->'in') AS elem
                WHERE elem = v_val
            ) THEN
                v_errors := v_errors || pg_catalog.jsonb_build_array(
                    pg_catalog.jsonb_build_object(
                        'field', v_field,
                        'rule', 'in',
                        'message', 'value is not in allowed set'
                    )
                );
            END IF;
        END IF;

        -- 6. validator (inlined for zero non-pg_catalog dependencies)
        IF v_rule ? 'validator' THEN
            v_vname := v_rule->>'validator';
            IF v_val_type <> 'string' THEN
                v_errors := v_errors || pg_catalog.jsonb_build_array(
                    pg_catalog.jsonb_build_object(
                        'field', v_field,
                        'rule', 'validator',
                        'message', 'validator ' || v_vname || ' requires a string'
                    )
                );
            ELSE
                v_s := doc ->> v_field;
                v_vok := false;

                IF v_vname = 'tw_national_id' THEN
                    v_norm := pg_catalog.translate(pg_catalog.btrim(v_s, E' 	
'), 'abcdefghijklmnopqrstuvwxyz', 'ABCDEFGHIJKLMNOPQRSTUVWXYZ');
                    IF pg_catalog.length(v_norm) = 10 AND v_norm ~ '\A[A-Z][12][0-9]{8}\Z' THEN
                        v_code := CASE pg_catalog.substr(v_norm, 1, 1)
                            WHEN 'A' THEN 10 WHEN 'B' THEN 11 WHEN 'C' THEN 12 WHEN 'D' THEN 13
                            WHEN 'E' THEN 14 WHEN 'F' THEN 15 WHEN 'G' THEN 16 WHEN 'H' THEN 17
                            WHEN 'I' THEN 34 WHEN 'J' THEN 18 WHEN 'K' THEN 19 WHEN 'L' THEN 20
                            WHEN 'M' THEN 21 WHEN 'N' THEN 22 WHEN 'O' THEN 35 WHEN 'P' THEN 23
                            WHEN 'Q' THEN 24 WHEN 'R' THEN 25 WHEN 'S' THEN 26 WHEN 'T' THEN 27
                            WHEN 'U' THEN 28 WHEN 'V' THEN 29 WHEN 'W' THEN 32 WHEN 'X' THEN 30
                            WHEN 'Y' THEN 31 WHEN 'Z' THEN 33 ELSE NULL END;
                        IF v_code IS NOT NULL THEN
                            v_sum := (v_code / 10) + (v_code % 10) * 9 + (pg_catalog.ascii(pg_catalog.substr(v_norm, 2, 1)) - 48) * 8;
                            FOR v_i IN 1..8 LOOP
                                v_sum := v_sum + (pg_catalog.ascii(pg_catalog.substr(v_norm, v_i + 2, 1)) - 48) * v_w_id[v_i];
                            END LOOP;
                            v_vok := (v_sum % 10 = 0);
                        END IF;
                    END IF;

                ELSIF v_vname = 'tw_arc' THEN
                    v_norm := pg_catalog.translate(pg_catalog.btrim(v_s, E' 	
'), 'abcdefghijklmnopqrstuvwxyz', 'ABCDEFGHIJKLMNOPQRSTUVWXYZ');
                    IF pg_catalog.length(v_norm) = 10 AND v_norm ~ '\A[A-Z][89ABCD][0-9]{8}\Z' THEN
                        v_code := CASE pg_catalog.substr(v_norm, 1, 1)
                            WHEN 'A' THEN 10 WHEN 'B' THEN 11 WHEN 'C' THEN 12 WHEN 'D' THEN 13
                            WHEN 'E' THEN 14 WHEN 'F' THEN 15 WHEN 'G' THEN 16 WHEN 'H' THEN 17
                            WHEN 'I' THEN 34 WHEN 'J' THEN 18 WHEN 'K' THEN 19 WHEN 'L' THEN 20
                            WHEN 'M' THEN 21 WHEN 'N' THEN 22 WHEN 'O' THEN 35 WHEN 'P' THEN 23
                            WHEN 'Q' THEN 24 WHEN 'R' THEN 25 WHEN 'S' THEN 26 WHEN 'T' THEN 27
                            WHEN 'U' THEN 28 WHEN 'V' THEN 29 WHEN 'W' THEN 32 WHEN 'X' THEN 30
                            WHEN 'Y' THEN 31 WHEN 'Z' THEN 33 ELSE NULL END;
                        v_d1 := CASE pg_catalog.substr(v_norm, 2, 1)
                            WHEN '8' THEN 8 WHEN '9' THEN 9 WHEN 'A' THEN 0 WHEN 'B' THEN 1 WHEN 'C' THEN 2 WHEN 'D' THEN 3 ELSE NULL END;
                        IF v_code IS NOT NULL AND v_d1 IS NOT NULL THEN
                            v_sum := (v_code / 10) + (v_code % 10) * 9 + v_d1 * 8;
                            FOR v_i IN 1..8 LOOP
                                v_sum := v_sum + (pg_catalog.ascii(pg_catalog.substr(v_norm, v_i + 2, 1)) - 48) * v_w_id[v_i];
                            END LOOP;
                            v_vok := (v_sum % 10 = 0);
                        END IF;
                    END IF;

                ELSIF v_vname = 'tw_ubn' THEN
                    v_norm := pg_catalog.btrim(v_s, E' 	
');
                    IF pg_catalog.length(v_norm) = 8 AND v_norm ~ '\A[0-9]{8}\Z' THEN
                        v_sum := 0;
                        FOR v_i IN 1..8 LOOP
                            v_p := (pg_catalog.ascii(pg_catalog.substr(v_norm, v_i, 1)) - 48) * v_w_ubn[v_i];
                            v_sum := v_sum + (v_p / 10) + (v_p % 10);
                        END LOOP;
                        v_vok := (v_sum % 5 = 0) OR (pg_catalog.substr(v_norm, 7, 1) = '7' AND ((v_sum + 1) % 5 = 0));
                    END IF;

                ELSIF v_vname = 'tw_invoice' THEN
                    v_norm := pg_catalog.translate(pg_catalog.btrim(v_s, E' 	
'), 'abcdefghijklmnopqrstuvwxyz', 'ABCDEFGHIJKLMNOPQRSTUVWXYZ');
                    v_vok := v_norm ~ '\A[A-Z]{2}-?[0-9]{8}\Z';

                ELSIF v_vname = 'tw_mobile_barcode' THEN
                    v_norm := pg_catalog.btrim(v_s, E' 	
');
                    v_vok := pg_catalog.length(v_norm) = 8 AND v_norm ~ '\A/[0-9A-Z.+-]{7}\Z';

                ELSIF v_vname = 'tw_donate_code' THEN
                    v_norm := pg_catalog.btrim(v_s, E' 	
');
                    v_vok := v_norm ~ '\A[0-9]{3,7}\Z';

                ELSIF v_vname = 'tw_natural_person_cert' THEN
                    v_norm := pg_catalog.btrim(v_s, E' 	
');
                    v_vok := pg_catalog.length(v_norm) = 16 AND v_norm ~ '\A[A-Z]{2}[0-9]{14}\Z';

                ELSIF v_vname = 'luhn' THEN
                    v_cleaned := pg_catalog.translate(pg_catalog.btrim(v_s, E' 	
'), ' -', '');
                    v_len := pg_catalog.length(v_cleaned);
                    IF v_len >= 2 AND v_len <= 32 AND v_cleaned ~ '\A[0-9]+\Z' THEN
                        v_sum := 0; v_pos := 0;
                        FOR v_i IN REVERSE v_len..1 LOOP
                            v_d := pg_catalog.ascii(pg_catalog.substr(v_cleaned, v_i, 1)) - 48;
                            IF (v_pos % 2) = 1 THEN
                                v_d := v_d * 2;
                                IF v_d > 9 THEN v_d := v_d - 9; END IF;
                            END IF;
                            v_sum := v_sum + v_d;
                            v_pos := v_pos + 1;
                        END LOOP;
                        v_vok := (v_sum % 10 = 0);
                    END IF;

                ELSIF v_vname = 'gtin' THEN
                    v_cleaned := pg_catalog.translate(pg_catalog.btrim(v_s, E' 	
'), ' -', '');
                    v_len := pg_catalog.length(v_cleaned);
                    IF v_len IN (8, 12, 13, 14) AND v_cleaned ~ '\A[0-9]+\Z' THEN
                        v_chk := pg_catalog.ascii(pg_catalog.substr(v_cleaned, v_len, 1)) - 48;
                        v_sum := 0; v_pos := 0;
                        FOR v_i IN REVERSE (v_len - 1)..1 LOOP
                            v_d := pg_catalog.ascii(pg_catalog.substr(v_cleaned, v_i, 1)) - 48;
                            v_sum := v_sum + v_d * (CASE WHEN (v_pos % 2) = 0 THEN 3 ELSE 1 END);
                            v_pos := v_pos + 1;
                        END LOOP;
                        v_vok := (((10 - (v_sum % 10)) % 10) = v_chk);
                    END IF;

                ELSIF v_vname = 'tw_phone' THEN
                    v_norm := pg_catalog.btrim(v_s, E' 	
');
                    IF v_norm <> '' THEN
                        v_m := pg_catalog.regexp_match(v_norm, '\A([\s\S]*[^0-9])?([0-9]+)\Z');
                        IF v_m IS NOT NULL AND v_m[1] IS NOT NULL THEN
                            v_before := pg_catalog.btrim(v_m[1], E' 	
');
                            v_blen   := pg_catalog.length(v_before);
                            IF v_blen >= 1 AND pg_catalog.right(v_before, 1) = '#' THEN
                                v_norm := pg_catalog.btrim(pg_catalog.left(v_before, v_blen - 1), E' 	
');
                            ELSIF v_blen >= 2 AND pg_catalog.right(v_before, 2) = '分機' THEN
                                v_norm := pg_catalog.btrim(pg_catalog.left(v_before, v_blen - 2), E' 	
');
                            ELSIF v_blen >= 1 AND pg_catalog.right(v_before, 1) = '轉' THEN
                                v_norm := pg_catalog.btrim(pg_catalog.left(v_before, v_blen - 1), E' 	
');
                            ELSE
                                v_tail4 := CASE WHEN v_blen >= 4 THEN pg_catalog.translate(pg_catalog.right(v_before, 4), 'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz') ELSE '' END;
                                v_tail3 := CASE WHEN v_blen >= 3 THEN pg_catalog.translate(pg_catalog.right(v_before, 3), 'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz') ELSE '' END;
                                IF v_tail4 = 'ext.' THEN
                                    v_norm := pg_catalog.btrim(pg_catalog.left(v_before, v_blen - 4), E' 	
');
                                ELSIF v_tail3 = 'ext' THEN
                                    v_norm := pg_catalog.btrim(pg_catalog.left(v_before, v_blen - 3), E' 	
');
                                END IF;
                            END IF;
                        END IF;
                        v_cleaned := pg_catalog.translate(v_norm, ' -().', '');
                        IF pg_catalog.left(v_cleaned, 4) = '+886' THEN
                            v_rest := pg_catalog.substr(v_cleaned, 5);
                            v_digits := CASE WHEN pg_catalog.left(v_rest, 1) = '0' THEN v_rest ELSE '0' || v_rest END;
                        ELSIF pg_catalog.left(v_cleaned, 3) = '886' AND pg_catalog.length(v_cleaned) >= 11 THEN
                            v_rest := pg_catalog.substr(v_cleaned, 4);
                            v_digits := CASE WHEN pg_catalog.left(v_rest, 1) = '0' THEN v_rest ELSE '0' || v_rest END;
                        ELSE
                            v_digits := v_cleaned;
                        END IF;
                        v_dlen := pg_catalog.length(v_digits);
                        IF v_dlen > 0 AND v_digits ~ '\A[0-9]+\Z' THEN
                            IF (v_dlen = 10 AND pg_catalog.left(v_digits, 2) IN ('09', '02', '04'))
                               OR (v_dlen = 9 AND pg_catalog.left(v_digits, 4) = '0836')
                               OR (v_dlen = 9 AND pg_catalog.left(v_digits, 3) IN ('037', '049', '082', '089'))
                               OR (v_dlen = 9 AND pg_catalog.left(v_digits, 2) IN ('03', '05', '06', '07', '08')) THEN
                                v_vok := true;
                            END IF;
                        END IF;
                    END IF;

                ELSIF v_vname = 'email' THEN
                    v_norm := pg_catalog.translate(pg_catalog.btrim(v_s, E' 	
'), 'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz');
                    v_at := pg_catalog.strpos(v_norm, '@');
                    IF v_at > 1 THEN
                        v_local  := pg_catalog.substr(v_norm, 1, v_at - 1);
                        v_domain := pg_catalog.substr(v_norm, v_at + 1);
                        IF pg_catalog.strpos(v_domain, '@') = 0
                           AND pg_catalog.length(v_local) BETWEEN 1 AND 64
                           AND pg_catalog.left(v_local, 1) <> '.' AND pg_catalog.right(v_local, 1) <> '.'
                           AND pg_catalog.strpos(v_local, '..') = 0
                           AND v_local ~ '\A[a-z0-9.!#$%&''*+/=?^_`{|}~-]+\Z'
                           AND pg_catalog.length(v_domain) BETWEEN 1 AND 253
                           AND pg_catalog.strpos(v_domain, '.') > 0 THEN
                            v_labels  := pg_catalog.string_to_array(v_domain, '.');
                            v_nlabels := pg_catalog.array_length(v_labels, 1);
                            IF v_nlabels IS NOT NULL AND v_nlabels >= 2 THEN
                                v_vok := true;
                                FOR v_i IN 1..v_nlabels LOOP
                                    v_lbl := v_labels[v_i];
                                    IF pg_catalog.length(v_lbl) < 1 OR pg_catalog.length(v_lbl) > 63
                                       OR pg_catalog.left(v_lbl, 1) = '-' OR pg_catalog.right(v_lbl, 1) = '-'
                                       OR v_lbl !~ '\A[a-z0-9-]+\Z' THEN
                                        v_vok := false;
                                        EXIT;
                                    END IF;
                                END LOOP;
                                IF v_vok THEN
                                    v_tld := v_labels[v_nlabels];
                                    IF pg_catalog.length(v_tld) < 2 OR v_tld !~ '\A[a-z]+\Z' THEN
                                        v_vok := false;
                                    END IF;
                                END IF;
                            END IF;
                        END IF;
                    END IF;
                END IF;

                IF NOT v_vok THEN
                    v_errors := v_errors || pg_catalog.jsonb_build_array(
                        pg_catalog.jsonb_build_object(
                            'field', v_field,
                            'rule', 'validator',
                            'message', 'failed validator ' || v_vname
                        )
                    );
                END IF;
            END IF;
        END IF;

        IF pg_catalog.jsonb_array_length(v_errors) = v_errs_before THEN
            v_passed := v_passed + 1;
        END IF;
    END LOOP;

    IF v_checked <= 0 THEN
        v_score := 100.00::numeric;
    ELSE
        v_score := pg_catalog.round((v_passed::numeric * 100) / v_checked::numeric, 2);
    END IF;

    RETURN pg_catalog.jsonb_build_object(
        'valid', (pg_catalog.jsonb_array_length(v_errors) = 0),
        'score', v_score,
        'checked_fields', v_checked,
        'passed_fields', v_passed,
        'error_count', pg_catalog.jsonb_array_length(v_errors),
        'errors', v_errors
    );
END;
$fn$;

-- 16. shuilu_record_dq_score
CREATE OR REPLACE FUNCTION shuilu_record_dq_score(checks jsonb)
RETURNS numeric
LANGUAGE plpgsql
IMMUTABLE PARALLEL SAFE STRICT
AS $fn$
DECLARE
    v_kind        text;
    v_rec         record;
    v_total       numeric := 0;
    v_passed_sum  numeric := 0;
    v_idx         int := 0;
    v_elem        jsonb;
    v_w           numeric;
BEGIN
    v_kind := pg_catalog.jsonb_typeof(checks);

    IF v_kind = 'object' THEN
        FOR v_rec IN SELECT k, v FROM pg_catalog.jsonb_each(checks) AS t(k, v) LOOP
            IF pg_catalog.jsonb_typeof(v_rec.v) <> 'boolean' THEN
                RAISE EXCEPTION 'shuilu: check ''%'' must have a boolean value', v_rec.k
                    USING ERRCODE = '22023';
            END IF;
            v_total := v_total + 1;
            IF (v_rec.v::text)::boolean THEN
                v_passed_sum := v_passed_sum + 1;
            END IF;
        END LOOP;
        IF v_total = 0 THEN
            RETURN 100.00::numeric;
        END IF;
        RETURN pg_catalog.round((v_passed_sum * 100) / v_total, 2);

    ELSIF v_kind = 'array' THEN
        FOR v_elem IN SELECT e FROM pg_catalog.jsonb_array_elements(checks) AS e LOOP
            IF pg_catalog.jsonb_typeof(v_elem) <> 'object' THEN
                RAISE EXCEPTION 'shuilu: checks[%] must be a JSON object', v_idx
                    USING ERRCODE = '22023';
            END IF;
            IF (NOT (v_elem ? 'passed')) OR pg_catalog.jsonb_typeof(v_elem->'passed') <> 'boolean' THEN
                RAISE EXCEPTION 'shuilu: checks[%].passed must be a boolean', v_idx
                    USING ERRCODE = '22023';
            END IF;
            IF v_elem ? 'weight' THEN
                IF pg_catalog.jsonb_typeof(v_elem->'weight') <> 'number' THEN
                    RAISE EXCEPTION 'shuilu: checks[%].weight must be a number', v_idx
                        USING ERRCODE = '22023';
                END IF;
                v_w := ((v_elem->'weight')::text)::numeric;
                IF v_w <= 0 THEN
                    RAISE EXCEPTION 'shuilu: checks[%].weight must be > 0', v_idx
                        USING ERRCODE = '22023';
                END IF;
            ELSE
                v_w := 1;
            END IF;
            v_total := v_total + v_w;
            IF ((v_elem->'passed')::text)::boolean THEN
                v_passed_sum := v_passed_sum + v_w;
            END IF;
            v_idx := v_idx + 1;
        END LOOP;
        IF v_total = 0 THEN
            RETURN 100.00::numeric;
        END IF;
        RETURN pg_catalog.round((v_passed_sum * 100) / v_total, 2);

    ELSE
        RAISE EXCEPTION 'shuilu: checks must be a JSON object or JSON array'
            USING ERRCODE = '22023';
    END IF;
END;
$fn$;

$_shuilu_portable_$
);
