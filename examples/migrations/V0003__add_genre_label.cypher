// V0003__add_genre_label.cypher
// Introduce Genre nodes + BELONGS_TO relationship.
// Demonstrates a schema evolution: new label + new constraint + data migration.

CREATE CONSTRAINT genre_name_unique IF NOT EXISTS
FOR (g:Genre) REQUIRE g.name IS UNIQUE;

MERGE (scifi:Genre {name: "Sci-Fi"});
MERGE (action:Genre {name: "Action"});

MATCH (m:Movie {title: "The Matrix"}), (scifi:Genre {name: "Sci-Fi"})
MERGE (m)-[:BELONGS_TO]->(scifi);

MATCH (m:Movie {title: "The Matrix"}), (action:Genre {name: "Action"})
MERGE (m)-[:BELONGS_TO]->(action);
