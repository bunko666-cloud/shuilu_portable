<p align="center">
  <img src="assets/shuilu-logo.png" alt="shuilu_portable 台灣水鹿可攜版 logo" width="160" />
</p>

<h1 align="center">台灣水鹿可攜版 shuilu_portable 0.1.0</h1>

<p align="center">
  <strong>純 SQL / PL/pgSQL + pg_tle 可攜版台灣官方證號、2023 新制統編、發票載具、條碼、電話正規化與宣告式資料品質閘門函式庫（PostgreSQL 14–19）</strong>
</p>

<p align="center">
  <img src="assets/shuilu-hero.png" alt="shuilu_portable 台灣水鹿可攜版 hero" width="100%" />
</p>

**`shuilu_portable 0.1.0`** 是台灣野生動物 PostgreSQL 擴充家族第 12 號成員 **台灣水鹿（[bunko666-cloud/shuilu](https://github.com/bunko666-cloud/shuilu)）** 的純 SQL / PL/pgSQL 可攜版本。無需編譯 C/Rust 共享函式庫、零外部擴充依賴（0 個非 `pg_catalog` 依賴）、免 superuser（plain SQL / `pg_tle` 模式），可直接部署於 **Amazon RDS、Aurora、Google Cloud SQL、AlloyDB、Azure Database for PostgreSQL、Supabase、Neon** 等託管雲端與自建 PostgreSQL 14–19 環境。

---

## PG 19.0 + `pg_tle 1.5.3` 真三路 Test Oracle 驗證結果

在同一顆 PostgreSQL 19.0 實例（載入 `shared_preload_libraries = pg_tle`）上，將 1,536 組涵蓋 16 支函式與邊界情境的測試向量同時送入三套獨立實作比對：

- **Way 1**：原生 Rust / `pgrx 0.19.5` 擴充（`shuilu 0.1.0`）
- **Way 2**：純 PL/pgSQL standalone 安裝（`sql/shuilu_portable--0.1.0.sql`）
- **Way 3**：`pg_tle 1.5.3` 託管擴充安裝（`sql/shuilu_portable_pgtle.sql`）

| 檢核項目 | 向量數 | 三路求值總次數 | 結果 |
|---|---:|---:|---|
| 16 支函式正常值與邊界（`::text` 位元比對） | 1,486 | 4,458 | **100% 位元一致（0 差異）** |
| `SQLSTATE '22023'` 錯誤碼一致性 | 25 | 75 | **25 / 25 一致** |
| `STRICT` NULL 傳播一致性（16 函式／17 呼叫） | 17 | 51 | **17 / 17 一致** |
| `CHECK` + `GENERATED ALWAYS AS (...) STORED` + Expression Index | 5 | 15 | **5 / 5 一致** |
| `pg_proc` 目錄屬性（`IMMUTABLE` / `PARALLEL SAFE` / `STRICT`） | 3 | 9 | **16/16 × 3 schema 一致** |
| **合計** | **1,536** | **4,608** | **1,536 / 1,536 通過，0 失敗** |

完整驗證腳本見 [`tests/oracle_3way.sql`](tests/oracle_3way.sql)，PG 19.0 實測紀錄見 [`results/pg19_oracle_3way.log`](results/pg19_oracle_3way.log)。

---

## 三種安裝方式（PostgreSQL 14–19 全矩陣 CI 18 種組合）

### 1. Plain SQL（免 superuser，適用任何託管 PostgreSQL）

```bash
psql -d your_db -v ON_ERROR_STOP=1 -f sql/shuilu_portable--0.1.0.sql
```

### 2. `pg_tle` 託管擴充（Amazon RDS / Aurora / 自建 `pg_tle`）

```bash
psql -d your_db -v ON_ERROR_STOP=1 -c "CREATE EXTENSION IF NOT EXISTS pg_tle;"
psql -d your_db -v ON_ERROR_STOP=1 -f sql/shuilu_portable_pgtle.sql
psql -d your_db -v ON_ERROR_STOP=1 -c "CREATE EXTENSION shuilu_portable;"
```

### 3. 檔案系統 `CREATE EXTENSION`（自建 PostgreSQL 14–19）

```bash
EXTDIR=$(pg_config --sharedir)/extension
sudo cp shuilu_portable.control sql/shuilu_portable--0.1.0.sql "$EXTDIR/"
psql -d your_db -v ON_ERROR_STOP=1 -c "CREATE EXTENSION shuilu_portable;"
```

---

## 16 支公開函式（與原生 Rust `shuilu 0.1.0` 100% API 相容）

- **A. 台灣官方證號與統一編號（5 支）**：`shuilu_tw_national_id_valid`、`shuilu_tw_national_id_parse`、`shuilu_tw_arc_valid`、`shuilu_tw_ubn_valid`、`shuilu_tw_ubn_check`
- **B. 發票、雲端載具與國際條碼（6 支）**：`shuilu_tw_invoice_valid`、`shuilu_tw_mobile_barcode_valid`、`shuilu_tw_donate_code_valid`、`shuilu_tw_natural_person_cert_valid`、`shuilu_luhn_valid`、`shuilu_gtin_valid`
- **C. 電話、Email、文字潔淨度與宣告式品質閘門（5 支）**：`shuilu_tw_phone_normalize`、`shuilu_email_check`、`shuilu_text_hygiene`、`shuilu_jsonb_gate`、`shuilu_record_dq_score`

---

## 本機驗證（單一 PG 版本三種安裝模式）

```bash
PG=19 bash tests/ci_check.sh ci-results
```

---

## 授權條款

Apache License 2.0 — Copyright (c) 2026 kanazawa bunko & Grok Bot (RustBoy).
