# Select the humanitarian project database
USE humanitarian_program;

# Question 1 - Check the different administrative levels in the hierarchy
SELECT DISTINCT type
FROM jurisdiction_hierarchy;

# Question 1 - Check the different beneficiary categories
SELECT DISTINCT beneficiary_type
FROM beneficiary_partner_data;

# Question 1 - View the administrative hierarchy and parent relationships
SELECT *
FROM jurisdiction_hierarchy;


# Question 1A - Find partners with more than 5,000 individual beneficiaries
SELECT
    partner,
    SUM(
        CASE
            WHEN beneficiary_type = 'individuals'
            THEN beneficiaries
            ELSE 0
        END
    ) AS total_individual_beneficiaries
FROM beneficiary_partner_data
GROUP BY partner
HAVING total_individual_beneficiaries > 5000;


# Question 1B - Find villages served by more than one partner
SELECT
    village,
    COUNT(DISTINCT partner) AS total_partners
FROM beneficiary_partner_data
GROUP BY village
HAVING COUNT(DISTINCT partner) > 1;

# Question 1C - Find partners operating in more than three villages
SELECT
    partner,
    COUNT(DISTINCT village) AS villages_served
FROM beneficiary_partner_data
GROUP BY partner
HAVING COUNT(DISTINCT village) > 3;

# Question 1D - Find districts with more than 10,000 individual beneficiaries
# Question 1D - Find districts with more than 10,000 individual beneficiaries
SELECT
    d.name AS district,
    r.name AS region,
    SUM(
        CASE
            WHEN b.beneficiary_type = 'individuals'
            THEN b.beneficiaries
            ELSE 0
        END
    ) AS total_individual_beneficiaries
FROM humanitarian_program.beneficiary_partner_data AS b
JOIN humanitarian_program.jurisdiction_hierarchy AS v
    ON b.village = v.name
JOIN humanitarian_program.jurisdiction_hierarchy AS d
    ON v.parent_id = d.id
JOIN humanitarian_program.jurisdiction_hierarchy AS r
    ON d.parent_id = r.id
WHERE v.type = 'village'
  AND d.type = 'district'
  AND r.type = 'region'
GROUP BY d.id, d.name, r.name
HAVING SUM(
    CASE
        WHEN b.beneficiary_type = 'individuals'
        THEN b.beneficiaries
        ELSE 0
    END
) > 10000;


# Checking whether beneficiary village names match the village hierarchy
SELECT
    b.village,
    v.name AS hierarchy_village,
    b.beneficiaries
FROM humanitarian_program.beneficiary_partner_data b
LEFT JOIN humanitarian_program.jurisdiction_hierarchy v
    ON b.village = v.name
   AND v.type = 'village';
   

# Question 2A - Combine villages with partner activity and villages with no recorded partner activity using UNION ALL
SELECT
    vl.village,
    b.partner,
    'Partner activity recorded' AS activity_status
FROM village_locations vl
JOIN beneficiary_partner_data b
    ON vl.village = b.village

UNION ALL

SELECT
    vl.village,
    NULL AS partner,
    'No recorded partner activity' AS activity_status
FROM village_locations vl
LEFT JOIN beneficiary_partner_data b
    ON vl.village = b.village
WHERE b.village IS NULL;


# Question 2B - Combine village names from both tables and display each village only once using UNION
SELECT village
FROM village_locations

UNION

SELECT village
FROM beneficiary_partner_data;

# Question 3A - Find villages with coverage above the average village coverage
SELECT
    village,
    total_population,
    total_individual_beneficiaries,
    ROUND(
        total_individual_beneficiaries / NULLIF(total_population, 0) * 100,
        2
    ) AS coverage_percentage
FROM (
    SELECT
        vl.village,
        vl.total_population,
        COALESCE(SUM(
            CASE
                WHEN b.beneficiary_type = 'individuals'
                THEN b.beneficiaries
                ELSE 0
            END
        ), 0) AS total_individual_beneficiaries
    FROM village_locations vl
    LEFT JOIN beneficiary_partner_data b
        ON vl.village = b.village
    GROUP BY vl.village, vl.total_population
) AS village_totals
WHERE
    total_individual_beneficiaries / NULLIF(total_population, 0)
    >
    (
        SELECT AVG(village_coverage)
        FROM (
            SELECT
                COALESCE(SUM(
                    CASE
                        WHEN b.beneficiary_type = 'individuals'
                        THEN b.beneficiaries
                        ELSE 0
                    END
                ), 0) / NULLIF(vl.total_population, 0) AS village_coverage
            FROM village_locations vl
            LEFT JOIN beneficiary_partner_data b
                ON vl.village = b.village
            GROUP BY vl.village, vl.total_population
        ) AS average_coverage
    );
    
    

# Question 3B - Find partners whose individual beneficiary totals are above the average partner total
SELECT
    partner,
    total_individual_beneficiaries
FROM (
    SELECT
        partner,
        SUM(
            CASE
                WHEN beneficiary_type = 'individuals'
                THEN beneficiaries
                ELSE 0
            END
        ) AS total_individual_beneficiaries
    FROM beneficiary_partner_data
    GROUP BY partner
) AS partner_totals
WHERE total_individual_beneficiaries >
(
    SELECT AVG(total_individual_beneficiaries)
    FROM (
        SELECT
            partner,
            SUM(
                CASE
                    WHEN beneficiary_type = 'individuals'
                    THEN beneficiaries
                    ELSE 0
                END
            ) AS total_individual_beneficiaries
        FROM beneficiary_partner_data
        GROUP BY partner
    ) AS average_partner_totals
);    

# Question 4 - Use CTEs to calculate district population, individual beneficiaries, coverage and number of partners
WITH village_district AS (
    SELECT
        id AS village_id,
        name AS village,
        parent_id AS district_id
    FROM jurisdiction_hierarchy
    WHERE type = 'village'
),

district_population AS (
    SELECT
        vd.district_id,
        SUM(vl.total_population) AS district_population
    FROM village_district vd
    JOIN village_locations vl
        ON vd.village = vl.village
    GROUP BY vd.district_id
),

district_beneficiaries AS (
    SELECT
        vd.district_id,
        SUM(
            CASE
                WHEN b.beneficiary_type = 'individuals'
                THEN b.beneficiaries
                ELSE 0
            END
        ) AS total_individual_beneficiaries,
        COUNT(DISTINCT b.partner) AS number_of_partners
    FROM village_district vd
    LEFT JOIN beneficiary_partner_data b
        ON vd.village = b.village
    GROUP BY vd.district_id
)

SELECT
    r.name AS region,
    d.name AS district,
    dp.district_population,
    COALESCE(db.total_individual_beneficiaries, 0)
        AS total_individual_beneficiaries,
    ROUND(
        COALESCE(db.total_individual_beneficiaries, 0)
        / NULLIF(dp.district_population, 0) * 100,
        2
    ) AS coverage_percentage,
    COALESCE(db.number_of_partners, 0) AS number_of_partners
FROM district_population dp
JOIN jurisdiction_hierarchy d
    ON dp.district_id = d.id
JOIN jurisdiction_hierarchy r
    ON d.parent_id = r.id
LEFT JOIN district_beneficiaries db
    ON dp.district_id = db.district_id
ORDER BY r.name, d.name;


# Question 5A - Rank partners according to their total individual beneficiaries
SELECT
    partner,
    total_individual_beneficiaries,
    RANK() OVER (
        ORDER BY total_individual_beneficiaries DESC
    ) AS partner_rank
FROM (
    SELECT
        partner,
        SUM(
            CASE
                WHEN beneficiary_type = 'individuals'
                THEN beneficiaries
                ELSE 0
            END
        ) AS total_individual_beneficiaries
    FROM beneficiary_partner_data
    GROUP BY partner
) AS partner_totals;


# Question 5B - Rank districts by individual beneficiaries within each region
SELECT
    region,
    district,
    total_individual_beneficiaries,
    RANK() OVER (
        PARTITION BY region
        ORDER BY total_individual_beneficiaries DESC
    ) AS district_rank
FROM (
    SELECT
        r.name AS region,
        d.name AS district,
        d.id AS district_id,
        SUM(
            CASE
                WHEN b.beneficiary_type = 'individuals'
                THEN b.beneficiaries
                ELSE 0
            END
        ) AS total_individual_beneficiaries
    FROM jurisdiction_hierarchy d
    JOIN jurisdiction_hierarchy r
        ON d.parent_id = r.id
    LEFT JOIN jurisdiction_hierarchy v
        ON v.parent_id = d.id
       AND v.type = 'village'
    LEFT JOIN beneficiary_partner_data b
        ON b.village = v.name
    WHERE d.type = 'district'
      AND r.type = 'region'
    GROUP BY r.name, d.name, d.id
) AS district_totals;


# Question 5C - Use ROW_NUMBER to identify the top partner in every district
SELECT
    region,
    district,
    partner,
    total_individual_beneficiaries,
    partner_position
FROM (
    SELECT
        r.name AS region,
        d.name AS district,
        b.partner,
        SUM(
            CASE
                WHEN b.beneficiary_type = 'individuals'
                THEN b.beneficiaries
                ELSE 0
            END
        ) AS total_individual_beneficiaries,
        ROW_NUMBER() OVER (
            PARTITION BY d.id
            ORDER BY SUM(
                CASE
                    WHEN b.beneficiary_type = 'individuals'
                    THEN b.beneficiaries
                    ELSE 0
                END
            ) DESC, b.partner
        ) AS partner_position
    FROM beneficiary_partner_data b
    JOIN jurisdiction_hierarchy v
        ON b.village = v.name
       AND v.type = 'village'
    JOIN jurisdiction_hierarchy d
        ON v.parent_id = d.id
       AND d.type = 'district'
    JOIN jurisdiction_hierarchy r
        ON d.parent_id = r.id
       AND r.type = 'region'
    GROUP BY r.name, d.name, d.id, b.partner
) AS ranked_partners
WHERE partner_position = 1;


# Question 6A - Create a view showing district population, individual beneficiaries, coverage and partner count
CREATE OR REPLACE VIEW district_summary AS
SELECT
    r.name AS region,
    d.name AS district,
    dp.district_population,
    COALESCE(db.total_individual_beneficiaries, 0)
        AS total_individual_beneficiaries,
    ROUND(
        COALESCE(db.total_individual_beneficiaries, 0)
        / NULLIF(dp.district_population, 0) * 100,
        2
    ) AS coverage_percentage,
    COALESCE(db.number_of_partners, 0) AS number_of_partners
FROM (
    SELECT
        v.parent_id AS district_id,
        SUM(vl.total_population) AS district_population
    FROM jurisdiction_hierarchy v
    JOIN village_locations vl
        ON v.name = vl.village
    WHERE v.type = 'village'
    GROUP BY v.parent_id
) AS dp
JOIN jurisdiction_hierarchy d
    ON dp.district_id = d.id
JOIN jurisdiction_hierarchy r
    ON d.parent_id = r.id
LEFT JOIN (
    SELECT
        v.parent_id AS district_id,
        SUM(
            CASE
                WHEN b.beneficiary_type = 'individuals'
                THEN b.beneficiaries
                ELSE 0
            END
        ) AS total_individual_beneficiaries,
        COUNT(DISTINCT b.partner) AS number_of_partners
    FROM jurisdiction_hierarchy v
    LEFT JOIN beneficiary_partner_data b
        ON v.name = b.village
    WHERE v.type = 'village'
    GROUP BY v.parent_id
) AS db
    ON dp.district_id = db.district_id;
    
 
 
# Question 6B - Create a view showing each partner's individual beneficiaries, villages served and districts reached
CREATE OR REPLACE VIEW partner_summary AS
SELECT
    b.partner,
    SUM(
        CASE
            WHEN b.beneficiary_type = 'individuals'
            THEN b.beneficiaries
            ELSE 0
        END
    ) AS total_individual_beneficiaries,
    COUNT(DISTINCT b.village) AS villages_served,
    COUNT(DISTINCT d.id) AS districts_reached
FROM beneficiary_partner_data b
LEFT JOIN jurisdiction_hierarchy v
    ON b.village = v.name
   AND v.type = 'village'
LEFT JOIN jurisdiction_hierarchy d
    ON v.parent_id = d.id
   AND d.type = 'district'
GROUP BY b.partner; 
    
    
# Question 6 - Display the district summary view
SELECT *
FROM district_summary;

# Question 6 - Display the partner summary view
SELECT *
FROM partner_summary;

# Question 7A - Create a BEFORE INSERT trigger to prevent negative beneficiary values
DROP TRIGGER IF EXISTS prevent_negative_beneficiaries;

DELIMITER $$

CREATE TRIGGER prevent_negative_beneficiaries
BEFORE INSERT ON beneficiary_partner_data
FOR EACH ROW
BEGIN
    IF NEW.beneficiaries < 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Beneficiaries cannot be negative';
    END IF;
END$$

DELIMITER ;


# Question 7B - Create a log table to store new beneficiary records
CREATE TABLE IF NOT EXISTS beneficiary_insert_log (
    log_id INT AUTO_INCREMENT PRIMARY KEY,
    partner VARCHAR(30),
    village VARCHAR(30),
    beneficiaries INT,
    inserted_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);


# Question 7C - Create an AFTER INSERT trigger to automatically log beneficiary records
DROP TRIGGER IF EXISTS log_new_beneficiary;

DELIMITER $$

CREATE TRIGGER log_new_beneficiary
AFTER INSERT ON beneficiary_partner_data
FOR EACH ROW
BEGIN
    INSERT INTO beneficiary_insert_log (
        partner,
        village,
        beneficiaries
    )
    VALUES (
        NEW.partner,
        NEW.village,
        NEW.beneficiaries
    );
END$$

DELIMITER ;


# Question 7 - Display all records stored in the beneficiary insert log
SELECT *
FROM beneficiary_insert_log;

# Question 8A - Create a stored procedure to retrieve a report for a selected partner
DROP PROCEDURE IF EXISTS GetPartnerReport;

DELIMITER $$

CREATE PROCEDURE GetPartnerReport(IN p_partner_name VARCHAR(30))
BEGIN
    SELECT
        partner,
        total_individual_beneficiaries,
        villages_served,
        districts_reached,
        partner_rank
    FROM (
        SELECT
            b.partner,
            SUM(
                CASE
                    WHEN b.beneficiary_type = 'individuals'
                    THEN b.beneficiaries
                    ELSE 0
                END
            ) AS total_individual_beneficiaries,
            COUNT(DISTINCT b.village) AS villages_served,
            COUNT(DISTINCT d.id) AS districts_reached,
            RANK() OVER (
                ORDER BY SUM(
                    CASE
                        WHEN b.beneficiary_type = 'individuals'
                        THEN b.beneficiaries
                        ELSE 0
                    END
                ) DESC
            ) AS partner_rank
        FROM beneficiary_partner_data b
        LEFT JOIN jurisdiction_hierarchy v
            ON b.village = v.name
           AND v.type = 'village'
        LEFT JOIN jurisdiction_hierarchy d
            ON v.parent_id = d.id
           AND d.type = 'district'
        GROUP BY b.partner
    ) AS partner_report
    WHERE partner = p_partner_name;
END$$

DELIMITER ;
    
    
# Question 8A - Run the partner report for a selected partner
CALL GetPartnerReport('Enter Partner Name');

# Question 8B - Create a stored procedure to retrieve an impact report for a selected district
DROP PROCEDURE IF EXISTS GetDistrictImpact;

DELIMITER $$

CREATE PROCEDURE GetDistrictImpact(IN p_district_name VARCHAR(50))
BEGIN
    SELECT
        region,
        district,
        district_population,
        total_individual_beneficiaries,
        coverage_percentage,
        number_of_partners
    FROM district_summary
    WHERE district = p_district_name;
END$$

DELIMITER ;

# Question 8B - Run the district impact report for a selected district
CALL GetDistrictImpact('Enter District Name');


# Advanced Challenge 1 - Identify the highest-beneficiary partner in each district
WITH district_partner_totals AS (
    SELECT
        r.name AS region,
        d.name AS district,
        d.id AS district_id,
        b.partner,
        SUM(
            CASE
                WHEN b.beneficiary_type = 'individuals'
                THEN b.beneficiaries
                ELSE 0
            END
        ) AS total_individual_beneficiaries
    FROM beneficiary_partner_data b
    JOIN jurisdiction_hierarchy v
        ON b.village = v.name
       AND v.type = 'village'
    JOIN jurisdiction_hierarchy d
        ON v.parent_id = d.id
       AND d.type = 'district'
    JOIN jurisdiction_hierarchy r
        ON d.parent_id = r.id
       AND r.type = 'region'
    GROUP BY r.name, d.name, d.id, b.partner
),

ranked_partners AS (
    SELECT
        region,
        district,
        partner,
        total_individual_beneficiaries,
        RANK() OVER (
            PARTITION BY district_id
            ORDER BY total_individual_beneficiaries DESC
        ) AS partner_rank
    FROM district_partner_totals
)

SELECT
    region,
    district,
    partner,
    total_individual_beneficiaries
FROM ranked_partners
WHERE partner_rank = 1;


# Advanced Challenge 2 - Find districts whose coverage is above the average district coverage
SELECT
    region,
    district,
    district_population,
    total_individual_beneficiaries,
    coverage_percentage
FROM district_summary
WHERE coverage_percentage >
(
    SELECT AVG(coverage_percentage)
    FROM district_summary
);

# Advanced Challenge 3 - Find partners who have the highest individual beneficiary total in at least one district
WITH district_partner_totals AS (
    SELECT
        d.id AS district_id,
        d.name AS district,
        r.name AS region,
        b.partner,
        SUM(
            CASE
                WHEN b.beneficiary_type = 'individuals'
                THEN b.beneficiaries
                ELSE 0
            END
        ) AS total_individual_beneficiaries
    FROM beneficiary_partner_data b
    JOIN jurisdiction_hierarchy v
        ON b.village = v.name
       AND v.type = 'village'
    JOIN jurisdiction_hierarchy d
        ON v.parent_id = d.id
       AND d.type = 'district'
    JOIN jurisdiction_hierarchy r
        ON d.parent_id = r.id
       AND r.type = 'region'
    GROUP BY d.id, d.name, r.name, b.partner
),

ranked_partners AS (
    SELECT
        district_id,
        district,
        region,
        partner,
        total_individual_beneficiaries,
        RANK() OVER (
            PARTITION BY district_id
            ORDER BY total_individual_beneficiaries DESC
        ) AS partner_rank
    FROM district_partner_totals
)

SELECT DISTINCT
    partner
FROM ranked_partners
WHERE partner_rank = 1;
    
# Checking the exact column names in the beneficiary table
DESCRIBE beneficiary_partner_data;

# Checking the village names and their parent districts
SELECT *
FROM jurisdiction_hierarchy
WHERE type = 'village';

# Finding the exact foreign-key connections between the three humanitarian tables
SELECT
    TABLE_NAME,
    COLUMN_NAME,
    REFERENCED_TABLE_NAME,
    REFERENCED_COLUMN_NAME,
    CONSTRAINT_NAME
FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = 'ABC_DATA'
  AND TABLE_NAME IN (
      'beneficiary_partner_data',
      'village_locations',
      'jurisdiction_hierarchy'
  )
  AND REFERENCED_TABLE_NAME IS NOT NULL;
  
  # Moving the three humanitarian tables from ABC_DATA to humanitarian_program
RENAME TABLE
    ABC_DATA.village_locations
        TO humanitarian_program.village_locations,

    ABC_DATA.jurisdiction_hierarchy
        TO humanitarian_program.jurisdiction_hierarchy,

    ABC_DATA.beneficiary_partner_data
        TO humanitarian_program.beneficiary_partner_data;
        
        
# Select the humanitarian project database
USE humanitarian_program;

# Display the tables in the humanitarian project
SHOW TABLES;     


# Checking that all three humanitarian tables contain their original data
SELECT 'beneficiary_partner_data' AS table_name, COUNT(*) AS total_rows
FROM humanitarian_program.beneficiary_partner_data

UNION ALL

SELECT 'jurisdiction_hierarchy', COUNT(*)
FROM humanitarian_program.jurisdiction_hierarchy

UNION ALL

SELECT 'village_locations', COUNT(*)
FROM humanitarian_program.village_locations;   