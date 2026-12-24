-- 1. Create and select our project database
CREATE DATABASE IF NOT EXISTS global_supply_chain_sop;
USE global_supply_chain_sop;

SET SESSION cte_max_recursion_depth = 2000;

-- 2. Table 1: Product Master List (6 Eye-Care SKUs)
DROP TABLE IF EXISTS dim_sku;
CREATE TABLE dim_sku (
    sku_id VARCHAR(15) PRIMARY KEY,
    sku_name VARCHAR(100),
    category VARCHAR(50),
    unit_cost DECIMAL(10,2),
    safety_stock_days INT
);

INSERT INTO dim_sku VALUES
('SKU-101', 'Daily Hydro Contact Lens 30pk', 'Vision Care', 18.50, 20),
('SKU-102', 'Toric Monthly Lens 6pk', 'Vision Care', 24.00, 25),
('SKU-201', 'Cataract Surgical Pack', 'Surgical', 145.00, 30),
('SKU-202', 'Intraocular Lens Implant', 'Surgical', 210.00, 35),
('SKU-301', 'Lubricating Eye Drops 15ml', 'Ocular Health', 6.75, 15),
('SKU-302', 'Multi-Purpose Lens Solution 300ml', 'Ocular Health', 8.20, 15);

-- 3. Table 2: Monthly S&OP Demand Forecasts (Jun–Nov 2026)
DROP TABLE IF EXISTS raw_forecasts;
CREATE TABLE raw_forecasts (
    plan_month DATE,
    region VARCHAR(10),
    sku_id VARCHAR(15),
    forecast_qty INT
);

INSERT INTO raw_forecasts (plan_month, region, sku_id, forecast_qty)
WITH RECURSIVE months AS (
    SELECT DATE('2026-06-01') AS plan_month
    UNION ALL
    SELECT DATE_ADD(plan_month, INTERVAL 1 MONTH)
    FROM months
    WHERE plan_month < DATE('2026-11-01')
),
regions AS (
    SELECT 'APAC' AS region
    UNION ALL SELECT 'EMEA'
    UNION ALL SELECT 'NA'
)
SELECT
    m.plan_month,
    r.region,
    s.sku_id,
    220 + (CRC32(CONCAT(m.plan_month, r.region, s.sku_id)) % 160) AS forecast_qty
FROM months m
CROSS JOIN regions r
CROSS JOIN dim_sku s;

-- 4. Table 3: Raw Orders & Shipments Log (1,200 orders + 3 intentional bugs)
DROP TABLE IF EXISTS raw_orders_shipments;
CREATE TABLE raw_orders_shipments (
    row_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id VARCHAR(20),
    order_date DATE,
    promised_date DATE,
    actual_delivery_date DATE,
    region VARCHAR(10),
    sku_id VARCHAR(15),
    ordered_qty INT,
    delivered_qty INT,
    order_status VARCHAR(20)
);

INSERT INTO raw_orders_shipments
(order_id, order_date, promised_date, actual_delivery_date, region, sku_id, ordered_qty, delivered_qty, order_status)
WITH RECURSIVE nums AS (
    SELECT 1 AS gs
    UNION ALL
    SELECT gs + 1 FROM nums WHERE gs < 1200
),
base AS (
    SELECT
        gs,
        DATE_ADD(DATE('2026-06-01'), INTERVAL (CRC32(CONCAT('dt', gs)) % 183) DAY) AS ord_dt,
        10 + (gs % 35) AS qty
    FROM nums
)
SELECT
    CONCAT('ORD-', LPAD(gs, 5, '0')) AS order_id,
    ord_dt AS order_date,
    DATE_ADD(ord_dt, INTERVAL 5 DAY) AS promised_date,
    DATE_ADD(ord_dt, INTERVAL (3 + (gs % 6)) DAY) AS actual_delivery_date,
    ELT(1 + (gs % 3), 'APAC', 'EMEA', 'NA') AS region,
    ELT(1 + ((gs DIV 3) % 6), 'SKU-101', 'SKU-102', 'SKU-201', 'SKU-202', 'SKU-301', 'SKU-302') AS sku_id,
    qty AS ordered_qty,
    CASE WHEN gs % 7 = 0 THEN GREATEST(qty - 5, 1) ELSE qty END AS delivered_qty,
    CASE WHEN gs % 25 = 0 THEN 'CANCELLED' ELSE 'SHIPPED' END AS order_status
FROM base;

-- Plant 3 deliberate Data Quality defects for our audit view to catch
INSERT INTO raw_orders_shipments
(order_id, order_date, promised_date, actual_delivery_date, region, sku_id, ordered_qty, delivered_qty, order_status)
VALUES
('ORD-00010', '2026-07-11', '2026-07-16', '2026-07-15', 'EMEA', 'SKU-301', 20, 20, 'SHIPPED'),
('ORD-09998', '2026-11-10', '2026-11-15', NULL, 'APAC', 'SKU-201', 25, 25, 'SHIPPED'),
('ORD-09999', '2026-11-12', '2026-11-17', '2026-11-16', 'NA', 'SKU-101', -15, 15, 'SHIPPED');

-- 5. Table 4: Warehouse Inventory Snapshot (Dec 1, 2026)
DROP TABLE IF EXISTS raw_inventory_snapshot;
CREATE TABLE raw_inventory_snapshot (
    snapshot_date DATE,
    warehouse_id VARCHAR(15),
    region VARCHAR(10),
    sku_id VARCHAR(15),
    on_hand_qty INT,
    expiry_date DATE
);

INSERT INTO raw_inventory_snapshot
WITH regions AS (
    SELECT 'APAC' AS region
    UNION ALL SELECT 'EMEA'
    UNION ALL SELECT 'NA'
)
SELECT
    DATE('2026-12-01') AS snapshot_date,
    CONCAT('WH-', r.region) AS warehouse_id,
    r.region,
    s.sku_id,
    CASE
        WHEN s.sku_id = 'SKU-201' AND r.region = 'APAC' THEN 45
        WHEN s.sku_id = 'SKU-301' AND r.region = 'EMEA' THEN 600
        ELSE 120 + (CRC32(CONCAT(r.region, s.sku_id)) % 300)
    END AS on_hand_qty,
    CASE
        WHEN s.sku_id = 'SKU-301' AND r.region = 'EMEA' THEN DATE('2027-01-10')
        WHEN s.sku_id = 'SKU-102' AND r.region = 'NA'   THEN DATE('2027-01-20')
        ELSE DATE('2027-09-15')
    END AS expiry_date
FROM regions r
CROSS JOIN dim_sku s;



