use crate::graphql::*;
use crate::omit::Omit;
use graphql_parser::query::parse_query;
use pgrx::*;
use resolve::resolve_inner;
use serde_json::json;
use std::cell::Cell;

mod builder;
mod constants;
mod error;
mod graphql;
mod gson;
mod merge;
mod omit;
mod parser_util;
mod resolve;
mod sql_types;
mod transpile;

pg_module_magic!();

extension_sql_file!("../sql/schema_version.sql");
extension_sql_file!("../sql/directives.sql");
extension_sql_file!("../sql/raise_exception.sql");
extension_sql_file!("../sql/resolve.sql", requires = [resolve]);

thread_local! {
    static CACHED_SCHEMA_VERSION: Cell<Option<i32>> = const { Cell::new(None) };
}

fn invalidate_schema_caches(schema_version: i32) {
    CACHED_SCHEMA_VERSION.with(|version| {
        if let Some(previous) = version.replace(Some(schema_version))
            && previous != schema_version
        {
            // The derived GraphQL types also hold references to their SQL context.
            graphql::clear_schema_caches();
            sql_types::clear_context_cache();
        }
    });
}

#[allow(non_snake_case, unused_variables)]
#[pg_extern(name = "_internal_resolve")]
fn resolve(
    query: &str,
    variables: default!(Option<JsonB>, "'{}'"),
    operationName: default!(Option<String>, "null"),
    extensions: default!(Option<JsonB>, "null"),
) -> pgrx::JsonB {
    // Parse the GraphQL Query
    let query_ast_option = parse_query::<&str>(query);

    let response: GraphQLResponse = match query_ast_option {
        // Parser errors
        Err(err) => {
            let errors = vec![ErrorMessage {
                message: err.to_string(),
            }];

            GraphQLResponse {
                data: Omit::Omitted,
                errors: Omit::Present(errors),
            }
        }
        Ok(query_ast) => {
            let sql_config = sql_types::load_sql_config();
            invalidate_schema_caches(sql_config.schema_version);
            let context = sql_types::load_sql_context(&sql_config);

            match context {
                Ok(context) => {
                    let graphql_schema = __Schema { context };
                    let variables = variables.map_or(json!({}), |v| v.0);
                    resolve_inner(query_ast, &variables, &operationName, &graphql_schema)
                }
                Err(err) => GraphQLResponse {
                    data: Omit::Omitted,
                    errors: Omit::Present(vec![ErrorMessage {
                        message: err.to_string(),
                    }]),
                },
            }
        }
    };

    let value: serde_json::Value =
        serde_json::to_value(response).expect("failed to convert response into json");

    pgrx::JsonB(value)
}

#[cfg(any(test, feature = "pg_test"))]
#[pg_schema]
mod tests {}

#[cfg(test)]
pub mod pg_test {
    pub fn setup(_options: Vec<&str>) {
        // perform one-off initialization when the pg_test framework starts
    }

    pub fn postgresql_conf_options() -> Vec<&'static str> {
        // return any postgresql.conf settings that are required for your tests
        vec![]
    }
}
