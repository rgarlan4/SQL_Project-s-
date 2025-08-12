-- =====================================================================================
-- ASTRA LUXURY TRAVEL - TRAVEL AGENT ASSIGNMENT ALGORITHM
-- Simple Query Version
-- =====================================================================================

/*
ALGORITHM: Multi-factor scoring system to rank agents based on performance and customer compatibility

SCORING FACTORS:
- Performance (40%): Conversion rate + Revenue generation
- Specialization (30%): Destination expertise + Communication method fit  
- Workload (20%): Current availability (lower workload = higher score)
- Compatibility (10%): Lead source handling experience

*/

WITH AgentMetrics AS (
    SELECT 
        ah.AgentID,
        COUNT(ah.AssignmentID) as TotalAssignments,
        CASE 
            WHEN COUNT(ah.AssignmentID) > 0 THEN 
                CAST(SUM(CASE WHEN b.BookingStatus = 'Confirmed' THEN 1 ELSE 0 END) AS DECIMAL(10,4)) / 
                CAST(COUNT(ah.AssignmentID) AS DECIMAL(10,4))
            ELSE 0 
        END as ConversionRate,
        CASE 
            WHEN SUM(CASE WHEN b.BookingStatus = 'Confirmed' THEN 1 ELSE 0 END) > 0 THEN
                SUM(CASE WHEN b.BookingStatus = 'Confirmed' THEN b.TotalRevenue ELSE 0 END) / 
                SUM(CASE WHEN b.BookingStatus = 'Confirmed' THEN 1 ELSE 0 END)
            ELSE 0 
        END as AvgRevenuePerBooking
    FROM assignment_history ah
    LEFT JOIN bookings b ON ah.AssignmentID = b.AssignmentID
    GROUP BY ah.AgentID
),
DestinationExpertise AS (
    SELECT 
        ah.AgentID,
        CAST(SUM(CASE WHEN b.BookingStatus = 'Confirmed' THEN 1 ELSE 0 END) AS DECIMAL(10,4)) / 
        CAST(COUNT(*) AS DECIMAL(10,4)) as DestinationSuccessRate
    FROM assignment_history ah
    INNER JOIN bookings b ON ah.AssignmentID = b.AssignmentID
    WHERE b.Destination = 'Mars'  
    GROUP BY ah.AgentID
    HAVING COUNT(*) >= 2
),
CommunicationFit AS (
    SELECT 
        ah.AgentID,
        CAST(SUM(CASE WHEN b.BookingStatus = 'Confirmed' THEN 1 ELSE 0 END) AS DECIMAL(10,4)) / 
        CAST(COUNT(*) AS DECIMAL(10,4)) as CommSuccessRate
    FROM assignment_history ah
    LEFT JOIN bookings b ON ah.AssignmentID = b.AssignmentID
    WHERE ah.CommunicationMethod = 'Phone Call'  
    GROUP BY ah.AgentID
),
LeadSourcePerformance AS (
    SELECT 
        ah.AgentID,
        CAST(SUM(CASE WHEN b.BookingStatus = 'Confirmed' THEN 1 ELSE 0 END) AS DECIMAL(10,4)) / 
        CAST(COUNT(*) AS DECIMAL(10,4)) as LeadConversionRate
    FROM assignment_history ah
    LEFT JOIN bookings b ON ah.AssignmentID = b.AssignmentID
    WHERE ah.LeadSource = 'Organic'  
    GROUP BY ah.AgentID
),
CurrentWorkload AS (
    SELECT 
        ah.AgentID,
        COUNT(CASE WHEN b.BookingStatus = 'Pending' THEN 1 END) as PendingBookings
    FROM assignment_history ah
    LEFT JOIN bookings b ON ah.AssignmentID = b.AssignmentID
    GROUP BY ah.AgentID
)
SELECT 
    ROW_NUMBER() OVER (ORDER BY 
        -- Performance Score (40%)
        ((am.ConversionRate * 0.6 + 
          CASE WHEN am.AvgRevenuePerBooking / 200000 > 1 THEN 1 ELSE am.AvgRevenuePerBooking / 200000 END * 0.4) * 0.4) +
        -- Specialization Score (30%)
        ((ISNULL(de.DestinationSuccessRate, 0) * 0.7 + ISNULL(cf.CommSuccessRate, 0) * 0.3) * 0.3) +
        -- Workload Score (20%)
        (CASE WHEN (1 - (ISNULL(cw.PendingBookings, 0) / 10.0)) > 0 
              THEN (1 - (ISNULL(cw.PendingBookings, 0) / 10.0)) * 0.2 ELSE 0 END) +
        -- Compatibility Score (10%)
        (ISNULL(lsp.LeadConversionRate, 0) * 0.1)
        DESC
    ) as AgentRank,
    am.AgentID,
    ROUND(((am.ConversionRate * 0.6 + 
            CASE WHEN am.AvgRevenuePerBooking / 200000 > 1 THEN 1 ELSE am.AvgRevenuePerBooking / 200000 END * 0.4) * 0.4 +
           (ISNULL(de.DestinationSuccessRate, 0) * 0.7 + ISNULL(cf.CommSuccessRate, 0) * 0.3) * 0.3 +
           CASE WHEN (1 - (ISNULL(cw.PendingBookings, 0) / 10.0)) > 0 
                THEN (1 - (ISNULL(cw.PendingBookings, 0) / 10.0)) * 0.2 ELSE 0 END +
           ISNULL(lsp.LeadConversionRate, 0) * 0.1) * 100, 2) as Score_Percentage,
    ROUND(am.ConversionRate * 100, 2) as Conversion_Rate_Percent,
    FORMAT(am.AvgRevenuePerBooking, 'N0') as Avg_Revenue_Per_Booking,
    ROUND(ISNULL(de.DestinationSuccessRate, 0) * 100, 2) as Destination_Success_Rate_Percent,
    ROUND(ISNULL(cf.CommSuccessRate, 0) * 100, 2) as Communication_Success_Rate_Percent,
    ISNULL(cw.PendingBookings, 0) as Pending_Bookings
FROM AgentMetrics am
LEFT JOIN DestinationExpertise de ON am.AgentID = de.AgentID
LEFT JOIN CommunicationFit cf ON am.AgentID = cf.AgentID
LEFT JOIN LeadSourcePerformance lsp ON am.AgentID = lsp.AgentID
LEFT JOIN CurrentWorkload cw ON am.AgentID = cw.AgentID
WHERE am.TotalAssignments > 0
ORDER BY Score_Percentage DESC;