\pset format unaligned
begin;
    comment on schema public is '@graphql({"inflect_names": true, "introspection": true})';
    select graphql.resolve($$
        { __type(name: "PostGISFilter") { name } }
    $$) as without_postgis;

    create schema spatial_data;
    create extension postgis with schema spatial_data;

    create table places (
        id int primary key,
        shape spatial_data.geometry(Point, 4326),
        location spatial_data.geography(Point, 4326)
    );

    insert into places values
        (1, 'SRID=4326;POINT(1 1)', 'SRID=4326;POINT(1 1)'),
        (2, 'SRID=4326;POINT(3 3)', 'SRID=4326;POINT(3 3)'),
        (3, null, null);

    select graphql.resolve($$
        { __type(name: "PostGISFilter") { name } }
    $$) as without_directive;

    set local search_path = public, spatial_data;
    select graphql.resolve($$
        query OldFilter($shape: OpaqueFilter!) {
            placesCollection(filter: {shape: $shape}) {
                edges { node { id } }
            }
        }
    $$, variables := '{"shape":{"eq":"SRID=4326;POINT(1 1)"}}') as default_filter;
    reset search_path;

    comment on column places.shape is '@graphql({"postgis": true})';
    comment on column places.location is '@graphql({"postgis": true})';

    -- The polygon intersects point 1 and its bounding box also covers point 2.
    select graphql.resolve($$
        query SpatialFilter($area: String!) {
            placesCollection(filter: {shape: {intersects: $area}}) {
                edges { node { id } }
            }
        }
    $$, variables := '{"area":"SRID=4326;POLYGON((0 0,4 0,0 4,0 0))"}') as geometry;

    select graphql.resolve($$
        {
            placesCollection(filter: {location: {intersects: "SRID=4326;POLYGON((0 0,4 0,0 4,0 0))"}}) {
                edges { node { id } }
            }
        }
    $$) as geography;

    select graphql.resolve($$
        {
            placesCollection(filter: {shape: {is: NULL}}) {
                edges { node { id } }
            }
        }
    $$) as null_shape;

    set local search_path = public, spatial_data;
    select graphql.resolve($$
        {
            placesCollection(filter: {shape: {eq: "SRID=4326;POINT(1 1)"}}) {
                edges { node { id } }
            }
        }
    $$) as equal_shape;
    reset search_path;

    select graphql.resolve($$
        {
            __type(name: "PostGISFilter") { inputFields { name } }
        }
    $$) as introspection;

    -- A name match alone must not add spatial operators to user-defined types.
    create domain public.geometry as text;
    create table fake_places (id int primary key, shape public.geometry);
    comment on column fake_places.shape is '@graphql({"postgis": true})';
    select graphql.resolve($$
        {
            __type(name: "FakePlacesFilter") {
                inputFields { name type { name } }
            }
        }
    $$) as custom_type;
rollback;
