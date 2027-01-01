\pset format unaligned
begin;
    comment on schema public is '@graphql({"inflect_names": true, "introspection": true})';

    create table person(id int primary key);
    create table customer(
        id int primary key,
        coach int references person(id),
        partner int references person(id),
        person2 text
    );

    insert into person values (1), (2);
    insert into customer values (3, 1, 2, 'existing field'), (4, 2, null, null);

    -- Outbound relationships both resolve, and the existing column keeps its name.
    with result as (
        select graphql.resolve($$
            {
              customerCollection(filter: {id: {eq: 3}}) {
                edges {
                  node {
                    person { id }
                    person2
                    person3 { id }
                  }
                }
              }
            }
        $$) #> '{data,customerCollection,edges,0,node}' as node
    )
    select node ->> 'person2' as existing_column,
        array(
            select id
            from jsonb_path_query(node, '$.*.id') as ids(id)
            order by id
        ) as related_people
    from result;

    -- The inbound collections select different rows.
    with result as (
        select graphql.resolve($$
            {
              personCollection(filter: {id: {eq: 2}}) {
                edges {
                  node {
                    customerCollection { edges { node { id } } }
                    customerCollection2 { edges { node { id } } }
                  }
                }
              }
            }
        $$) #> '{data,personCollection,edges,0,node}' as node
    )
    select array(
        select id
        from jsonb_path_query(node, '$.*.edges[0].node.id') as ids(id)
        order by id
    ) as related_customers
    from result;

    -- Introspection lists each field name once.
    select array(
        select name #>> '{}'
        from jsonb_path_query(
            graphql.resolve($$ { __type(name: "Customer") { fields { name } } } $$),
            '$.data.__type.fields[*].name'
        ) as fields(name)
        order by name
    ) as fields;
rollback;
