create temp table tagged_shipments as
    with numbered_shipments as (
    select
        *,
        row_number() over (partition by awb_number) as row_num
        from read_csv_auto('shipments_raw.csv')
    )
        select *,
        case 
        when row_num > 1 then 'DUPLICATE_AWB'
        when origin_hub IS NULL or dest_hub IS NULL or transit_hours IS NULL then 'MISSING DATA'
        when origin_hub = dest_hub then 'SELF LOOP'
        else 'VALID' end as rejection_reason
    from numbered_shipments;
copy(
    select * from tagged_shipments
    where rejection_reason != 'VALID'
) to 'quarantine_records.csv' (HEADER, DELIMITER ',');
copy(
    with clean_shipments as (
        select * from tagged_shipments
        where rejection_reason = 'VALID'
    ),
    evaluated_shipments as(
        select s.awb_number, s.origin_hub, s.dest_hub, s.transit_hours,t.sla_hours,
            case 
            when s.transit_hours > t.sla_hours then 'BREACHED'
            else 'ON_TIME' end as sla_status
        from clean_shipments s
        inner join read_csv_auto('lane_targets.csv') t
        on s.origin_hub = t.origin_hub and s.dest_hub = t.dest_hub
    )

    select origin_hub, dest_hub,
    count(*) as total_shipments,
    SUM(CASE WHEN sla_status = 'BREACHED' THEN 1 ELSE 0 END) AS breached_shipments,
    ROUND(100.0 * SUM(CASE WHEN sla_status = 'BREACHED' THEN 1 ELSE 0 END) / COUNT(*), 2) AS breach_rate_pct,
    ROUND(AVG(transit_hours), 2) AS avg_transit_hours,
    ROUND(QUANTILE_CONT(transit_hours, 0.95), 2) AS p95_transit_hours
    from evaluated_shipments
    group by origin_hub, dest_hub
    ORDER BY breach_rate_pct DESC
) to 'lane_sla_report.csv' (HEADER, DELIMITER ',');