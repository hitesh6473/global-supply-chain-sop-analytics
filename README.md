# Global Supply Chain Analytics: S&OP Forecast Performance & S&OE Inventory Risk

An end-to-end supply chain analytics solution built with **MySQL** and **Power BI**, designed for global medical device / healthcare supply chains (Surgical, Vision Care, and Ocular Health) across **APAC, EMEA, and North America**.

The project connects raw transactional ERP tables through automated SQL data-quality views into a Star Schema Power BI dashboard tracking **S&OP demand planning accuracy**, **S&OE service-level execution (OTIF)**, **warehouse stockout/shelf-life risk**, and **automated ingestion governance**.

---

## Business Problem & Executive Findings

Using 6 months of multi-region order, forecast, and warehouse inventory data, the dashboard isolates three actionable supply chain bottlenecks:

1. **Delivery Timeliness—Not Fill Rate—Is Driving Low OTIF (42.9%):** Across all three regions, **In-Full % holds steady at 85.7%**, while **On-Time % sits at 50.0%–50.3%**. Improving carrier lead times and scheduling adherence will lift OTIF far faster than adding buffer inventory.
2. **EMEA Over-Forecasting & Volatile Demand Accuracy:** Global **Forecast Accuracy is 70.0%** (**30.0% WAPE**, **+2.5% Bias**), with a sharp accuracy trough in **September 2026 (60.9%)** recovering to **76.5% in October**. EMEA drives the highest forecast error (**34.0% WAPE**, **+5.6% Bias**), led by **Surgical (+11.9% Bias)**.
3. **Concentrated Critical Stockouts & Shelf-Life Exposure ($234K Total Inventory):**
   * **8 SKUs in Stockout Risk (`DOH < Safety Stock Target`)**, led by **Cataract Surgical Pack** across all three hubs—most critically **WH-APAC at 3.8 Days on Hand** vs. a 30-day safety target.
   * **2 SKUs in Expiry Risk (`<= 60 days to expiry`)**: **Lubricating Eye Drops 15ml (WH-EMEA, 40 days)** and **Toric Monthly Lens 6pk (WH-NA, 50 days)**.
4. **Automated Data Hygiene:** SQL ingestion checks automatically detect and quarantine **3 defective records** (duplicate Order IDs, negative/zero order quantities, and shipped orders missing delivery dates) before executive KPIs are computed.

---

## Dashboard Walkthrough

### 1. S&OP Overview — Demand Forecast Accuracy & Regional Matrix
Tracks global **Forecast Accuracy %, WAPE %, Forecast Bias %, and OTIF %**, monthly forecast vs. actual demand trends, and a regional/category drill-down matrix with conditional OTIF formatting.

![S&OP Overview](images/page1_sop_overview.png)

### 2. S&OE Execution — Service Levels & Warehouse Risk Monitor
Breaks regional OTIF down into **On-Time % vs. In-Full %** and surfaces a prioritized daily warehouse firefighting table sorted by lowest **Days on Hand (DOH)** with automated `Stockout Risk` and `Expiry Risk (<60d)` status flags.

![S&OE & Inventory Risk](images/page2_soe_inventory_risk.png)

### 3. Data Governance — Automated Quality Checks & KPI Dictionary
Surfaces live MySQL ingestion audit results, quarantined record counts, and standardized business definitions for every KPI so planners and stakeholders work from a single source of truth.

![Data Governance](images/page3_data_governance.png)

---

## Technical Architecture

```text
MySQL Raw Tables ──► Analytical SQL Views (QA + Dedup + Logic) ──► Power BI Star Schema ──► 3-Page Executive Report
