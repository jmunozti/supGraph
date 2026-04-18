// V0001__init_constraints.cypher
// Foundational constraints for the Movies demo graph.

CREATE CONSTRAINT movie_title_unique IF NOT EXISTS
FOR (m:Movie) REQUIRE m.title IS UNIQUE;

CREATE CONSTRAINT person_name_unique IF NOT EXISTS
FOR (p:Person) REQUIRE p.name IS UNIQUE;

CREATE INDEX movie_released_idx IF NOT EXISTS
FOR (m:Movie) ON (m.released);
