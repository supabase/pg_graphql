begin;
    comment on schema public is e'@graphql({"inflect_names": true, "introspection": true})';

    create table account(
        id serial primary key,
        balance numeric not null,
        score int not null,
        title text not null
    );

    -- Aggregates are opt-in per table.
    comment on table account is e'@graphql({"aggregate": {"enabled": true}})';

    insert into public.account(balance, score, title)
    values
        (100.00, 5, 'first'),
        (250.00, 9, 'second');

    -- Superuser sees every aggregatable column, including `balance`.
    select jsonb_pretty(
        graphql.resolve($$
            {
              __type(name: "AccountSumAggregateResult") {
                kind
                fields { name }
              }
            }
        $$)
    );

    create role api;

    -- Grant access to GQL
    grant usage on schema graphql to api;

    -- `api` may read id + score, but NOT balance or title.
    grant usage on schema public to api;
    grant all on all tables in schema public to api;
    revoke select on public.account from api;
    grant select (id, score) on public.account to api;

    set role api;

    -- The aggregate result types must not expose the non-selectable `balance`
    -- and `title` columns (schema/introspection leak). Only `id` and `score`
    -- should appear.
    select jsonb_pretty(
        graphql.resolve($$
            {
              __type(name: "AccountSumAggregateResult") {
                kind
                fields { name }
              }
            }
        $$)
    );

    select jsonb_pretty(
        graphql.resolve($$
            {
              __type(name: "AccountMaxAggregateResult") {
                kind
                fields { name }
              }
            }
        $$)
    );

    -- Aggregating a permitted column still works.
    select jsonb_pretty(
        graphql.resolve($$
            {
              accountCollection {
                aggregate {
                  sum { score }
                }
              }
            }
        $$)
    );

    -- Aggregating a non-selectable column is an unknown field error.
    select jsonb_pretty(
        graphql.resolve($$
            {
              accountCollection {
                aggregate {
                  sum { balance }
                }
              }
            }
        $$)
    );

    reset role;

    -- `api_text` may only read a text column, so nothing it can select is
    -- summable: `sum` and `avg` (and their types) must not exist at all.
    create role api_text;
    grant usage on schema graphql to api_text;
    grant usage on schema public to api_text;
    grant select (title) on public.account to api_text;

    set role api_text;

    select jsonb_pretty(
        graphql.resolve($$
            {
              __type(name: "AccountAggregate") {
                kind
                fields { name }
              }
            }
        $$)
    );

    select jsonb_pretty(
        graphql.resolve($$
            {
              __type(name: "AccountSumAggregateResult") {
                kind
                fields { name }
              }
            }
        $$)
    );

    reset role;
rollback;
