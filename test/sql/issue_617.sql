begin;
    create table account(
        id int primary key,
        category text
    );

    insert into public.account(id, category)
    values
        (1, 'a'),
        (2, 'b'),
        (3, 'c');

    create function list_accounts()
        returns setof account
        stable
        language sql
    as $$
        select * from account;
    $$;

    -- Table collection ignores the filter when the variable is omitted
    select jsonb_pretty(
        graphql.resolve($$
            query Accounts($category: String) {
              accountCollection(filter: {category: {eq: $category}}) {
                edges {
                  node {
                    id
                    category
                  }
                }
              }
            }
        $$,
        variables := '{}'
        )
    );

    -- Function collection should do the same
    select jsonb_pretty(
        graphql.resolve($$
            query Accounts($category: String) {
              listAccounts(filter: {category: {eq: $category}}) {
                edges {
                  node {
                    id
                    category
                  }
                }
              }
            }
        $$,
        variables := '{}'
        )
    );

    -- Function collection applies the filter when the variable is set
    select jsonb_pretty(
        graphql.resolve($$
            query Accounts($category: String) {
              listAccounts(filter: {category: {eq: $category}}) {
                edges {
                  node {
                    id
                    category
                  }
                }
              }
            }
        $$,
        variables := '{"category": "b"}'
        )
    );

    create function accounts_from(min_id int)
        returns setof account
        stable
        language sql
    as $$
        select * from account where id >= min_id;
    $$;

    -- Function arg is applied when filter and orderBy variables are omitted
    select jsonb_pretty(
        graphql.resolve($$
            query Accounts($category: String, $direction: OrderByDirection) {
              accountsFrom(
                minId: 2
                filter: {category: {eq: $category}}
                orderBy: [{id: $direction}]
              ) {
                edges {
                  node {
                    id
                  }
                }
              }
            }
        $$,
        variables := '{}'
        )
    );
rollback;
