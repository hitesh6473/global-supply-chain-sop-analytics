USE global_supply_chain_sop;

-- View 1: Automated Data Quality Audit
CREATE OR REPLACE VIEW vw_data_quality_audit AS
SELECT 'Duplicate Order IDs' AS check_name,
       COUNT(*) AS defect_count,
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM (
    SELECT order_id
    FROM raw_orders_shipments
    GROUP BY order_id
    HAVING COUNT(*) > 1
) dup

UNION ALL

SELECT 'Shipped Orders Missing Delivery Date',
       COUNT(*),
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM raw_orders_shipments
WHERE order_status = 'SHIPPED'
  AND actual_delivery_date IS NULL

UNION ALL

SELECT 'Invalid Negative or Zero Order Qty',
       COUNT(*),
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM raw_orders_shipments
WHERE ordered_qty <= 0;

-- View 2: S&OP Forecast Performance (Additive Error Columns for BI)
CREATE OR REPLACE VIEW vw_sop_forecast_performance AS
WITH clean_orders AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY row_id DESC) AS rn
    FROM raw_orders_shipments
),
monthly_actuals AS (
    SELECT
        CAST(DATE_FORMAT(order_date, '%Y-%m-01') AS DATE) AS plan_month,
        region,
        sku_id,
        SUM(ordered_qty) AS actual_demand_qty
    FROM clean_orders
    WHERE rn = 1
      AND ordered_qty > 0
      AND order_status <> 'CANCELLED'
    GROUP BY 1, 2, 3
)
SELECT
    f.plan_month,
    f.region,
    f.sku_id,
    f.forecast_qty,
    COALESCE(a.actual_demand_qty, 0) AS actual_demand_qty,
    ABS(f.forecast_qty - COALESCE(a.actual_demand_qty, 0)) AS abs_error,
    (f.forecast_qty - COALESCE(a.actual_demand_qty, 0)) AS bias_error
FROM raw_forecasts f
LEFT JOIN monthly_actuals a
    ON f.plan_month = a.plan_month
   AND f.region = a.region
   AND f.sku_id = a.sku_id;
   
   -- View 3: S&OE Service Level & OTIF
CREATE OR REPLACE VIEW vw_soe_service_otif AS
WITH clean_orders AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY row_id DESC) AS rn
    FROM raw_orders_shipments
)
SELECT
    order_id,
    CAST(DATE_FORMAT(promised_date, '%Y-%m-01') AS DATE) AS delivery_month,
    region,
    sku_id,
    ordered_qty,
    delivered_qty,
    DATEDIFF(actual_delivery_date, promised_date) AS delay_days,
    CASE WHEN actual_delivery_date <= promised_date THEN 1 ELSE 0 END AS is_on_time,
    CASE WHEN delivered_qty >= ordered_qty THEN 1 ELSE 0 END AS is_in_full,
    CASE WHEN actual_delivery_date <= promised_date AND delivered_qty >= ordered_qty THEN 1 ELSE 0 END AS is_otif
FROM clean_orders
WHERE rn = 1
  AND order_status = 'SHIPPED'
  AND actual_delivery_date IS NOT NULL
  AND ordered_qty > 0;
  
  -- View 4: Inventory Health, Stockout & Expiry Risk
CREATE OR REPLACE VIEW vw_inventory_health_risk AS
WITH clean_orders AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY row_id DESC) AS rn
    FROM raw_orders_shipments
),
max_dt AS (
    SELECT MAX(order_date) AS latest_order_date
    FROM clean_orders
    WHERE rn = 1
),
trailing_30d_demand AS (
    SELECT
        o.region,
        o.sku_id,
        SUM(o.ordered_qty) / 30.0 AS avg_daily_demand
    FROM clean_orders o
    CROSS JOIN max_dt m
    WHERE o.rn = 1
      AND o.ordered_qty > 0
      AND o.order_status <> 'CANCELLED'
      AND o.order_date > DATE_SUB(m.latest_order_date, INTERVAL 30 DAY)
    GROUP BY o.region, o.sku_id
),
calc AS (
    SELECT
        i.snapshot_date,
        i.warehouse_id,
        i.region,
        i.sku_id,
        i.on_hand_qty,
        ROUND(i.on_hand_qty * s.unit_cost, 2) AS inventory_value,
        ROUND(COALESCE(d.avg_daily_demand, 0), 2) AS avg_daily_demand,
        ROUND(i.on_hand_qty / NULLIF(d.avg_daily_demand, 0), 1) AS doh,
        s.safety_stock_days,
        i.expiry_date,
        DATEDIFF(i.expiry_date, i.snapshot_date) AS days_to_expiry
    FROM raw_inventory_snapshot i
    JOIN dim_sku s
        ON i.sku_id = s.sku_id
    LEFT JOIN trailing_30d_demand d
        ON i.region = d.region
       AND i.sku_id = d.sku_id
)
SELECT
    *,
    CASE
        WHEN doh < safety_stock_days AND days_to_expiry <= 60 THEN 'Stockout & Expiry Risk'
        WHEN doh < safety_stock_days THEN 'Stockout Risk'
        WHEN days_to_expiry <= 60 THEN 'Expiry Risk (<60d)'
        ELSE 'Healthy'
    END AS risk_status
FROM calc;