CREATE OR REPLACE PROCEDURE use_single_fact_table(
    metadata_schema VARCHAR DEFAULT NULL
)
RETURNS VARCHAR
LANGUAGE SQL
AS
DECLARE
    -- Rewrites multi-fact references such as 'covid_fact.concept_cd' to plain
    -- 'concept_cd' in every table of the metadata schema that has a
    -- c_facttablecolumn column (TABLE_ACCESS and all ontology tables), so that
    -- every query runs against observation_fact.
    -- Defaults to the current schema when metadata_schema is not given.
    target_schema VARCHAR;
    tbl VARCHAR;
    updated INTEGER DEFAULT 0;
    total_rows INTEGER DEFAULT 0;
    tables_changed INTEGER DEFAULT 0;
    detail VARCHAR DEFAULT '';
    results RESULTSET;
BEGIN
    target_schema := upper(coalesce(:metadata_schema, current_schema()));

    results := (
        select c.table_name
          from information_schema.columns c
          join information_schema.tables t
            on t.table_schema = c.table_schema
           and t.table_name = c.table_name
         where c.table_schema = :target_schema
           and c.column_name = 'C_FACTTABLECOLUMN'
           and t.table_type = 'BASE TABLE'
         order by c.table_name
    );
    let cur CURSOR FOR results;

    for record in cur do
        tbl := '"' || target_schema || '"."' || record.table_name || '"';
        EXECUTE IMMEDIATE (
            'update ' || tbl ||
            ' set c_facttablecolumn = ''concept_cd''' ||
            ' where c_facttablecolumn ilike ''%.concept_cd'''
        );
        updated := SQLROWCOUNT;
        IF (updated > 0) THEN
            total_rows := total_rows + updated;
            tables_changed := tables_changed + 1;
            detail := detail || '\n  ' || record.table_name || ': ' || updated;
        END IF;
    end for;

    RETURN 'Updated ' || total_rows || ' rows in ' || tables_changed ||
           ' tables of ' || target_schema || detail;
END;
