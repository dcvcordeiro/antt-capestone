-- TODO (Block 3): implement silver_traffic_monthly.
--
-- See docs/capstone/day-1/block-3-modeling.md → "Suggested Silver model".
-- Replace the body below with your model. Read from
-- {{ ref('stg_toll_traffic') }}, apply the cleanups (date parse,
-- direction harmonisation, negative-volume decision), and aggregate to
-- the chosen grain so the uniqueness test in `_silver.yml` holds.
--
-- Expected output columns:
--   plaza_name, concessionaria, direction, vehicle_type,
--   month_start, volume_total

-- models/silver/silver_traffic_monthly.sql
with cleaned as (
select
        CONCAT(
                -- Praça (01, PA1, PN1, etc.)
                (regexp_match(praca, '(Praça\s+[A-Z0-9]+)'))[1],
                ' ',
                -- BR normalizada (garante hífen)
                regexp_replace(
                  (regexp_match(praca, '(BR[- ]?\d{2,3}/[A-Z]{2})'))[1],
                  'BR\s?(\d+)',
                  'BR-\1'
                ),
                ' km ',
                -- KM formatado com 2 casas decimais
                to_char(
                  CAST(
                    REPLACE(
                      (regexp_match(praca, 'km[: ]+([0-9]+[.,]?[0-9]*)'))[1],
                      ',', '.'
                    ) AS numeric
                  ),
                  'FM999999990.00'
                )
              )                            as plaza_name,
        btrim(concessionaria)              as concessionaria,
        btrim(sentido)                     as direction,
        btrim(tipo_de_veiculo)             as vehicle_type,
        to_date(mes_ano, 'Mon-YY')         as month_start,
        TRUNC(REPLACE(volume_total, ',', '.')::numeric)::integer                 as volume_total
    from {{ ref('stg_toll_traffic') }}
    where 1=1
    and TRUNC(REPLACE(volume_total, ',', '.')::numeric)::integer >= 0  -- decision: drop the 3 anomalies
    and LENGTH(btrim(praca)) > 20 -- decision: drop non-parsable plaza_name
),

aggregated as (
    -- Roll up the source's per-categoria rows to the chosen grain.
    -- Without this the Silver uniqueness test fails by tens of thousands.
    select
        plaza_name,
        concessionaria,
        direction,
        vehicle_type,
        month_start,
        sum(volume_total)::integer as volume_total
    from cleaned
    group by 1, 2, 3, 4, 5
)

select * from aggregated