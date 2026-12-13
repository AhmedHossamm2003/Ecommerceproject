-- Stable data snapshot for the Course Phase 4 Kestra rerun demonstration.
-- Run before and after executing university.ecommerce.olist_ecommerce_pipeline.
-- The output row and snapshot_fingerprint must remain identical.

WITH snapshot AS (
    SELECT
        (SELECT COUNT(*) FROM raw_data.records) AS raw_records,
        (SELECT COUNT(DISTINCT source_file) FROM raw_data.records) AS raw_source_files,
        (SELECT COUNT(*) FROM clean_data.orders) AS clean_orders,
        (SELECT COUNT(*) FROM clean_data.order_items) AS clean_order_items,
        (SELECT COUNT(*) FROM clean_data.customers) AS clean_customers,
        (SELECT COUNT(*) FROM clean_data.products) AS clean_products,
        (SELECT COUNT(*) FROM warehouse.fact_order_items) AS fact_order_items,
        (SELECT COUNT(*) FROM warehouse.dim_customers) AS dim_customers,
        (SELECT COUNT(*) FROM warehouse.dim_products) AS dim_products,
        (SELECT COUNT(*) FROM warehouse.dim_sellers) AS dim_sellers,
        (SELECT COALESCE(SUM(item_price), 0) FROM warehouse.fact_order_items) AS fact_item_revenue,
        (SELECT COUNT(*) FROM analytics.vw_category_sales) AS category_view_rows,
        (SELECT COUNT(*) FROM analytics.vw_monthly_sales) AS monthly_view_rows,
        (SELECT COUNT(*) FROM analytics.vw_state_sales) AS state_view_rows
)
SELECT
    raw_records,
    raw_source_files,
    clean_orders,
    clean_order_items,
    clean_customers,
    clean_products,
    fact_order_items,
    dim_customers,
    dim_products,
    dim_sellers,
    fact_item_revenue,
    category_view_rows,
    monthly_view_rows,
    state_view_rows,
    MD5(CONCAT_WS(
        '|', raw_records, raw_source_files, clean_orders, clean_order_items,
        clean_customers, clean_products, fact_order_items, dim_customers,
        dim_products, dim_sellers, fact_item_revenue, category_view_rows,
        monthly_view_rows, state_view_rows
    )) AS snapshot_fingerprint
FROM snapshot;
