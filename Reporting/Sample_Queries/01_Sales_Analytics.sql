-- =============================================
-- Sales Analytics Sample Queries
-- Purpose: Demonstrate reporting capabilities with comprehensive business analytics
-- Author: SSIS ETL Pipeline
-- Date: 2025-09-29
-- =============================================

USE [DataWarehouse_Gold]
GO

-- =============================================
-- Executive Dashboard Queries
-- =============================================

/**
 * Monthly Sales Performance Overview
 * 
 * Purpose: Provide high-level sales metrics for executive reporting
 * 
 * Returns:
 *     Monthly sales totals, growth rates, and key performance indicators
 * 
 * Example:
 *     -- Get last 12 months performance
 *     SELECT * FROM vw_monthly_sales_performance
 *     WHERE year_month >= FORMAT(DATEADD(MONTH, -12, GETDATE()), 'yyyyMM')
 */
CREATE VIEW gold.vw_monthly_sales_performance
AS
WITH MonthlySales AS (
    SELECT 
        t.year_number,
        t.month_number,
        t.month_name,
        FORMAT(t.full_date, 'yyyy-MM') AS year_month,
        
        -- Core metrics
        SUM(f.line_total_amount) AS total_sales,
        SUM(f.line_profit_amount) AS total_profit,
        SUM(f.quantity_sold) AS total_quantity,
        COUNT(DISTINCT f.order_id) AS total_orders,
        COUNT(DISTINCT f.customer_key) AS unique_customers,
        COUNT(DISTINCT f.product_key) AS unique_products,
        
        -- Average metrics
        AVG(f.line_total_amount) AS avg_line_value,
        SUM(f.line_total_amount) / NULLIF(COUNT(DISTINCT f.order_id), 0) AS avg_order_value,
        
        -- Profit margins
        CASE 
            WHEN SUM(f.line_total_amount) > 0 
            THEN SUM(f.line_profit_amount) / SUM(f.line_total_amount) * 100
            ELSE 0 
        END AS profit_margin_percent
        
    FROM gold.fact_sales f
    INNER JOIN gold.dim_time t ON f.order_date_key = t.time_key
    WHERE t.year_number >= YEAR(GETDATE()) - 2 -- Last 2 years
    GROUP BY t.year_number, t.month_number, t.month_name, FORMAT(t.full_date, 'yyyy-MM')
),
SalesWithGrowth AS (
    SELECT *,
        -- Month-over-month growth
        LAG(total_sales, 1) OVER (ORDER BY year_month) AS prev_month_sales,
        CASE 
            WHEN LAG(total_sales, 1) OVER (ORDER BY year_month) > 0
            THEN ((total_sales - LAG(total_sales, 1) OVER (ORDER BY year_month)) / 
                  LAG(total_sales, 1) OVER (ORDER BY year_month)) * 100
            ELSE NULL
        END AS mom_growth_percent,
        
        -- Year-over-year growth
        LAG(total_sales, 12) OVER (ORDER BY year_month) AS prev_year_sales,
        CASE 
            WHEN LAG(total_sales, 12) OVER (ORDER BY year_month) > 0
            THEN ((total_sales - LAG(total_sales, 12) OVER (ORDER BY year_month)) / 
                  LAG(total_sales, 12) OVER (ORDER BY year_month)) * 100
            ELSE NULL
        END AS yoy_growth_percent
        
    FROM MonthlySales
)
SELECT 
    year_number,
    month_number,
    month_name,
    year_month,
    total_sales,
    total_profit,
    total_quantity,
    total_orders,
    unique_customers,
    unique_products,
    avg_line_value,
    avg_order_value,
    profit_margin_percent,
    mom_growth_percent,
    yoy_growth_percent,
    
    -- Performance indicators
    CASE 
        WHEN mom_growth_percent > 10 THEN 'EXCELLENT'
        WHEN mom_growth_percent > 5 THEN 'GOOD'
        WHEN mom_growth_percent > 0 THEN 'POSITIVE'
        WHEN mom_growth_percent > -5 THEN 'DECLINING'
        ELSE 'POOR'
    END AS performance_rating
    
FROM SalesWithGrowth
GO

/**
 * Customer Segmentation Analysis with RFM Scoring
 * 
 * Purpose: Advanced customer analytics with recency, frequency, and monetary analysis
 * 
 * Returns:
 *     Customer segments with behavioral insights and recommendations
 */
CREATE VIEW gold.vw_customer_rfm_analysis
AS
WITH CustomerMetrics AS (
    SELECT 
        c.customer_key,
        c.customer_id,
        c.company_name,
        c.country,
        c.customer_segment,
        
        -- Recency (days since last order)
        DATEDIFF(DAY, MAX(t.full_date), GETDATE()) AS recency_days,
        
        -- Frequency (number of orders)
        COUNT(DISTINCT f.order_id) AS frequency_orders,
        
        -- Monetary (total sales amount)
        SUM(f.line_total_amount) AS monetary_value,
        
        -- Additional metrics
        AVG(f.line_total_amount) AS avg_order_value,
        MIN(t.full_date) AS first_order_date,
        MAX(t.full_date) AS last_order_date,
        COUNT(DISTINCT f.product_key) AS unique_products_purchased
        
    FROM gold.dim_customer c
    INNER JOIN gold.fact_sales f ON c.customer_key = f.customer_key
    INNER JOIN gold.dim_time t ON f.order_date_key = t.time_key
    WHERE c.is_current = 1
      AND t.full_date >= DATEADD(YEAR, -2, GETDATE()) -- Last 2 years
    GROUP BY c.customer_key, c.customer_id, c.company_name, c.country, c.customer_segment
),
RFMScores AS (
    SELECT *,
        -- RFM Scoring (1-5 scale, 5 being best)
        CASE 
            WHEN recency_days <= 30 THEN 5
            WHEN recency_days <= 60 THEN 4
            WHEN recency_days <= 120 THEN 3
            WHEN recency_days <= 365 THEN 2
            ELSE 1
        END AS recency_score,
        
        CASE 
            WHEN frequency_orders >= 20 THEN 5
            WHEN frequency_orders >= 10 THEN 4
            WHEN frequency_orders >= 5 THEN 3
            WHEN frequency_orders >= 2 THEN 2
            ELSE 1
        END AS frequency_score,
        
        CASE 
            WHEN monetary_value >= 10000 THEN 5
            WHEN monetary_value >= 5000 THEN 4
            WHEN monetary_value >= 2000 THEN 3
            WHEN monetary_value >= 500 THEN 2
            ELSE 1
        END AS monetary_score
        
    FROM CustomerMetrics
)
SELECT 
    customer_key,
    customer_id,
    company_name,
    country,
    customer_segment,
    recency_days,
    frequency_orders,
    monetary_value,
    avg_order_value,
    first_order_date,
    last_order_date,
    unique_products_purchased,
    recency_score,
    frequency_score,
    monetary_score,
    
    -- Combined RFM segment
    CASE 
        WHEN recency_score >= 4 AND frequency_score >= 4 AND monetary_score >= 4 THEN 'CHAMPIONS'
        WHEN recency_score >= 3 AND frequency_score >= 3 AND monetary_score >= 4 THEN 'LOYAL_CUSTOMERS'
        WHEN recency_score >= 4 AND frequency_score <= 2 AND monetary_score >= 3 THEN 'POTENTIAL_LOYALISTS'
        WHEN recency_score >= 4 AND frequency_score <= 2 AND monetary_score <= 2 THEN 'NEW_CUSTOMERS'
        WHEN recency_score >= 3 AND frequency_score >= 3 AND monetary_score <= 3 THEN 'PROMISING'
        WHEN recency_score <= 2 AND frequency_score >= 3 AND monetary_score >= 3 THEN 'AT_RISK'
        WHEN recency_score <= 2 AND frequency_score >= 4 AND monetary_score >= 4 THEN 'CANNOT_LOSE_THEM'
        WHEN recency_score <= 2 AND frequency_score <= 2 AND monetary_score >= 4 THEN 'HIBERNATING'
        ELSE 'LOST'
    END AS rfm_segment,
    
    -- Recommended actions
    CASE 
        WHEN recency_score >= 4 AND frequency_score >= 4 AND monetary_score >= 4 THEN 'Reward loyalty, upsell premium products'
        WHEN recency_score >= 3 AND frequency_score >= 3 AND monetary_score >= 4 THEN 'Nurture relationship, cross-sell'
        WHEN recency_score >= 4 AND frequency_score <= 2 AND monetary_score >= 3 THEN 'Offer membership, loyalty program'
        WHEN recency_score >= 4 AND frequency_score <= 2 AND monetary_score <= 2 THEN 'Focus on onboarding, product education'
        WHEN recency_score <= 2 AND frequency_score >= 3 AND monetary_score >= 3 THEN 'Send personalized reactivation campaigns'
        WHEN recency_score <= 2 AND frequency_score >= 4 AND monetary_score >= 4 THEN 'Win back with special offers'
        ELSE 'Re-engagement campaign or sunset'
    END AS recommended_action
    
FROM RFMScores
GO

-- =============================================
-- Product Performance Analytics
-- =============================================

/**
 * Product Performance Dashboard with ABC/XYZ Analysis
 * 
 * Purpose: Comprehensive product analytics for inventory and marketing decisions
 * 
 * Returns:
 *     Product performance metrics with classification and recommendations
 */
CREATE VIEW gold.vw_product_performance_dashboard
AS
WITH ProductMetrics AS (
    SELECT 
        p.product_key,
        p.product_id,
        p.product_name,
        p.category_name,
        p.supplier_name,
        p.discontinued,
        
        -- Sales metrics (last 12 months)
        SUM(f.quantity_sold) AS total_quantity_sold,
        SUM(f.line_total_amount) AS total_sales_amount,
        SUM(f.line_profit_amount) AS total_profit_amount,
        COUNT(DISTINCT f.order_id) AS total_orders,
        COUNT(DISTINCT f.customer_key) AS unique_customers,
        
        -- Average metrics
        AVG(f.unit_price) AS avg_selling_price,
        AVG(f.quantity_sold) AS avg_quantity_per_order,
        SUM(f.line_total_amount) / NULLIF(COUNT(DISTINCT f.order_id), 0) AS avg_order_value,
        
        -- Profit metrics
        CASE 
            WHEN SUM(f.line_total_amount) > 0 
            THEN SUM(f.line_profit_amount) / SUM(f.line_total_amount) * 100
            ELSE 0 
        END AS profit_margin_percent,
        
        -- Demand variability (coefficient of variation)
        CASE 
            WHEN AVG(CAST(f.quantity_sold AS FLOAT)) > 0
            THEN STDEV(CAST(f.quantity_sold AS FLOAT)) / AVG(CAST(f.quantity_sold AS FLOAT))
            ELSE 0
        END AS demand_variability
        
    FROM gold.dim_product p
    LEFT JOIN gold.fact_sales f ON p.product_key = f.product_key
    LEFT JOIN gold.dim_time t ON f.order_date_key = t.time_key
    WHERE p.is_current = 1
      AND (t.full_date IS NULL OR t.full_date >= DATEADD(YEAR, -1, GETDATE()))
    GROUP BY p.product_key, p.product_id, p.product_name, p.category_name, p.supplier_name, p.discontinued
),
ProductRankings AS (
    SELECT *,
        -- Sales ranking
        ROW_NUMBER() OVER (ORDER BY total_sales_amount DESC) AS sales_rank,
        PERCENT_RANK() OVER (ORDER BY total_sales_amount DESC) AS sales_percentile,
        
        -- Profit ranking
        ROW_NUMBER() OVER (ORDER BY total_profit_amount DESC) AS profit_rank,
        PERCENT_RANK() OVER (ORDER BY total_profit_amount DESC) AS profit_percentile,
        
        -- Quantity ranking
        ROW_NUMBER() OVER (ORDER BY total_quantity_sold DESC) AS quantity_rank,
        PERCENT_RANK() OVER (ORDER BY total_quantity_sold DESC) AS quantity_percentile
        
    FROM ProductMetrics
)
SELECT 
    product_key,
    product_id,
    product_name,
    category_name,
    supplier_name,
    discontinued,
    total_quantity_sold,
    total_sales_amount,
    total_profit_amount,
    total_orders,
    unique_customers,
    avg_selling_price,
    avg_quantity_per_order,
    avg_order_value,
    profit_margin_percent,
    demand_variability,
    sales_rank,
    profit_rank,
    quantity_rank,
    
    -- ABC Classification (based on sales value)
    CASE 
        WHEN sales_percentile <= 0.2 THEN 'A' -- Top 20%
        WHEN sales_percentile <= 0.5 THEN 'B' -- Next 30%
        ELSE 'C' -- Bottom 50%
    END AS abc_classification,
    
    -- XYZ Classification (based on demand variability)
    CASE 
        WHEN demand_variability <= 0.5 THEN 'X' -- Low variability
        WHEN demand_variability <= 1.0 THEN 'Y' -- Medium variability
        ELSE 'Z' -- High variability
    END AS xyz_classification,
    
    -- Product lifecycle stage
    CASE 
        WHEN total_orders = 0 THEN 'DISCONTINUED'
        WHEN sales_rank <= 10 AND profit_margin_percent > 20 THEN 'STAR'
        WHEN sales_rank <= 50 AND profit_margin_percent > 15 THEN 'GROWTH'
        WHEN sales_rank <= 200 AND profit_margin_percent > 10 THEN 'MATURE'
        WHEN profit_margin_percent <= 5 THEN 'DECLINE'
        ELSE 'QUESTION_MARK'
    END AS lifecycle_stage,
    
    -- Recommendations
    CASE 
        WHEN sales_percentile <= 0.2 AND demand_variability <= 0.5 THEN 'Maintain high inventory, focus marketing'
        WHEN sales_percentile <= 0.2 AND demand_variability > 1.0 THEN 'Monitor closely, flexible inventory'
        WHEN sales_percentile > 0.8 AND profit_margin_percent < 10 THEN 'Consider discontinuation'
        WHEN profit_margin_percent > 30 THEN 'Promote heavily, increase production'
        WHEN unique_customers < 5 THEN 'Niche product, targeted marketing'
        ELSE 'Standard management approach'
    END AS management_recommendation
    
FROM ProductRankings
GO

-- =============================================
-- Advanced Analytics Queries
-- =============================================

/**
 * Market Basket Analysis - Products Frequently Bought Together
 * 
 * Purpose: Identify product associations for cross-selling opportunities
 * 
 * Returns:
 *     Product pairs with association metrics
 */
CREATE VIEW gold.vw_market_basket_analysis
AS
WITH ProductPairs AS (
    SELECT 
        f1.product_key AS product_a_key,
        p1.product_name AS product_a_name,
        p1.category_name AS product_a_category,
        f2.product_key AS product_b_key,
        p2.product_name AS product_b_name,
        p2.category_name AS product_b_category,
        COUNT(DISTINCT f1.order_id) AS co_occurrence_count,
        COUNT(DISTINCT f1.customer_key) AS unique_customers
        
    FROM gold.fact_sales f1
    INNER JOIN gold.fact_sales f2 ON f1.order_id = f2.order_id AND f1.product_key < f2.product_key
    INNER JOIN gold.dim_product p1 ON f1.product_key = p1.product_key
    INNER JOIN gold.dim_product p2 ON f2.product_key = p2.product_key
    INNER JOIN gold.dim_time t ON f1.order_date_key = t.time_key
    WHERE t.full_date >= DATEADD(YEAR, -1, GETDATE())
      AND p1.is_current = 1
      AND p2.is_current = 1
    GROUP BY f1.product_key, p1.product_name, p1.category_name,
             f2.product_key, p2.product_name, p2.category_name
    HAVING COUNT(DISTINCT f1.order_id) >= 5 -- Minimum co-occurrence threshold
),
ProductTotals AS (
    SELECT 
        p.product_key,
        COUNT(DISTINCT f.order_id) AS total_orders
    FROM gold.dim_product p
    INNER JOIN gold.fact_sales f ON p.product_key = f.product_key
    INNER JOIN gold.dim_time t ON f.order_date_key = t.time_key
    WHERE t.full_date >= DATEADD(YEAR, -1, GETDATE())
      AND p.is_current = 1
    GROUP BY p.product_key
)
SELECT 
    pp.product_a_key,
    pp.product_a_name,
    pp.product_a_category,
    pp.product_b_key,
    pp.product_b_name,
    pp.product_b_category,
    pp.co_occurrence_count,
    pp.unique_customers,
    pt1.total_orders AS product_a_total_orders,
    pt2.total_orders AS product_b_total_orders,
    
    -- Support: P(A and B)
    CAST(pp.co_occurrence_count AS FLOAT) / 
        (SELECT COUNT(DISTINCT order_id) FROM gold.fact_sales f 
         INNER JOIN gold.dim_time t ON f.order_date_key = t.time_key
         WHERE t.full_date >= DATEADD(YEAR, -1, GETDATE())) AS support,
    
    -- Confidence: P(B|A)
    CAST(pp.co_occurrence_count AS FLOAT) / pt1.total_orders AS confidence_a_to_b,
    
    -- Confidence: P(A|B)
    CAST(pp.co_occurrence_count AS FLOAT) / pt2.total_orders AS confidence_b_to_a,
    
    -- Lift: Confidence / P(B)
    (CAST(pp.co_occurrence_count AS FLOAT) / pt1.total_orders) / 
    (CAST(pt2.total_orders AS FLOAT) / 
        (SELECT COUNT(DISTINCT order_id) FROM gold.fact_sales f 
         INNER JOIN gold.dim_time t ON f.order_date_key = t.time_key
         WHERE t.full_date >= DATEADD(YEAR, -1, GETDATE()))) AS lift_a_to_b
         
FROM ProductPairs pp
INNER JOIN ProductTotals pt1 ON pp.product_a_key = pt1.product_key
INNER JOIN ProductTotals pt2 ON pp.product_b_key = pt2.product_key
WHERE (CAST(pp.co_occurrence_count AS FLOAT) / pt1.total_orders) > 0.1 -- Minimum confidence threshold
GO

/**
 * Seasonal Analysis with Trend Detection
 * 
 * Purpose: Identify seasonal patterns and trends for demand planning
 * 
 * Returns:
 *     Monthly sales patterns with seasonal indices and trend analysis
 */
CREATE VIEW gold.vw_seasonal_analysis
AS
WITH MonthlySales AS (
    SELECT 
        t.year_number,
        t.month_number,
        t.month_name,
        p.category_name,
        SUM(f.line_total_amount) AS monthly_sales,
        SUM(f.quantity_sold) AS monthly_quantity
        
    FROM gold.fact_sales f
    INNER JOIN gold.dim_time t ON f.order_date_key = t.time_key
    INNER JOIN gold.dim_product p ON f.product_key = p.product_key
    WHERE t.year_number >= YEAR(GETDATE()) - 3 -- Last 3 years
      AND p.is_current = 1
    GROUP BY t.year_number, t.month_number, t.month_name, p.category_name
),
CategoryAverages AS (
    SELECT 
        category_name,
        month_number,
        month_name,
        AVG(monthly_sales) AS avg_monthly_sales,
        STDEV(monthly_sales) AS stdev_monthly_sales,
        COUNT(*) AS year_count
        
    FROM MonthlySales
    GROUP BY category_name, month_number, month_name
),
OverallAverages AS (
    SELECT 
        category_name,
        AVG(monthly_sales) AS overall_avg_sales
    FROM MonthlySales
    GROUP BY category_name
)
SELECT 
    ca.category_name,
    ca.month_number,
    ca.month_name,
    ca.avg_monthly_sales,
    ca.stdev_monthly_sales,
    ca.year_count,
    oa.overall_avg_sales,
    
    -- Seasonal index (month average / overall average)
    CASE 
        WHEN oa.overall_avg_sales > 0 
        THEN ca.avg_monthly_sales / oa.overall_avg_sales
        ELSE 1.0 
    END AS seasonal_index,
    
    -- Coefficient of variation (measure of consistency)
    CASE 
        WHEN ca.avg_monthly_sales > 0 
        THEN ca.stdev_monthly_sales / ca.avg_monthly_sales
        ELSE 0 
    END AS coefficient_of_variation,
    
    -- Seasonal classification
    CASE 
        WHEN ca.avg_monthly_sales / oa.overall_avg_sales > 1.2 THEN 'HIGH_SEASON'
        WHEN ca.avg_monthly_sales / oa.overall_avg_sales > 1.1 THEN 'ABOVE_AVERAGE'
        WHEN ca.avg_monthly_sales / oa.overall_avg_sales < 0.8 THEN 'LOW_SEASON'
        WHEN ca.avg_monthly_sales / oa.overall_avg_sales < 0.9 THEN 'BELOW_AVERAGE'
        ELSE 'AVERAGE'
    END AS seasonal_classification
    
FROM CategoryAverages ca
INNER JOIN OverallAverages oa ON ca.category_name = oa.category_name
WHERE ca.year_count >= 2 -- Ensure we have at least 2 years of data
GO

PRINT 'Sales analytics sample queries created successfully'
GO
