-- shuilu_portable 0.1.0 True 3-Way Test Oracle (Differential Testing)
-- Way 1: Rust shuilu 0.1.0 (schema shuilu_rust)
-- Way 2: shuilu_portable 0.1.0 standalone SQL (schema sp_std)
-- Way 3: shuilu_portable 0.1.0 via pg_tle (schema sp_tle)
\set ON_ERROR_STOP on
\pset pager off

BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

CREATE TEMP TABLE oracle_results (
    id serial PRIMARY KEY,
    category text NOT NULL,
    fn_name text NOT NULL,
    case_desc text NOT NULL,
    matched boolean NOT NULL,
    rust_val text,
    std_val text,
    tle_val text
);

\echo === 1. Catalog & Attribute Parity (pg_proc + pg_depend) ===
SELECT
    n.nspname AS schema_name,
    count(*) AS fn_count,
    count(*) FILTER (WHERE p.provolatile = 'i') AS immutable_cnt,
    count(*) FILTER (WHERE p.proparallel = 's') AS parallel_safe_cnt,
    count(*) FILTER (WHERE p.proisstrict) AS strict_cnt
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('shuilu_rust', 'sp_std', 'sp_tle')
GROUP BY n.nspname
ORDER BY n.nspname;

DO $$
DECLARE
    v_cnt_rust int;
    v_cnt_std int;
    v_cnt_tle int;
    v_sig_diff_std int;
    v_sig_diff_tle int;
    v_non_cat_deps int;
    v_attr_ok boolean;
BEGIN
    SELECT count(*) INTO v_cnt_rust FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'shuilu_rust';
    SELECT count(*) INTO v_cnt_std  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'sp_std';
    SELECT count(*) INTO v_cnt_tle  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'sp_tle';

    SELECT bool_and(p.provolatile = 'i' AND p.proparallel = 's' AND p.proisstrict)
    INTO v_attr_ok
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname IN ('shuilu_rust', 'sp_std', 'sp_tle');

    INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
    VALUES (
        'catalog', 'pg_proc_parity', '16_functions_and_attributes',
        (v_cnt_rust = 16 AND v_cnt_std = 16 AND v_cnt_tle = 16 AND v_attr_ok),
        v_cnt_rust::text, v_cnt_std::text, v_cnt_tle::text
    );

    WITH r AS (
        SELECT p.proname, pg_get_function_arguments(p.oid) AS args, pg_get_function_result(p.oid) AS res
        FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'shuilu_rust'
    ), s AS (
        SELECT p.proname, pg_get_function_arguments(p.oid) AS args, pg_get_function_result(p.oid) AS res
        FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'sp_std'
    ), t AS (
        SELECT p.proname, pg_get_function_arguments(p.oid) AS args, pg_get_function_result(p.oid) AS res
        FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'sp_tle'
    )
    SELECT
        (SELECT count(*) FROM (SELECT * FROM r EXCEPT SELECT * FROM s UNION ALL SELECT * FROM s EXCEPT SELECT * FROM r) x),
        (SELECT count(*) FROM (SELECT * FROM r EXCEPT SELECT * FROM t UNION ALL SELECT * FROM t EXCEPT SELECT * FROM r) y)
    INTO v_sig_diff_std, v_sig_diff_tle;

    INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
    VALUES (
        'catalog', 'pg_proc_parity', 'exact_signature_and_return_type_parity',
        (v_sig_diff_std = 0 AND v_sig_diff_tle = 0),
        '0', v_sig_diff_std::text, v_sig_diff_tle::text
    );

    SELECT count(*) INTO v_non_cat_deps
    FROM pg_depend d
    JOIN pg_proc p ON p.oid = d.objid
    JOIN pg_namespace n ON n.oid = p.pronamespace
    LEFT JOIN pg_proc rp ON d.refclassid = 'pg_proc'::regclass AND rp.oid = d.refobjid
    LEFT JOIN pg_namespace rn ON rn.oid = rp.pronamespace
    WHERE n.nspname IN ('sp_std', 'sp_tle')
      AND d.refclassid = 'pg_proc'::regclass
      AND rn.nspname IS DISTINCT FROM 'pg_catalog';

    INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
    VALUES (
        'catalog', 'pg_proc_parity', 'zero_non_pg_catalog_proc_deps',
        (v_non_cat_deps = 0),
        '0', v_non_cat_deps::text, v_non_cat_deps::text
    );
END $$;

\echo === 2. Running 3-Way Oracle Vectors (All 16 Functions) ===
DO $$
DECLARE
    v_r text;
    v_s text;
    v_t text;
    v_i int;
    v_j int;
    v_in text;
    v_doc jsonb;
    v_rules jsonb;
    v_chk jsonb;
    v_letters text[] := ARRAY['A','B','C','D','E','F','G','H','I','J','K','L','M','N','O','P','Q','R','S','T','U','V','W','X','Y','Z'];
    v_codes   int[]  := ARRAY[ 10, 11, 12, 13, 14, 15, 16, 17, 34, 18, 19, 20, 21, 22, 35, 23, 24, 25, 26, 27, 28, 29, 32, 30, 31, 33];
    v_c int;
    v_g int;
    v_body text;
    v_sum int;
    v_cd int;
    v_arr text[];
BEGIN
    -- =====================================================================
    -- 1. shuilu_tw_national_id_valid (118 vectors: all 26 counties M/F + badchk + edge)
    -- =====================================================================
    FOR v_i IN 1..26 LOOP
        FOR v_g IN 1..2 LOOP
            v_c := v_codes[v_i];
            v_body := lpad(((v_i * 123456 + v_g * 777) % 10000000)::text, 7, '0');
            v_sum := (v_c / 10) + (v_c % 10) * 9 + v_g * 8
                   + (substr(v_body,1,1)::int)*7 + (substr(v_body,2,1)::int)*6
                   + (substr(v_body,3,1)::int)*5 + (substr(v_body,4,1)::int)*4
                   + (substr(v_body,5,1)::int)*3 + (substr(v_body,6,1)::int)*2
                   + (substr(v_body,7,1)::int)*1;
            v_cd := (10 - (v_sum % 10)) % 10;
            v_in := CASE WHEN v_i % 3 = 0 THEN '  ' || lower(v_letters[v_i]) || v_g::text || v_body || v_cd::text || E'\t'
                         ELSE v_letters[v_i] || v_g::text || v_body || v_cd::text END;
            v_r := shuilu_rust.shuilu_tw_national_id_valid(v_in)::text;
            v_s := sp_std.shuilu_tw_national_id_valid(v_in)::text;
            v_t := sp_tle.shuilu_tw_national_id_valid(v_in)::text;
            INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
            VALUES ('oracle', 'shuilu_tw_national_id_valid', 'valid_' || v_letters[v_i] || '_' || v_g, (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);

            v_in := v_letters[v_i] || v_g::text || v_body || ((v_cd + 1) % 10)::text;
            v_r := shuilu_rust.shuilu_tw_national_id_valid(v_in)::text;
            v_s := sp_std.shuilu_tw_national_id_valid(v_in)::text;
            v_t := sp_tle.shuilu_tw_national_id_valid(v_in)::text;
            INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
            VALUES ('oracle', 'shuilu_tw_national_id_valid', 'badchk_' || v_letters[v_i] || '_' || v_g, (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
        END LOOP;
    END LOOP;

    v_arr := ARRAY[
        '', '   ', 'A12345678', 'A1234567890', 'A023456789', 'A323456789', 'A800000005', 'AC00000003',
        '1123456789', 'A12345678X', E'A123456789\n', E'\u3000A123456789', 'Ａ123456789', 'A１23456789'
    ];
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_tw_national_id_valid(v_in)::text;
        v_s := sp_std.shuilu_tw_national_id_valid(v_in)::text;
        v_t := sp_tle.shuilu_tw_national_id_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_national_id_valid', 'edge_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 2. shuilu_tw_national_id_parse (90 vectors: all 26 counties valid + badchk + invalid)
    -- =====================================================================
    FOR v_i IN 1..26 LOOP
        v_g := CASE WHEN v_i % 2 = 0 THEN 2 ELSE 1 END;
        v_c := v_codes[v_i];
        v_body := lpad(((v_i * 654321) % 10000000)::text, 7, '0');
        v_sum := (v_c / 10) + (v_c % 10) * 9 + v_g * 8
               + (substr(v_body,1,1)::int)*7 + (substr(v_body,2,1)::int)*6
               + (substr(v_body,3,1)::int)*5 + (substr(v_body,4,1)::int)*4
               + (substr(v_body,5,1)::int)*3 + (substr(v_body,6,1)::int)*2
               + (substr(v_body,7,1)::int)*1;
        v_cd := (10 - (v_sum % 10)) % 10;

        v_in := ' ' || lower(v_letters[v_i]) || v_g::text || v_body || v_cd::text || ' ';
        v_r := shuilu_rust.shuilu_tw_national_id_parse(v_in)::text;
        v_s := sp_std.shuilu_tw_national_id_parse(v_in)::text;
        v_t := sp_tle.shuilu_tw_national_id_parse(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_national_id_parse', 'valid_' || v_letters[v_i], (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);

        v_in := v_letters[v_i] || v_g::text || v_body || ((v_cd + 3) % 10)::text;
        v_r := shuilu_rust.shuilu_tw_national_id_parse(v_in)::text;
        v_s := sp_std.shuilu_tw_national_id_parse(v_in)::text;
        v_t := sp_tle.shuilu_tw_national_id_parse(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_national_id_parse', 'badchk_' || v_letters[v_i], (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);

        v_in := v_letters[v_i] || '9' || v_body || v_cd::text;
        v_r := shuilu_rust.shuilu_tw_national_id_parse(v_in)::text;
        v_s := sp_std.shuilu_tw_national_id_parse(v_in)::text;
        v_t := sp_tle.shuilu_tw_national_id_parse(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_national_id_parse', 'badfmt_' || v_letters[v_i], (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    v_arr := ARRAY['', 'NOT-AN-ID', 'A12345678', 'A1234567890', '9123456789', 'A12345678!', 'Y200000001', 'L100000000', 'R100000000', 'S200000000', 'O100000000', 'I200000000'];
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_tw_national_id_parse(v_in)::text;
        v_s := sp_std.shuilu_tw_national_id_parse(v_in)::text;
        v_t := sp_tle.shuilu_tw_national_id_parse(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_national_id_parse', 'edge_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 3. shuilu_tw_arc_valid (96 vectors: 2021 8/9 + legacy A/B/C/D + rejects)
    -- =====================================================================
    FOR v_i IN 1..26 LOOP
        v_c := v_codes[v_i];
        v_body := lpad(((v_i * 314159) % 10000000)::text, 7, '0');
        v_g := CASE WHEN v_i % 2 = 0 THEN 9 ELSE 8 END;
        v_sum := (v_c / 10) + (v_c % 10) * 9 + v_g * 8
               + (substr(v_body,1,1)::int)*7 + (substr(v_body,2,1)::int)*6
               + (substr(v_body,3,1)::int)*5 + (substr(v_body,4,1)::int)*4
               + (substr(v_body,5,1)::int)*3 + (substr(v_body,6,1)::int)*2
               + (substr(v_body,7,1)::int)*1;
        v_cd := (10 - (v_sum % 10)) % 10;
        v_in := v_letters[v_i] || v_g::text || v_body || v_cd::text;
        v_r := shuilu_rust.shuilu_tw_arc_valid(v_in)::text;
        v_s := sp_std.shuilu_tw_arc_valid(v_in)::text;
        v_t := sp_tle.shuilu_tw_arc_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_arc_valid', 'new_' || v_letters[v_i], (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);

        v_g := (v_i - 1) % 4;
        v_sum := (v_c / 10) + (v_c % 10) * 9 + v_g * 8
               + (substr(v_body,1,1)::int)*7 + (substr(v_body,2,1)::int)*6
               + (substr(v_body,3,1)::int)*5 + (substr(v_body,4,1)::int)*4
               + (substr(v_body,5,1)::int)*3 + (substr(v_body,6,1)::int)*2
               + (substr(v_body,7,1)::int)*1;
        v_cd := (10 - (v_sum % 10)) % 10;
        v_in := ' ' || lower(v_letters[v_i]) || (ARRAY['a','b','c','d'])[v_g + 1] || v_body || v_cd::text || ' ';
        v_r := shuilu_rust.shuilu_tw_arc_valid(v_in)::text;
        v_s := sp_std.shuilu_tw_arc_valid(v_in)::text;
        v_t := sp_tle.shuilu_tw_arc_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_arc_valid', 'legacy_' || v_letters[v_i], (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);

        v_in := v_letters[v_i] || '8' || v_body || ((v_cd + 2) % 10)::text;
        v_r := shuilu_rust.shuilu_tw_arc_valid(v_in)::text;
        v_s := sp_std.shuilu_tw_arc_valid(v_in)::text;
        v_t := sp_tle.shuilu_tw_arc_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_arc_valid', 'badchk_' || v_letters[v_i], (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    v_arr := ARRAY[
        '', 'A123456789', 'F200000008', 'AE00000001', 'A700000001', 'A80000000', 'A8000000051',
        'A800000005', 'a900000007', 'AC00000003', 'ab00000001', 'AD00000005', 'AA00000009',
        '1800000005', 'A80000000X', 'A800000004', E'  A800000005\n', 'Ａ800000005'
    ];
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_tw_arc_valid(v_in)::text;
        v_s := sp_std.shuilu_tw_arc_valid(v_in)::text;
        v_t := sp_tle.shuilu_tw_arc_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_arc_valid', 'edge_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 4 & 5. shuilu_tw_ubn_valid & shuilu_tw_ubn_check (100 vectors each)
    -- =====================================================================
    v_arr := ARRAY[
        '04595257', '22099131', '53212539', '04595252', '10458574', '10458579', '10458575', '10458570',
        '04595253', '00000000', '00000070', '00000071', '00000072', '00000073', '00000074', '00000075',
        '00000076', '00000077', '00000078', '00000079', '  22099131  ', E'\t04595252\n',
        '2209-9131', '2209913', '220991310', '', '        ', 'ABCDEFGH', '2209913A', '２２０９９１３１'
    ];
    FOR v_i IN 1..70 LOOP
        v_arr := array_append(v_arr,
            lpad(((v_i * 13791) % 1000000)::text, 6, '0')
            || (CASE WHEN v_i % 2 = 0 THEN '7' ELSE ((v_i % 9))::text END)
            || ((v_i * 3) % 10)::text
        );
    END LOOP;

    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_tw_ubn_valid(v_in)::text;
        v_s := sp_std.shuilu_tw_ubn_valid(v_in)::text;
        v_t := sp_tle.shuilu_tw_ubn_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_ubn_valid', 'ubn_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);

        v_r := shuilu_rust.shuilu_tw_ubn_check(v_in)::text;
        v_s := sp_std.shuilu_tw_ubn_check(v_in)::text;
        v_t := sp_tle.shuilu_tw_ubn_check(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_ubn_check', 'ubn_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 6. shuilu_tw_invoice_valid (80 vectors)
    -- =====================================================================
    v_arr := ARRAY[
        'AB12345678', 'ab-12345678', '  ZZ-00000000  ', E'\tcd99999999\r\n', 'AA-12345678',
        'AB--12345678', 'A12345678', 'ABC12345678', 'AB1234567', 'AB123456789', '12-12345678',
        'AB 12345678', 'AB_12345678', '', '   ', 'ＡＢ12345678', 'AB１２３４５６７８', 'aB-01234567'
    ];
    FOR v_i IN 1..62 LOOP
        v_arr := array_append(v_arr,
            v_letters[(v_i % 26) + 1] || v_letters[((v_i * 7) % 26) + 1]
            || (CASE WHEN v_i % 3 = 0 THEN '-' WHEN v_i % 5 = 0 THEN '_' ELSE '' END)
            || lpad((v_i * 12345)::text, CASE WHEN v_i % 11 = 0 THEN 7 ELSE 8 END, '0')
        );
    END LOOP;
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_tw_invoice_valid(v_in)::text;
        v_s := sp_std.shuilu_tw_invoice_valid(v_in)::text;
        v_t := sp_tle.shuilu_tw_invoice_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_invoice_valid', 'inv_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 7. shuilu_tw_mobile_barcode_valid (80 vectors)
    -- =====================================================================
    v_arr := ARRAY[
        '/AB12.+-', '/0000000', '/ZZZZZZZ', '/.......', '/+++++++', '/-------', '  /A1B2C3D  ',
        '/ab12.+-', '/Ab12345', 'AB123456', '/AB1234', '/AB123456', '/AB12_+-', '/AB12 +-',
        '/AB12*+-', '/AB12/+-', '', '   ', '/ＡＢ12345', E'\t/9Z.+0-A\n'
    ];
    FOR v_i IN 1..60 LOOP
        v_arr := array_append(v_arr,
            (CASE WHEN v_i % 10 = 0 THEN '' ELSE '/' END)
            || (CASE WHEN v_i % 7 = 0 THEN lower(v_letters[(v_i % 26) + 1]) ELSE v_letters[(v_i % 26) + 1] END)
            || (ARRAY['.','+','-','0','9','Z'])[((v_i) % 6) + 1]
            || lpad((v_i * 97)::text, CASE WHEN v_i % 9 = 0 THEN 4 ELSE 5 END, '0')
        );
    END LOOP;
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_tw_mobile_barcode_valid(v_in)::text;
        v_s := sp_std.shuilu_tw_mobile_barcode_valid(v_in)::text;
        v_t := sp_tle.shuilu_tw_mobile_barcode_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_mobile_barcode_valid', 'mb_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 8. shuilu_tw_donate_code_valid (80 vectors)
    -- =====================================================================
    v_arr := ARRAY[
        '168', '919', '000', '1234', '12345', '123456', '1234567', '  919  ', E'\t0000168\n',
        '', '1', '12', '12345678', '12a', '12-34', '12 34', '+123', '１２３'
    ];
    FOR v_i IN 1..62 LOOP
        v_arr := array_append(v_arr, lpad((v_i * 37)::text, (v_i % 9) + 1, '0'));
    END LOOP;
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_tw_donate_code_valid(v_in)::text;
        v_s := sp_std.shuilu_tw_donate_code_valid(v_in)::text;
        v_t := sp_tle.shuilu_tw_donate_code_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_donate_code_valid', 'dc_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 9. shuilu_tw_natural_person_cert_valid (80 vectors)
    -- =====================================================================
    v_arr := ARRAY[
        'AB12345678901234', '  ZZ00000000000000  ', E'\tMO12345678901234\r\n',
        'ab12345678901234', 'Ab12345678901234', 'AB1234567890123', 'AB123456789012345',
        'A123456789012345', 'ABC1234567890123', 'AB-12345678901234', '', 'ＡＢ12345678901234'
    ];
    FOR v_i IN 1..68 LOOP
        v_arr := array_append(v_arr,
            (CASE WHEN v_i % 6 = 0 THEN lower(v_letters[(v_i % 26) + 1]) ELSE v_letters[(v_i % 26) + 1] END)
            || v_letters[((v_i * 5) % 26) + 1]
            || lpad((v_i::bigint * 987654321)::text, CASE WHEN v_i % 8 = 0 THEN 13 ELSE 14 END, '0')
        );
    END LOOP;
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_tw_natural_person_cert_valid(v_in)::text;
        v_s := sp_std.shuilu_tw_natural_person_cert_valid(v_in)::text;
        v_t := sp_tle.shuilu_tw_natural_person_cert_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_natural_person_cert_valid', 'npc_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 10. shuilu_luhn_valid (90 vectors)
    -- =====================================================================
    v_arr := ARRAY[
        '00', '18', '79927398713', '79927398710', '4532 0151 1283 0366', '4532-0151-1283-0366',
        '4532-0151-1283-0367', '  7992-7398-713  ', repeat('0', 32), repeat('0', 33),
        '0', '1', '', '   ', E'4532\t0151', '4532_0151', '453201511283036a', '００'
    ];
    FOR v_i IN 1..72 LOOP
        v_body := lpad((v_i * 7919)::text, (v_i % 28) + 2, '1');
        IF v_i % 3 = 0 THEN
            v_body := substr(v_body, 1, 2) || '-' || substr(v_body, 3);
        ELSIF v_i % 4 = 0 THEN
            v_body := substr(v_body, 1, 2) || ' ' || substr(v_body, 3);
        END IF;
        v_arr := array_append(v_arr, v_body);
    END LOOP;
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_luhn_valid(v_in)::text;
        v_s := sp_std.shuilu_luhn_valid(v_in)::text;
        v_t := sp_tle.shuilu_luhn_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_luhn_valid', 'luhn_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 11. shuilu_gtin_valid (90 vectors: EAN-8, UPC-A 12, EAN-13, GTIN-14)
    -- =====================================================================
    v_arr := ARRAY[
        '96385074', '9638-5074', '96385075',
        '036000291452', '036000-291452', '036000291453',
        '4710088412349', '471-0088-41234-9', '4710088412340', '4006381333931',
        '10012345678902', '100-12345-67890-2', '10012345678903',
        '1234567', '123456789', '1234567890', '12345678901', '123456789012345',
        '', '  4710088412349  ', '471008841234X', '9638_5074', '９６３８５０７４'
    ];
    FOR v_i IN 1..67 LOOP
        v_g := (ARRAY[8, 12, 13, 14])[(v_i % 4) + 1];
        v_body := lpad((v_i * 104729)::text, v_g - 1, '4');
        v_sum := 0;
        FOR v_j IN 1..(v_g - 1) LOOP
            v_sum := v_sum + (substr(v_body, (v_g - v_j), 1)::int) * (CASE WHEN ((v_j - 1) % 2) = 0 THEN 3 ELSE 1 END);
        END LOOP;
        v_cd := (10 - (v_sum % 10)) % 10;
        IF v_i % 3 = 0 THEN
            v_arr := array_append(v_arr, v_body || ((v_cd + 1) % 10)::text);
        ELSIF v_i % 2 = 0 THEN
            v_arr := array_append(v_arr, substr(v_body, 1, 3) || '-' || substr(v_body, 4) || v_cd::text);
        ELSE
            v_arr := array_append(v_arr, v_body || v_cd::text);
        END IF;
    END LOOP;
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_gtin_valid(v_in)::text;
        v_s := sp_std.shuilu_gtin_valid(v_in)::text;
        v_t := sp_tle.shuilu_gtin_valid(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_gtin_valid', 'gtin_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 12. shuilu_tw_phone_normalize (120 vectors: mobile + all 12 NCC + 5 ext markers)
    -- =====================================================================
    v_arr := ARRAY[
        '0912345678', '0912-345-678', '+886 912 345 678', '+886-0912-345-678', '886912345678', '8860912345678',
        '0912.345.678 #88', '0912-345-678 ext 12', '0912-345-678 EXT. 999', '0912345678 轉 7', '0912345678 分機 101',
        '02-2345-6789', '(02) 2345-6789', '+886-2-2345-6789', '+886-02-2345-6789', '886223456789', '0223456789#1234',
        '(02) 2345-6789 ext. 56', '(02) 2345-6789 ExT 78', '(02) 2345-6789 轉 88', '(02) 2345-6789 分機 9001',
        '04-2234-5678', '(04) 22345678 #12', '+886 4 2234 5678', '886422345678',
        '03-512-3456', '(03) 5123456 轉 200', '+886-3-512-3456', '88635123456',
        '05-212-3456', '+886-5-212-3456 ext 3',
        '06-212-3456', '(06) 212-3456 分機 5',
        '07-312-3456', '+886-7-312-3456 #9',
        '08-712-3456', '087123456',
        '037-321234', '(037) 321234', '+886-37-321234', '88637321234', '037-321234 #45',
        '049-222123', '(049) 222123 ext. 10', '+886-49-222123',
        '082-312345', '(082) 312345 轉 8', '+886-82-312345',
        '089-321234', '(089) 321234 分機 33', '+886-89-321234',
        '0836-22345', '(0836) 22345', '+886-836-22345', '88683622345', '0836-22345 #1',
        '', '   ', '12345', '091234567', '09123456789', '02-2345678', '02-234567890',
        '03-51234567', '04-2234567', '037-3212345', '0836-223456', '01-23456789', '00-23456789',
        '8861234567', '+1-415-555-0199', '02-2345-6789#', '02-2345-6789 ext.', '02-2345-6789 abc 12',
        '0912-345-678a', E'02-2345-6789\n#12', '０９１２３４５６７８', '0800-000-123', '1999',
        '+886', '886', '#123', 'ext 123', '分機 123', '轉 123'
    ];
    FOR v_i IN 1..36 LOOP
        v_arr := array_append(v_arr,
            (ARRAY['02','04','03','05','06','07','08','037','049','082','089','0836'])[(v_i % 12) + 1]
            || '-'
            || lpad((v_i * 12345)::text,
                    CASE (ARRAY['02','04','03','05','06','07','08','037','049','082','089','0836'])[(v_i % 12) + 1]
                        WHEN '02' THEN 8 WHEN '04' THEN 8
                        WHEN '0836' THEN 5
                        WHEN '037' THEN 6 WHEN '049' THEN 6 WHEN '082' THEN 6 WHEN '089' THEN 6
                        ELSE 7 END,
                    '2')
            || (ARRAY['', ' #10', ' ext 20', ' EXT. 30', ' 轉 40', ' 分機 50'])[(v_i % 6) + 1]
        );
    END LOOP;
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_tw_phone_normalize(v_in)::text;
        v_s := sp_std.shuilu_tw_phone_normalize(v_in)::text;
        v_t := sp_tle.shuilu_tw_phone_normalize(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_tw_phone_normalize', 'ph_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 13. shuilu_email_check (100 vectors: valid, disposable, all 17 typos, invalid)
    -- =====================================================================
    v_arr := ARRAY[
        'user@example.com', '  User.Name+Tag@Sub.Example.COM.TW  ', 'a!#$%&''*+/=?^_`{|}~-@example.org',
        '123@456.io', 'a@b.co', 'x_y-z@a-b.c-d.museum',
        'a@mailinator.com', 'b@guerrillamail.com', 'c@10minutemail.com', 'd@tempmail.com',
        'e@yopmail.com', 'f@trashmail.com', 'g@sharklasers.com', 'h@dispostable.com',
        'u@gmial.com', 'u@gmal.com', 'u@gmail.con', 'u@gamil.com', 'u@gnail.com',
        'u@yaho.com', 'u@yahoo.con', 'u@yaho.com.tw', 'u@yahoo.com.t',
        'u@hotmial.com', 'u@hotmal.com', 'u@hotmail.con',
        'u@outlok.com', 'u@outllok.com', 'u@outlook.con',
        'u@iclod.com', 'u@icoud.com',
        '', '   ', 'plainaddress', '@example.com', 'user@', 'user@@example.com', 'a@b@c.com',
        '.user@example.com', 'user.@example.com', 'us..er@example.com',
        'user@localhost', 'user@.example.com', 'user@example.com.', 'user@ex..ample.com',
        'user@-example.com', 'user@example-.com', 'user@example.c', 'user@example.123',
        'user@exa_mple.com', 'user name@example.com', 'user@exam ple.com',
        repeat('a', 64) || '@example.com', repeat('a', 65) || '@example.com',
        'u@' || repeat('a', 63) || '.com', 'u@' || repeat('a', 64) || '.com',
        'u@' || repeat('a', 60) || '.' || repeat('b', 60) || '.' || repeat('c', 60) || '.' || repeat('d', 60) || '.com',
        'u@' || repeat('a', 60) || '.' || repeat('b', 60) || '.' || repeat('c', 60) || '.' || repeat('d', 60) || '.' || repeat('e', 15) || '.com',
        '使用者@example.com', 'user@台灣.tw', E'user@example.com\n'
    ];
    FOR v_i IN 1..40 LOOP
        v_arr := array_append(v_arr,
            'User' || v_i::text || (CASE WHEN v_i % 4 = 0 THEN '.test' ELSE '' END)
            || '@' || (ARRAY['gmail.com','yahoo.com.tw','company.tw','gmial.com','mailinator.com','bad_dom.com','sub.domain.edu.tw','x.1'])[(v_i % 8) + 1]
        );
    END LOOP;
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_email_check(v_in)::text;
        v_s := sp_std.shuilu_email_check(v_in)::text;
        v_t := sp_tle.shuilu_email_check(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_email_check', 'em_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 14. shuilu_text_hygiene (90 vectors)
    -- =====================================================================
    v_arr := ARRAY[
        '', 'Clean text', '台灣水鹿 123', E'a\tb\nc', '  leading', 'trailing  ', '  both  ',
        'a   b    c', E'line1\r\nline2', E'line1\rline2', E'\r\nlead\r\n', E'a\r\r\nb',
        E'\u200Bhello', E'he\u200Cllo', E'he\u200Dllo', E'\uFEFFbom', E'soft\u00ADhyphen', E'word\u2060joiner',
        E'\x01\x02\x03\x07\x08abc', E'a\x0Bb\x0Cc', E'a\x0E\x1F\x7Fb',
        '　全形空白　', 'ＴＳＭＣ　２３３０', '！＂＃＄％＆＇（）＊＋，－．／０９：；＜＝＞？＠ＡＺ［＼］＾＿｀ａｚ｛｜｝～',
        E'  \uFEFF\u200BＴＳＭＣ\x07   ２３３０\r\n  ', E'\u200B   \u200C', E'\x01\x02',
        '　　', 'a　　b', E'\t  hello  \t', E'\n\nhello\n\n', E'a\n  \nb'
    ];
    FOR v_i IN 1..58 LOOP
        v_arr := array_append(v_arr,
            (CASE WHEN v_i % 2 = 0 THEN '  ' ELSE '' END)
            || (CASE WHEN v_i % 3 = 0 THEN E'\u200B' ELSE '' END)
            || (CASE WHEN v_i % 5 = 0 THEN E'\x07' ELSE '' END)
            || (CASE WHEN v_i % 7 = 0 THEN 'ＡＢＣ' ELSE 'abc' END)
            || repeat(' ', (v_i % 4) + 1)
            || (CASE WHEN v_i % 4 = 0 THEN E'\r\n' ELSE '' END)
            || '水鹿' || v_i::text
            || (CASE WHEN v_i % 3 = 1 THEN '　' ELSE '' END)
        );
    END LOOP;
    FOREACH v_in IN ARRAY v_arr LOOP
        v_r := shuilu_rust.shuilu_text_hygiene(v_in)::text;
        v_s := sp_std.shuilu_text_hygiene(v_in)::text;
        v_t := sp_tle.shuilu_text_hygiene(v_in)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_text_hygiene', 'hyg_' || md5(v_in), (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 15. shuilu_jsonb_gate (90 vectors: all rules, all 11 validators, decimals, C-order)
    -- =====================================================================
    FOR v_i IN 1..90 LOOP
        IF v_i = 1 THEN
            v_doc := '{}'::jsonb; v_rules := '{}'::jsonb;
        ELSIF v_i = 2 THEN
            v_doc := '{"a": null, "b": ""}'::jsonb;
            v_rules := '{"a": {"required": true}, "b": {"required": true}, "c": {"required": true}}'::jsonb;
        ELSIF v_i = 3 THEN
            v_doc := '{"a": null}'::jsonb;
            v_rules := '{"a": {"type": "string", "validator": "email"}, "b": {"type": "integer", "min": 1}}'::jsonb;
        ELSIF v_i = 4 THEN
            v_doc := '{"a": ""}'::jsonb;
            v_rules := '{"a": {"required": false, "type": "string", "min_length": 1}}'::jsonb;
        ELSIF v_i = 5 THEN
            v_doc := '{"s": "台灣水鹿", "i1": 10, "i2": 10.0, "i3": 10.5, "b": true, "ar": [1,2], "ob": {"k":1}}'::jsonb;
            v_rules := '{"s":{"type":"string","min_length":4,"max_length":4},"i1":{"type":"integer"},"i2":{"type":"integer"},"i3":{"type":"integer"},"b":{"type":"boolean"},"ar":{"type":"array"},"ob":{"type":"object"}}'::jsonb;
        ELSIF v_i = 6 THEN
            v_doc := '{"n1": 99.995, "n2": 99.98, "n3": 100.01}'::jsonb;
            v_rules := '{"n1":{"type":"number","min":99.99,"max":100},"n2":{"type":"number","min":99.99},"n3":{"type":"number","max":100.00}}'::jsonb;
        ELSIF v_i = 7 THEN
            v_doc := '{"x": 1.0, "y": {"b":2,"a":1}, "z": [1.0, 2]}'::jsonb;
            v_rules := '{"x":{"in":[1,2,3]},"y":{"in":[{"a":1,"b":2}]},"z":{"in":[[1,2]]}}'::jsonb;
        ELSIF v_i = 8 THEN
            v_doc := '{"x": 4, "y": "no"}'::jsonb;
            v_rules := '{"x":{"in":[1,2,3]},"y":{"in":["yes"]}}'::jsonb;
        ELSIF v_i = 9 THEN
            v_doc := '{"id": 12345, "em": true}'::jsonb;
            v_rules := '{"id":{"validator":"tw_ubn"},"em":{"validator":"email"}}'::jsonb;
        ELSIF v_i = 10 THEN
            v_doc := '{"z": "", "A": "", "a": "", "Z": ""}'::jsonb;
            v_rules := '{"z":{"required":true},"A":{"required":true},"a":{"required":true},"Z":{"required":true}}'::jsonb;
        ELSIF v_i <= 32 THEN
            v_j := ((v_i - 11) % 11) + 1;
            v_in := (ARRAY[
                'tw_national_id','tw_arc','tw_ubn','tw_invoice','tw_mobile_barcode',
                'tw_donate_code','tw_natural_person_cert','luhn','gtin','tw_phone','email'
            ])[v_j];
            IF v_i <= 21 THEN
                v_body := (ARRAY[
                    'A123456789','A800000005','04595252','AB-12345678','/AB12.+-',
                    '919','AB12345678901234','79927398713','4710088412349','(02) 2345-6789 轉 8','user@example.com'
                ])[v_j];
            ELSE
                v_body := 'BAD-VALUE-' || v_i::text;
            END IF;
            v_doc := jsonb_build_object('val', v_body);
            v_rules := jsonb_build_object('val', jsonb_build_object('required', true, 'type', 'string', 'validator', v_in));
        ELSE
            v_doc := jsonb_build_object(
                'id', CASE WHEN v_i % 2 = 0 THEN 'A123456789' ELSE 'A123456788' END,
                'ubn', CASE WHEN v_i % 3 = 0 THEN '10458579' ELSE '04595253' END,
                'age', (v_i - 40),
                'name', repeat('鹿', (v_i % 6) + 1),
                'tier', (ARRAY['gold','silver','bronze','unknown'])[(v_i % 4) + 1],
                'phone', CASE WHEN v_i % 5 = 0 THEN '0836-22345' ELSE 'bad' END
            );
            v_rules := '{
                "id":    {"required": true, "type": "string", "validator": "tw_national_id"},
                "ubn":   {"required": true, "type": "string", "validator": "tw_ubn"},
                "age":   {"required": true, "type": "integer", "min": 0, "max": 30},
                "name":  {"required": true, "type": "string", "min_length": 2, "max_length": 4},
                "tier":  {"required": true, "in": ["gold", "silver", "bronze"]},
                "phone": {"required": false, "type": "string", "validator": "tw_phone"}
            }'::jsonb;
        END IF;

        v_r := shuilu_rust.shuilu_jsonb_gate(v_doc, v_rules)::text;
        v_s := sp_std.shuilu_jsonb_gate(v_doc, v_rules)::text;
        v_t := sp_tle.shuilu_jsonb_gate(v_doc, v_rules)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_jsonb_gate', 'gate_' || v_i, (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;

    -- =====================================================================
    -- 16. shuilu_record_dq_score (80 vectors: objects, weighted arrays, rounding ties)
    -- =====================================================================
    FOR v_i IN 1..80 LOOP
        IF v_i = 1 THEN
            v_chk := '{}'::jsonb;
        ELSIF v_i = 2 THEN
            v_chk := '[]'::jsonb;
        ELSIF v_i <= 30 THEN
            v_chk := '{}'::jsonb;
            FOR v_j IN 1..((v_i % 7) + 1) LOOP
                v_chk := v_chk || jsonb_build_object('c' || v_j, ((v_i + v_j) % 3 <> 0));
            END LOOP;
        ELSIF v_i <= 55 THEN
            v_chk := jsonb_build_array(
                jsonb_build_object('passed', (v_i % 2 = 0), 'weight', (v_i % 5) + 0.5),
                jsonb_build_object('passed', (v_i % 3 = 0), 'weight', (v_i % 4) + 1.25),
                jsonb_build_object('passed', true)
            );
        ELSE
            v_chk := jsonb_build_array(
                jsonb_build_object('passed', true, 'weight', (v_i - 55)),
                jsonb_build_object('passed', false, 'weight', 800 - (v_i - 55))
            );
        END IF;

        v_r := shuilu_rust.shuilu_record_dq_score(v_chk)::text;
        v_s := sp_std.shuilu_record_dq_score(v_chk)::text;
        v_t := sp_tle.shuilu_record_dq_score(v_chk)::text;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('oracle', 'shuilu_record_dq_score', 'dq_' || v_i, (v_r = v_s AND v_r = v_t), v_r, v_s, v_t);
    END LOOP;
END $$;

\echo === 3. SQLSTATE 22023 Error Parity ===
DO $$
DECLARE
    v_cases jsonb[] := ARRAY[
        jsonb_build_array('gate', '[]'::jsonb, '{}'::jsonb),
        jsonb_build_array('gate', '{}'::jsonb, '[]'::jsonb),
        jsonb_build_array('gate', '{}'::jsonb, '{"a": 123}'::jsonb),
        jsonb_build_array('gate', '{}'::jsonb, '{"a": {"required": "yes"}}'::jsonb),
        jsonb_build_array('gate', '{}'::jsonb, '{"a": {"type": 123}}'::jsonb),
        jsonb_build_array('gate', '{}'::jsonb, '{"a": {"type": "date"}}'::jsonb),
        jsonb_build_array('gate', '{}'::jsonb, '{"a": {"in": "not_array"}}'::jsonb),
        jsonb_build_array('gate', '{}'::jsonb, '{"a": {"validator": 123}}'::jsonb),
        jsonb_build_array('gate', '{}'::jsonb, '{"a": {"validator": "bogus"}}'::jsonb),
        jsonb_build_array('gate', '{"a":"x"}'::jsonb, '{"a": {"min_length": -1}}'::jsonb),
        jsonb_build_array('gate', '{"a":"x"}'::jsonb, '{"a": {"min_length": 1.5}}'::jsonb),
        jsonb_build_array('gate', '{"a":"x"}'::jsonb, '{"a": {"max_length": "5"}}'::jsonb),
        jsonb_build_array('gate', '{"a": 1}'::jsonb, '{"a": {"min": "0"}}'::jsonb),
        jsonb_build_array('gate', '{"a": 1}'::jsonb, '{"a": {"max": true}}'::jsonb),
        jsonb_build_array('dq', '"bad"'::jsonb, 'null'::jsonb),
        jsonb_build_array('dq', '123'::jsonb, 'null'::jsonb),
        jsonb_build_array('dq', 'true'::jsonb, 'null'::jsonb),
        jsonb_build_array('dq', '{"a": 1}'::jsonb, 'null'::jsonb),
        jsonb_build_array('dq', '[123]'::jsonb, 'null'::jsonb),
        jsonb_build_array('dq', '[{}]'::jsonb, 'null'::jsonb),
        jsonb_build_array('dq', '[{"passed": "yes"}]'::jsonb, 'null'::jsonb),
        jsonb_build_array('dq', '[{"passed": true, "weight": "1"}]'::jsonb, 'null'::jsonb),
        jsonb_build_array('dq', '[{"passed": true, "weight": null}]'::jsonb, 'null'::jsonb),
        jsonb_build_array('dq', '[{"passed": true, "weight": 0}]'::jsonb, 'null'::jsonb),
        jsonb_build_array('dq', '[{"passed": true, "weight": -2.5}]'::jsonb, 'null'::jsonb)
    ];
    v_c jsonb;
    v_idx int := 0;
    v_r text;
    v_s text;
    v_t text;
BEGIN
    FOREACH v_c IN ARRAY v_cases LOOP
        v_idx := v_idx + 1;
        IF v_c->>0 = 'gate' THEN
            BEGIN PERFORM shuilu_rust.shuilu_jsonb_gate(v_c->1, v_c->2); v_r := 'NO_ERROR'; EXCEPTION WHEN OTHERS THEN v_r := SQLSTATE; END;
            BEGIN PERFORM sp_std.shuilu_jsonb_gate(v_c->1, v_c->2);      v_s := 'NO_ERROR'; EXCEPTION WHEN OTHERS THEN v_s := SQLSTATE; END;
            BEGIN PERFORM sp_tle.shuilu_jsonb_gate(v_c->1, v_c->2);      v_t := 'NO_ERROR'; EXCEPTION WHEN OTHERS THEN v_t := SQLSTATE; END;
        ELSE
            BEGIN PERFORM shuilu_rust.shuilu_record_dq_score(v_c->1); v_r := 'NO_ERROR'; EXCEPTION WHEN OTHERS THEN v_r := SQLSTATE; END;
            BEGIN PERFORM sp_std.shuilu_record_dq_score(v_c->1);      v_s := 'NO_ERROR'; EXCEPTION WHEN OTHERS THEN v_s := SQLSTATE; END;
            BEGIN PERFORM sp_tle.shuilu_record_dq_score(v_c->1);      v_t := 'NO_ERROR'; EXCEPTION WHEN OTHERS THEN v_t := SQLSTATE; END;
        END IF;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES (
            'error_22023',
            CASE WHEN v_c->>0 = 'gate' THEN 'shuilu_jsonb_gate' ELSE 'shuilu_record_dq_score' END,
            'err_' || v_idx,
            (v_r = '22023' AND v_s = '22023' AND v_t = '22023'),
            v_r, v_s, v_t
        );
    END LOOP;
END $$;

\echo === 4. STRICT NULL Parity (All 16 Functions / 17 Calls) ===
DO $$
DECLARE
    v_r text; v_s text; v_t text;
    v_fn text;
    v_text_fns text[] := ARRAY[
        'shuilu_tw_national_id_valid', 'shuilu_tw_national_id_parse', 'shuilu_tw_arc_valid',
        'shuilu_tw_ubn_valid', 'shuilu_tw_ubn_check', 'shuilu_tw_invoice_valid',
        'shuilu_tw_mobile_barcode_valid', 'shuilu_tw_donate_code_valid',
        'shuilu_tw_natural_person_cert_valid', 'shuilu_luhn_valid', 'shuilu_gtin_valid',
        'shuilu_tw_phone_normalize', 'shuilu_email_check', 'shuilu_text_hygiene'
    ];
BEGIN
    FOREACH v_fn IN ARRAY v_text_fns LOOP
        EXECUTE format('SELECT coalesce(shuilu_rust.%I(NULL::text)::text, ''<NULL>'')', v_fn) INTO v_r;
        EXECUTE format('SELECT coalesce(sp_std.%I(NULL::text)::text, ''<NULL>'')', v_fn) INTO v_s;
        EXECUTE format('SELECT coalesce(sp_tle.%I(NULL::text)::text, ''<NULL>'')', v_fn) INTO v_t;
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES ('strict_null', 'all_16_functions', v_fn, (v_r = '<NULL>' AND v_s = '<NULL>' AND v_t = '<NULL>'), v_r, v_s, v_t);
    END LOOP;

    v_r := coalesce(shuilu_rust.shuilu_jsonb_gate(NULL::jsonb, '{}'::jsonb)::text, '<NULL>');
    v_s := coalesce(sp_std.shuilu_jsonb_gate(NULL::jsonb, '{}'::jsonb)::text, '<NULL>');
    v_t := coalesce(sp_tle.shuilu_jsonb_gate(NULL::jsonb, '{}'::jsonb)::text, '<NULL>');
    INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
    VALUES ('strict_null', 'all_16_functions', 'shuilu_jsonb_gate_null_doc', (v_r = '<NULL>' AND v_s = '<NULL>' AND v_t = '<NULL>'), v_r, v_s, v_t);

    v_r := coalesce(shuilu_rust.shuilu_jsonb_gate('{}'::jsonb, NULL::jsonb)::text, '<NULL>');
    v_s := coalesce(sp_std.shuilu_jsonb_gate('{}'::jsonb, NULL::jsonb)::text, '<NULL>');
    v_t := coalesce(sp_tle.shuilu_jsonb_gate('{}'::jsonb, NULL::jsonb)::text, '<NULL>');
    INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
    VALUES ('strict_null', 'all_16_functions', 'shuilu_jsonb_gate_null_rules', (v_r = '<NULL>' AND v_s = '<NULL>' AND v_t = '<NULL>'), v_r, v_s, v_t);

    v_r := coalesce(shuilu_rust.shuilu_record_dq_score(NULL::jsonb)::text, '<NULL>');
    v_s := coalesce(sp_std.shuilu_record_dq_score(NULL::jsonb)::text, '<NULL>');
    v_t := coalesce(sp_tle.shuilu_record_dq_score(NULL::jsonb)::text, '<NULL>');
    INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
    VALUES ('strict_null', 'all_16_functions', 'shuilu_record_dq_score', (v_r = '<NULL>' AND v_s = '<NULL>' AND v_t = '<NULL>'), v_r, v_s, v_t);
END $$;

\echo === 5. CHECK + GENERATED ALWAYS AS STORED + Expression Index Parity ===
CREATE TEMP TABLE t_oracle_ddl (
    id serial PRIMARY KEY,
    nid text NOT NULL
        CHECK (shuilu_rust.shuilu_tw_national_id_valid(nid))
        CHECK (sp_std.shuilu_tw_national_id_valid(nid))
        CHECK (sp_tle.shuilu_tw_national_id_valid(nid)),
    ubn text NOT NULL
        CHECK (shuilu_rust.shuilu_tw_ubn_valid(ubn))
        CHECK (sp_std.shuilu_tw_ubn_valid(ubn))
        CHECK (sp_tle.shuilu_tw_ubn_valid(ubn)),
    phone_raw text NOT NULL,
    note_raw text NOT NULL,
    e164_r text GENERATED ALWAYS AS (shuilu_rust.shuilu_tw_phone_normalize(phone_raw)->>'e164') STORED,
    e164_s text GENERATED ALWAYS AS (sp_std.shuilu_tw_phone_normalize(phone_raw)->>'e164') STORED,
    e164_t text GENERATED ALWAYS AS (sp_tle.shuilu_tw_phone_normalize(phone_raw)->>'e164') STORED,
    clean_r text GENERATED ALWAYS AS (shuilu_rust.shuilu_text_hygiene(note_raw)->>'cleaned') STORED,
    clean_s text GENERATED ALWAYS AS (sp_std.shuilu_text_hygiene(note_raw)->>'cleaned') STORED,
    clean_t text GENERATED ALWAYS AS (sp_tle.shuilu_text_hygiene(note_raw)->>'cleaned') STORED
);

CREATE INDEX idx_t_ddl_r ON t_oracle_ddl ((shuilu_rust.shuilu_tw_ubn_check(ubn)->>'valid_legacy_mod10'));
CREATE INDEX idx_t_ddl_s ON t_oracle_ddl ((sp_std.shuilu_tw_ubn_check(ubn)->>'valid_legacy_mod10'));
CREATE INDEX idx_t_ddl_t ON t_oracle_ddl ((sp_tle.shuilu_tw_ubn_check(ubn)->>'valid_legacy_mod10'));

INSERT INTO t_oracle_ddl (nid, ubn, phone_raw, note_raw) VALUES
    ('a123456789', '22099131', '+886 912-345-678', E'  \u200BＴＳＭＣ  '),
    ('F200000008', '04595252', '(02) 2345-6789 轉 88', 'Clean Note'),
    ('Y100000000', '10458579', '(0836) 22345 #1', E'Line1\r\nLine2');

DO $$
DECLARE
    v_rec record;
    v_cnt_r int; v_cnt_s int; v_cnt_t int;
    v_chk_rejected boolean := false;
BEGIN
    FOR v_rec IN SELECT * FROM t_oracle_ddl ORDER BY id LOOP
        INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
        VALUES (
            'pg_features', 'check_generated_and_expr_idx', 'generated_stored_row_' || v_rec.id,
            (v_rec.e164_r = v_rec.e164_s AND v_rec.e164_r = v_rec.e164_t
             AND v_rec.clean_r = v_rec.clean_s AND v_rec.clean_r = v_rec.clean_t),
            v_rec.e164_r || '|' || v_rec.clean_r,
            v_rec.e164_s || '|' || v_rec.clean_s,
            v_rec.e164_t || '|' || v_rec.clean_t
        );
    END LOOP;

    SELECT count(*) INTO v_cnt_r FROM t_oracle_ddl WHERE (shuilu_rust.shuilu_tw_ubn_check(ubn)->>'valid_legacy_mod10') = 'false';
    SELECT count(*) INTO v_cnt_s FROM t_oracle_ddl WHERE (sp_std.shuilu_tw_ubn_check(ubn)->>'valid_legacy_mod10') = 'false';
    SELECT count(*) INTO v_cnt_t FROM t_oracle_ddl WHERE (sp_tle.shuilu_tw_ubn_check(ubn)->>'valid_legacy_mod10') = 'false';
    INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
    VALUES ('pg_features', 'check_generated_and_expr_idx', 'expr_index_query_parity',
            (v_cnt_r = 2 AND v_cnt_s = 2 AND v_cnt_t = 2),
            v_cnt_r::text, v_cnt_s::text, v_cnt_t::text);

    BEGIN
        INSERT INTO t_oracle_ddl (nid, ubn, phone_raw, note_raw) VALUES ('A123456789', '04595253', '0912345678', 'bad');
    EXCEPTION WHEN check_violation THEN
        v_chk_rejected := true;
    END;
    INSERT INTO oracle_results(category, fn_name, case_desc, matched, rust_val, std_val, tle_val)
    VALUES ('pg_features', 'check_generated_and_expr_idx', 'check_constraint_reject',
            v_chk_rejected, v_chk_rejected::text, v_chk_rejected::text, v_chk_rejected::text);
END $$;

\echo === 6. 3-Way Oracle Summary ===
SELECT
    category,
    fn_name,
    count(*) AS vectors,
    count(*) FILTER (WHERE matched) AS exact_matches,
    count(*) FILTER (WHERE NOT matched) AS mismatches
FROM oracle_results
GROUP BY category, fn_name
ORDER BY category, fn_name;

SELECT
    count(*) AS total_vectors,
    count(*) FILTER (WHERE matched) AS exact_matches,
    count(*) FILTER (WHERE NOT matched) AS total_mismatches,
    count(*) * 3 AS total_3way_evals
FROM oracle_results;

\echo === Failures (should be 0 rows) ===
SELECT id, category, fn_name, case_desc, rust_val, std_val, tle_val
FROM oracle_results
WHERE NOT matched
ORDER BY id
LIMIT 30;

ROLLBACK;
